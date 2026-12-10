import Foundation

/// DeepSeek Harness 本地会话扫描器(只读)。
/// 数据源:~/.dsh/sessions/<项目 slug>/<会话目录>/session[.v3|.v4].jsonl[.zstd]
///
/// 计量口径(本机 v4 / v3 / 无版本号三种格式实测):
/// - 只认 type == "assistant/message" 的 data.usage。v3/v4 的 stream[].chunk.usage 与
///   无版本号格式的 assistant/chunk 事件是同一次调用的重复快照,计入会翻倍。
/// - inputTokens 不含 cacheReadTokens(实测 totalTokens == input + output + cacheRead + cacheWrite);
///   reasoningTokens 已包含在 outputTokens 内,不再相加。
/// - 模型取 data.message.source.model,缺失时退回本会话最近的 request/header 或 model/selection。
/// - 项目取 session 事件的 cwd 末段;缺失时不从目录 slug 反推(分隔符已被替换,无法可靠还原)。
///
/// 线程契约:只在 UsageStore 的串行 scanQueue 上调用,内部缓存不加锁。
final class DeepSeekHarnessScanner: @unchecked Sendable {
    struct Result: Sendable { var records: [UsageRecord]; var failures: Int }

    private struct Cached {
        let size: Int
        let modified: Date
        let records: [UsageRecord]
    }

    /// 只解码计量所需字段,跳过 message.content / stream 等大载荷。
    private struct Line: Decodable {
        let type: String?
        let seq: Double?
        let time: Double?
        let id: String?
        let cwd: String?
        let data: Payload?

        struct Payload: Decodable {
            let usage: Usage?
            let message: Message?
            let header: Header?
            let model: String?
        }
        struct Usage: Decodable {
            let inputTokens: Double?
            let outputTokens: Double?
            let cacheReadTokens: Double?
            let cacheWriteTokens: Double?
        }
        struct Message: Decodable {
            let source: Source?
        }
        struct Source: Decodable {
            let model: String?
            let replayState: ReplayState?
        }
        struct ReplayState: Decodable {
            let response: Response?
            struct Response: Decodable { let model: String? }
        }
        struct Header: Decodable {
            let config: Config?
            struct Config: Decodable { let model: String? }
        }
    }

    static let fallbackProject = "DeepSeek Harness"

    private static let sessionFileNames: Set<String> = {
        var names: Set<String> = []
        for base in ["session.jsonl", "session.v3.jsonl", "session.v4.jsonl"] {
            names.insert(base)
            names.insert(base + ".zstd")
            names.insert(base + ".zst")
        }
        return names
    }()
    private static let usageMarker = Data("\"assistant/message\"".utf8)
    private static let markers: [Data] = [
        "\"assistant/message\"", "\"cwd\"", "\"request/header\"", "\"model/selection\""
    ].map { Data($0.utf8) }

