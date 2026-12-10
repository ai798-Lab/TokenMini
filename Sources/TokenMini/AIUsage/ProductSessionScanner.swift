import Foundation

/// Reads only WorkBuddy provider metering and Grok Build TUI's completed-prompt metering events.
/// JSONDecoder discards unrequested fields, including prompts, tool arguments and responses.
final class ProductSessionScanner {
    struct Result {
        var records: [UsageRecord] = []
        var changed: [UsageRecord] = []
        var failures: [ToolKind: Int] = [:]
    }
    private struct Cached {
        var size: Int, modified: Date, rows: [UsageRecord], failures: Int
    }
    private struct MeteringDate: Decodable {
        let value: Date
        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            let date: Date?
            if let value = try? container.decode(Double.self) { date = UsageRecord.date(value) }
            else { date = UsageRecord.date(try container.decode(String.self)) }
            guard let date else { throw CocoaError(.fileReadCorruptFile) }
            self.value = date
        }
    }

    private let home: URL
    private let decoder = JSONDecoder()
    private var cache: [URL: Cached] = [:]
    private static let workBuddyMarker = Data("\"rawUsage\"".utf8)
    private static let grokMarker = Data("\"turn_completed\"".utf8)
    private static let fileKeys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]

    init(home: URL) { self.home = home }

    func scan(cutoff: Date) -> Result {
        var result = Result()
        var visited = Set<URL>()
        let now = Date().addingTimeInterval(300)
        for (tool, path) in [(ToolKind.workbuddy, ".workbuddy/projects"), (.cursor, ".grok/sessions")] {
            let root = home.appendingPathComponent(path, isDirectory: true)
            guard FileManager.default.fileExists(atPath: root.path) else { continue }
            var failures = 0
            do {
                for file in try sessionFiles(root: root, tool: tool, failures: &failures) {
                    visited.insert(file)
                    do {
                        let values = try file.resourceValues(forKeys: Self.fileKeys)
                        guard values.isRegularFile == true, values.isSymbolicLink != true else { continue }
                        let size = values.fileSize ?? 0, modified = values.contentModificationDate ?? .distantPast
                        guard modified >= cutoff else { continue }
                        let entry: Cached
                        if let hit = cache[file], hit.size == size, hit.modified == modified { entry = hit }
                        else {
                            entry = try read(file, tool: tool, size: size, modified: modified, cutoff: cutoff, through: now)
                            cache[file] = entry
                            result.changed.append(contentsOf: entry.rows)
                        }
                        failures += entry.failures
                        result.records.append(contentsOf: entry.rows.filter { $0.timestamp >= cutoff })
                    } catch {
                        failures += 1
                        result.records.append(contentsOf: (cache[file]?.rows ?? []).filter { $0.timestamp >= cutoff })
                    }
                }
            } catch { failures += 1 }
            if failures > 0 { result.failures[tool] = failures }
        }
        cache = cache.filter { visited.contains($0.key) }
        return result
    }

    private func sessionFiles(root: URL, tool: ToolKind, failures: inout Int) throws -> [URL] {
        var files: [URL] = []
        for project in try directories(in: root) {
            do {
                if tool == .workbuddy {
                    files += try children(in: project).filter { $0.pathExtension.lowercased() == "jsonl" }
                } else {
                    files += try directories(in: project).map { $0.appendingPathComponent("updates.jsonl") }
                        .filter { FileManager.default.fileExists(atPath: $0.path) }
                }
            } catch { failures += 1 }
        }
        return files
    }

    private func read(_ file: URL, tool: ToolKind, size: Int, modified: Date, cutoff: Date, through now: Date) throws -> Cached {
        var rows: [UsageRecord] = [], failures = 0
        let marker = tool == .workbuddy ? Self.workBuddyMarker : Self.grokMarker
        try UsageLogReader.forEachLine(at: file) { line in
            guard line.range(of: marker) != nil else { return }
            autoreleasepool {
                do {
                    let parsed = tool == .workbuddy ? try workBuddy(line) : try grokBuild(line)
                    rows.append(contentsOf: parsed.filter { $0.timestamp >= cutoff && $0.timestamp <= now })
                } catch { failures += 1 }
            }
        }
        return Cached(size: size, modified: modified, rows: rows, failures: failures)
    }

    /// Retry persisting verified rows after a transient ledger write failure.
    func invalidateCache() { cache.removeAll() }

    private func children(in root: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: Array(Self.fileKeys), options: [.skipsHiddenFiles])
    }

    private func directories(in root: URL) throws -> [URL] {
        try children(in: root).filter { url in
            let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            return values.isDirectory == true && values.isSymbolicLink != true
        }
    }

    private struct WorkBuddyEntry: Decodable {
        var type: String?, role: String?, sessionId: String?, timestamp: MeteringDate?, providerData: Provider?
        struct Provider: Decodable { var model: String?, messageId: String?, rawUsage: Usage? }
        struct Usage: Decodable {
            var prompt_tokens: Int?, completion_tokens: Int?, total_tokens: Int?
            var prompt_cache_hit_tokens: Int?, cache_read_input_tokens: Int?, cached_tokens: Int?, prompt_tokens_details: Details?
            var cache_creation_input_tokens: Int?, prompt_cache_write_tokens: Int?
            struct Details: Decodable { var cached_tokens: Int? }
        }
    }

    private func workBuddy(_ line: Data) throws -> [UsageRecord] {
        let item = try decoder.decode(WorkBuddyEntry.self, from: line)
        guard item.type == "function_call" || (item.type == "message" && item.role == "assistant"),
              let provider = item.providerData, let usage = provider.rawUsage else { return [] }
        guard let session = Self.identifier(item.sessionId), let id = Self.identifier(provider.messageId), let date = item.timestamp?.value,
              let input = usage.prompt_tokens, let output = usage.completion_tokens else { throw CocoaError(.fileReadCorruptFile) }
        // WorkBuddy repeats some counts under OpenAI-compatible and provider-specific keys. Use a single cache subtotal.
        let reportedRead = [usage.prompt_cache_hit_tokens, usage.cache_read_input_tokens, usage.cached_tokens,
                            usage.prompt_tokens_details?.cached_tokens].compactMap { $0 }.max()
        let read = reportedRead ?? 0
        let write = max(usage.prompt_cache_write_tokens ?? 0, usage.cache_creation_input_tokens ?? 0)
        let uncached = try Self.uncachedInput(input: input, output: output, read: read, write: write, total: usage.total_tokens)
        guard input + output > 0 else { return [] }
        let model = Self.model(provider.model)
        return [UsageRecord(id: UsageImport.recordID(tool: .workbuddy, externalID: id), timestamp: date, tool: .workbuddy,
            model: model, input: uncached, output: output, cacheWrite: write, cacheRead: read, project: "WorkBuddy",
            session: "workbuddy:" + AdditionalUsageScanner.digest(Data(session.utf8)), hasCacheBreakdown: reportedRead != nil)]
    }

    private struct GrokEntry: Decodable {
        var method: String?, timestamp: MeteringDate?, params: Params?
        struct Params: Decodable { var sessionId: String?, update: Update? }
        struct Update: Decodable {
            var sessionUpdate: String?, prompt_id: String?, usage: Usage?
            var cost_is_partial: Bool?, usage_is_incomplete: Bool?
        }
        struct Usage: Decodable {
            var inputTokens: Int?, outputTokens: Int?, totalTokens: Int?, cachedReadTokens: Int?, cacheCreationTokens: Int?
            var costUsdTicks: Int64?, costIsPartial: Bool?, usageIsIncomplete: Bool?
            var modelUsage: [String: ModelUsage]?
        }
        struct ModelUsage: Decodable {
            var inputTokens: Int, outputTokens: Int, totalTokens: Int?, cachedReadTokens: Int?, cacheCreationTokens: Int?
            var costUsdTicks: Int64?
        }
    }

    private func grokBuild(_ line: Data) throws -> [UsageRecord] {
        let item = try decoder.decode(GrokEntry.self, from: line)
        guard item.method == "_x.ai/session/update", let params = item.params, let update = params.update,
              update.sessionUpdate == "turn_completed", let usage = update.usage else { return [] }
        guard let session = Self.identifier(params.sessionId), let prompt = Self.identifier(update.prompt_id),
              let date = item.timestamp?.value else { throw CocoaError(.fileReadCorruptFile) }
        // The ACP log stores inclusive input. Its modelUsage rows partition this prompt, including subagent calls.
        // Intermediate _meta context totals and the prompt-wide total are never added to those rows.
        var models = usage.modelUsage ?? [:]
        if models.isEmpty, let input = usage.inputTokens, let output = usage.outputTokens {
            models["unknown"] = GrokEntry.ModelUsage(inputTokens: input, outputTokens: output, totalTokens: usage.totalTokens,
                cachedReadTokens: usage.cachedReadTokens, cacheCreationTokens: usage.cacheCreationTokens, costUsdTicks: usage.costUsdTicks)
        }
        guard !models.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        // Grok's native usage guide defines 10^10 ticks per USD. Raw ACP counters may be partial or zero-initialized.
        // A reconciled positive amount is source-reported cost, not proof of a charge against a personal account.
        let reportCost = update.cost_is_partial != true && update.usage_is_incomplete != true
            && Self.completeGrokCost(usage: usage, models: models)
        let sessionID = "cursor:" + AdditionalUsageScanner.digest(Data(session.utf8))
        return try models.sorted(by: { $0.key < $1.key }).compactMap { model, usage in
            let read = usage.cachedReadTokens ?? 0, write = usage.cacheCreationTokens ?? 0
            let uncached = try Self.uncachedInput(input: usage.inputTokens, output: usage.outputTokens, read: read, write: write, total: usage.totalTokens)
            guard usage.inputTokens + usage.outputTokens > 0 else { return nil }
            return UsageRecord(id: UsageImport.recordID(tool: .cursor, externalID: prompt + "#" + model), timestamp: date,
                tool: .cursor, model: Self.model(model), input: uncached, output: usage.outputTokens, cacheWrite: write,
                cacheRead: read, costUSD: reportCost ? usage.costUsdTicks.flatMap { $0 > 0 ? Double($0) / 10_000_000_000 : nil } : nil,
                project: "Grok Build", session: sessionID, hasCacheBreakdown: usage.cachedReadTokens != nil)
        }
    }

    private static func completeGrokCost(usage: GrokEntry.Usage, models: [String: GrokEntry.ModelUsage]) -> Bool {
        guard usage.costIsPartial != true, usage.usageIsIncomplete != true, let total = usage.costUsdTicks, total > 0 else { return false }
        var sum: Int64 = 0
        for model in models.values {
            guard let ticks = model.costUsdTicks, ticks >= 0, ticks <= total - sum,
                  Double(ticks) / 10_000_000_000 <= UsageValueSanitizer.maxCostPerEvent else { return false }
            sum += ticks
        }
        return total == sum
    }

    /// Both native formats report inclusive prompt counts. Reject inconsistent units before subtracting cache hits/writes.
    private static func uncachedInput(input: Int, output: Int, read: Int, write: Int, total: Int?) throws -> Int {
        let range = 0...UsageValueSanitizer.maxTokensPerEvent
        guard [input, output, read, write].allSatisfy(range.contains), read + write <= input,
              total == nil || total == input + output else { throw CocoaError(.fileReadCorruptFile) }
        return input - read - write
    }

    private static func identifier(_ raw: String?) -> String? {
        guard let id = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty, id.utf8.count <= 512 else { return nil }
        return id
    }

    private static func model(_ raw: String?) -> String {
        guard let name = identifier(raw), name.count <= 256, name.lowercased() != "auto" else { return "unknown" }
        return name
    }
}