    private let home: URL
    private let decoder = JSONDecoder()
    private var cache: [String: Cached] = [:]

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser) { self.home = home }

    func scanAll(cutoff: Date) -> Result {
        let root = home.appendingPathComponent(".dsh/sessions", isDirectory: true)
        guard FileManager.default.fileExists(atPath: root.path),
              let enumerator = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]) else { return Result(records: [], failures: 0) }

        var records: [UsageRecord] = []
        var failures = 0
        var visited = Set<String>()
        for case let url as URL in enumerator where Self.sessionFileNames.contains(url.lastPathComponent) {
            guard let values = try? url.resourceValues(
                    forKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]),
                  values.isRegularFile == true else { continue }
            let size = values.fileSize ?? 0
            let modified = values.contentModificationDate ?? .distantPast
            visited.insert(url.path)
            // 最后写入早于保留窗口的文件不可能含更新的用量事件。
            guard modified >= cutoff else { continue }
            if let hit = cache[url.path], hit.size == size, hit.modified == modified {
                records.append(contentsOf: hit.records)   // 热路径:size/mtime 都没变,零解析
                continue
            }
            do {
                let rows = try parse(file: url, cutoff: cutoff)
                cache[url.path] = Cached(size: size, modified: modified, records: rows)
                records.append(contentsOf: rows)
            } catch {
                // 会话正在追加时 zstd 帧可能不完整:保留上一次核实过的记录,不把已观测用量 retract。
                failures += 1
                if let previous = cache[url.path] { records.append(contentsOf: previous.records) }
            }
        }
        cache = cache.filter { visited.contains($0.key) }
        return Result(records: records, failures: failures)
    }

    private func parse(file: URL, cutoff: Date) throws -> [UsageRecord] {
        var project = Self.fallbackProject
        var session = file.deletingLastPathComponent().lastPathComponent
        var model = "unknown"
        var rows: [UsageRecord] = []
        var seen = Set<String>()

        try UsageLogReader.forEachLine(at: file) { line in
            autoreleasepool {
                guard line.count <= UsageLogReader.maxLineBytes,
                      Self.markers.contains(where: { line.range(of: $0) != nil }) else { return }
                guard let record = try? self.decoder.decode(Line.self, from: line) else {
                    // 结构与预期不符时退回宽松解析,避免静默少算;仍只认 assistant/message。
                    if line.range(of: Self.usageMarker) != nil,
                       let row = self.looseUsageRow(line, session: session, project: project,
                                                   fallbackModel: model, cutoff: cutoff, seen: &seen) {
                        rows.append(row)
                    }
                    return
                }
                switch record.type {
                case "session":
                    if let cwd = record.cwd, !cwd.isEmpty { project = Self.projectName(cwd) }
                    if let id = record.id, !id.isEmpty { session = id }
                case "request/header":
                    if let m = record.data?.header?.config?.model, !m.isEmpty { model = m }
                case "model/selection":
                    if let m = record.data?.model, !m.isEmpty { model = m }
                case "assistant/message":
                    guard let usage = record.data?.usage else { return }
                    let input = UsageValueSanitizer.tokens(usage.inputTokens)
                    let output = UsageValueSanitizer.tokens(usage.outputTokens)
                    let cacheRead = UsageValueSanitizer.tokens(usage.cacheReadTokens)
                    let cacheWrite = UsageValueSanitizer.tokens(usage.cacheWriteTokens)
                    guard input + output + cacheRead + cacheWrite > 0 else { return }
                    guard let when = Self.date(record.time), when >= cutoff else { return }
                    let explicit = record.data?.message?.source?.model
                        ?? record.data?.message?.source?.replayState?.response?.model
                    let resolved = (explicit?.isEmpty == false) ? explicit! : model
                    let key = Self.identity(session: session, seq: record.seq, when: when,
                                            input: input, output: output,
                                            cacheRead: cacheRead, cacheWrite: cacheWrite)
                    guard seen.insert(key).inserted else { return }
                    rows.append(UsageRecord(id: "dsh:" + key, timestamp: when, tool: .deepseekHarness,
                        model: resolved, input: input, output: output,
                        cacheWrite: cacheWrite, cacheRead: cacheRead,
                        project: project, session: "dsh:" + session, hasCacheBreakdown: UsageRecord.hasMeasuredCount(usage.cacheReadTokens)))
                default: break
                }
            }
        }
        return rows
    }

    /// Decodable 解不出来的计量行(字段类型与预期不符)用宽松解析兜底,只取数字字段。
    private func looseUsageRow(_ line: Data, session: String, project: String, fallbackModel: String,
                               cutoff: Date, seen: inout Set<String>) -> UsageRecord? {
        guard let root = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
              root["type"] as? String == "assistant/message",
              let data = root["data"] as? [String: Any],
              let usage = data["usage"] as? [String: Any] else { return nil }
        func count(_ key: String) -> Int { UsageValueSanitizer.tokens(usage[key] as? NSNumber) }
        let input = count("inputTokens"), output = count("outputTokens")
        let cacheRead = count("cacheReadTokens"), cacheWrite = count("cacheWriteTokens")
        guard input + output + cacheRead + cacheWrite > 0 else { return nil }
        guard let when = Self.date((root["time"] as? NSNumber)?.doubleValue), when >= cutoff else { return nil }
        let source = (data["message"] as? [String: Any])?["source"] as? [String: Any]
        let explicit = source?["model"] as? String
        let resolved = (explicit?.isEmpty == false) ? explicit! : fallbackModel
        let key = Self.identity(session: session, seq: (root["seq"] as? NSNumber)?.doubleValue, when: when,
                                input: input, output: output, cacheRead: cacheRead, cacheWrite: cacheWrite)
        guard seen.insert(key).inserted else { return nil }
        return UsageRecord(id: "dsh:" + key, timestamp: when, tool: .deepseekHarness,
            model: resolved, input: input, output: output,
            cacheWrite: cacheWrite, cacheRead: cacheRead,
            project: project, session: "dsh:" + session, hasCacheBreakdown: UsageRecord.hasMeasuredCount(usage["cacheReadTokens"]))
    }

    /// 去重键优先用会话内唯一的 seq;同一会话里 token 数可以合法重复,不能只用计数。
    private static func identity(session: String, seq: Double?, when: Date,
                                 input: Int, output: Int, cacheRead: Int, cacheWrite: Int) -> String {
        if let seq, let number = Int(exactly: seq), number >= 0 {
            return "\(session)|seq:\(number)"
        }
        return "\(session)|\(when.timeIntervalSince1970)|\(input)|\(output)|\(cacheRead)|\(cacheWrite)"
    }

    private static func date(_ milliseconds: Double?) -> Date? {
        guard let milliseconds, milliseconds.isFinite, milliseconds > 0 else { return nil }
        return Date(timeIntervalSince1970: milliseconds > 100_000_000_000 ? milliseconds / 1000 : milliseconds)
    }

    private static func projectName(_ cwd: String) -> String {
        let name = (cwd as NSString).lastPathComponent.trimmingCharacters(in: .whitespaces)
        return name.isEmpty || name == "/" ? fallbackProject : name
    }
}
