import Foundation
import CoreFoundation

/// Normalized imported metering only. No prompts, account names, paths or credentials are persisted.
struct UsageRecord: Codable, Sendable {
    struct Key: Hashable { let tool: ToolKind; let id: String }
    var id: String
    var timestamp: Date
    var tool: ToolKind
    var model: String
    var input: Int
    var output: Int
    var cacheWrite: Int = 0
    var cacheRead: Int = 0
    var costUSD: Double? = nil
    var project: String = "导入用量"
    var session: String = "import"
    // Optional so historical ledgers keep their original cost and token semantics.
    var isBilledCost: Bool? = nil
    var hasTokenCounts: Bool? = nil
    var hasCacheBreakdown: Bool? = nil
    var event: UsageEvent {
        UsageEvent(timestamp: timestamp, model: model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "unknown" : model, inputTokens: input, outputTokens: output,
            cacheCreationTokens: cacheWrite, cacheCreation1hTokens: 0, cacheReadTokens: cacheRead,
            speed: nil, costUSD: costUSD, sourceApp: tool.rawValue, project: project, sessionID: session,
            isBilledCost: isBilledCost == true, hasTokenCounts: hasTokenCounts != false, meteringID: id,
            hasCacheBreakdown: hasCacheBreakdown ?? (cacheRead > 0))
    }

    /// Reconcile only after the caller has matched the same product and stable record ID.
    /// First valid counts survive later edits. A partial export can supply a missing bill or token breakdown.
    mutating func supplement(with other: UsageRecord) -> Bool {
        var updated = false
        if hasTokenCounts == false && other.hasTokenCounts != false {
            input = other.input; output = other.output; cacheRead = other.cacheRead; cacheWrite = other.cacheWrite
            if project == "导入用量" { project = other.project }
            if session == tool.rawValue + ":import" { session = other.session }
            hasTokenCounts = true
            hasCacheBreakdown = other.hasCacheBreakdown
            updated = true
        }
        if let amount = other.costUSD, costUSD == nil || (other.isBilledCost == true && isBilledCost != true) {
            costUSD = amount; isBilledCost = other.isBilledCost
            updated = true
        }
        if model == "unknown" && other.model != "unknown" {
            model = other.model
            updated = true
        }
        // Older ledgers did not distinguish missing cache fields from an explicit zero.
        if hasCacheBreakdown != true, other.hasCacheBreakdown == true,
           input == other.input, cacheRead == other.cacheRead, cacheWrite == other.cacheWrite {
            hasCacheBreakdown = true
            updated = true
        }
        return updated
    }
    static func date(_ value: Any?) -> Date? {
        if let n = value as? NSNumber {
            let v = n.doubleValue
            guard CFGetTypeID(n) != CFBooleanGetTypeID(), v.isFinite, v > 0 else { return nil }
            return Date(timeIntervalSince1970: v > 100_000_000_000 ? v / 1000 : v)
        }
        guard let string = value as? String else { return nil }
        return ISO8601TimestampParser.parse(string)
    }
    static func hasMeasuredCount(_ value: Any?) -> Bool {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return false }
        let n = number.doubleValue
        return n.isFinite && n >= 0 && n <= Double(UsageValueSanitizer.maxTokensPerEvent) && n.rounded() == n
    }
}

enum UsageImport {
    struct ImportError: LocalizedError {
        var message: String
        var tool: ToolKind? = nil
        var errorDescription: String? { message }
    }
    private static let saveLock = NSLock()

    static func recordID(tool: ToolKind, externalID: String) -> String {
        tool.rawValue + ":import:" + AdditionalUsageScanner.digest(Data(externalID.utf8))
    }

    /// Claude's message/request pair is the same unit in both formats. Codex token_count currently has no upstream ID.
    static func join(native: [UsageEvent], additional: [UsageEvent]) -> [UsageEvent] {
        var candidates: [String: Int] = [:]
        for (index, event) in additional.enumerated() where event.sourceApp == ToolKind.claude.rawValue {
            if let id = event.meteringID { candidates[id] = index }
        }
        guard !candidates.isEmpty else { return native + additional }
        var result = native
        var matched = Set<Int>()
        for (index, event) in native.enumerated() {
            guard event.sourceApp == ToolKind.claude.rawValue, let id = event.meteringID, let position = candidates[id] else { continue }
            matched.insert(position)
            let row = additional[position]
            let useImportedCost = row.costUSD != nil && (row.isBilledCost || event.costUSD == nil)
            let model = event.model == "unknown" ? row.model : event.model
            if useImportedCost || model != event.model {
                result[index] = UsageEvent(timestamp: event.timestamp, model: model,
                    inputTokens: event.inputTokens, outputTokens: event.outputTokens, cacheCreationTokens: event.cacheCreationTokens,
                    cacheCreation1hTokens: event.cacheCreation1hTokens, cacheReadTokens: event.cacheReadTokens, speed: event.speed,
                    costUSD: useImportedCost ? row.costUSD : event.costUSD, sourceApp: event.sourceApp, project: event.project, sessionID: event.sessionID,
                    isBilledCost: useImportedCost ? row.isBilledCost : event.isBilledCost, hasTokenCounts: event.hasTokenCounts, meteringID: id,
                    hasCacheBreakdown: event.hasCacheBreakdown)
            }
        }
        for (index, event) in additional.enumerated() where !matched.contains(index) { result.append(event) }
        return result
    }
    static func location(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        home.appendingPathComponent("Library/Application Support/\(WorkbenchPreview.supportDirectoryName)/usage-imports.json")
    }
    static func load(home: URL = FileManager.default.homeDirectoryForCurrentUser) throws -> [UsageRecord] {
        try load(from: location(home: home))
    }
    static func load(from file: URL) throws -> [UsageRecord] {
        try verifiedLedger(at: file).records
    }

    struct LedgerSnapshot { let records: [UsageRecord]; let unreadable: Int }

    /// Decode each ledger row independently so a future product ID or damaged entry cannot hide other products.
    private struct LedgerRow: Decodable {
        var record: UsageRecord?
        init(from decoder: Decoder) throws {
            guard let row = try? UsageRecord(from: decoder), !row.id.isEmpty,
                  [row.input, row.output, row.cacheRead, row.cacheWrite].allSatisfy({ (0...UsageValueSanitizer.maxTokensPerEvent).contains($0) }),
                  row.costUSD.map({ $0.isFinite && (0...UsageValueSanitizer.maxCostPerEvent).contains($0) }) ?? true else { return }
            record = row
        }
    }

    private static func readLedger(at file: URL) throws -> (data: Data, rows: [LedgerRow]) {
        let data: Data
        do { data = try Data(contentsOf: file, options: .mappedIfSafe) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return (Data("[]".utf8), [])
        }
        return (data, try JSONDecoder().decode([LedgerRow].self, from: data))
    }

    static func verifiedLedger(at file: URL) throws -> LedgerSnapshot {
        let ledger = try readLedger(at: file)
        let records = ledger.rows.compactMap(\.record)
        return LedgerSnapshot(records: records, unreadable: ledger.rows.count - records.count)
    }

    static func save(_ rows: [UsageRecord], home: URL = FileManager.default.homeDirectoryForCurrentUser) throws -> Int {
        guard !rows.isEmpty else { return 0 }
        // Manual imports run off the main thread and may coincide with the periodic file scan.
        saveLock.lock()
        defer { saveLock.unlock() }
        let file = location(home: home)
        let ledger = try readLedger(at: file)
        var existing = ledger.rows.map(\.record)
        var indices = [UsageRecord.Key: Int]()
        for (index, item) in existing.enumerated() {
            if let row = item { indices[UsageRecord.Key(tool: row.tool, id: row.id)] = index }
        }
        var changed = Set<Int>()
        for row in rows {
            let key = UsageRecord.Key(tool: row.tool, id: row.id)
            if let index = indices[key] {
                if existing[index]?.supplement(with: row) == true, index < ledger.rows.count { changed.insert(index) }
            } else {
                indices[key] = existing.count
                existing.append(row)
            }
        }
        let fresh = existing.dropFirst(ledger.rows.count).compactMap { $0 }
        guard !changed.isEmpty || !fresh.isEmpty else { return 0 }
        let output: Data
        if changed.isEmpty, let end = ledger.data.lastIndex(where: { ![9, 10, 13, 32].contains($0) }), ledger.data[end] == 93 {
            // The common append path keeps existing bytes verbatim, including unfamiliar fields, avoiding a complete re-encode.
            var data = Data(ledger.data[..<end])
            if !ledger.rows.isEmpty { data.append(44) }
            let encoded = try JSONEncoder().encode(fresh)
            data.append(contentsOf: encoded.dropFirst())
            output = data
        } else {
            guard var objects = try JSONSerialization.jsonObject(with: ledger.data) as? [Any] else { throw CocoaError(.fileReadCorruptFile) }
            for index in changed {
                guard var original = objects[index] as? [String: Any], let record = existing[index],
                      let fields = try JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as? [String: Any] else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                // Preserve every unrecognized field on supported rows as well as complete unsupported rows.
                original.merge(fields) { _, new in new }
                for key in ["costUSD", "isBilledCost", "hasCacheBreakdown", "hasTokenCounts"] where fields[key] == nil {
                    original.removeValue(forKey: key)
                }
                objects[index] = original
            }
            if !fresh.isEmpty {
                guard let added = try JSONSerialization.jsonObject(with: JSONEncoder().encode(fresh)) as? [Any] else { throw CocoaError(.fileReadCorruptFile) }
                objects.append(contentsOf: added)
            }
            output = try JSONSerialization.data(withJSONObject: objects)
        }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        try output.write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        return fresh.count
    }
    static func parse(_ data: Data, format: String, tool: ToolKind) throws -> [UsageRecord] {
        guard data.count <= 32 * 1_048_576 else { throw ImportError(message: L10n.text("文件超过 32 MB，请分批导入。")) }
        let objects: [[String: Any]]
        if format.lowercased() == "csv" {
            guard let text = String(data: data, encoding: .utf8) else { throw ImportError(message: L10n.text("CSV 需要 UTF-8 编码。")) }
            let table = try csv(text)
            guard let header = table.first else { throw ImportError(message: L10n.text("文件为空。")) }
            let names = header.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\u{feff}", with: "") }
            guard Set(names).count == names.count else { throw ImportError(message: L10n.text("CSV 存在重复列名。")) }
            objects = try table.dropFirst().enumerated().map { index, values in
                guard values.count == names.count else { throw ImportError(message: L10n.text("第 \(index + 2) 行列数不正确，未导入。")) }
                let row = Dictionary(uniqueKeysWithValues: zip(names, values))
                func value(_ keys: [String]) -> String? { keys.compactMap { row[$0] }.first }
                var obj: [String: Any] = [:]
                obj["timestamp"] = value(["timestamp", "Date", "date", "时间"])
                obj["model"] = value(["model", "Model", "模型"])
                let hasSeparateInput = row["Input (w/o Cache Write)"] != nil
                let numeric: [(String, [String])] = [
                    ("input", hasSeparateInput ? ["Input (w/o Cache Write)"] : ["input", "input_tokens", "Input Tokens", "Input (w/ Cache Write)"]),
                    ("output", ["output", "output_tokens", "Output Tokens"]),
                    ("cacheRead", ["cacheRead", "cache_read_tokens", "Cache Read"]),
                    ("cacheWrite", hasSeparateInput ? ["Input (w/ Cache Write)"] : ["cacheWrite", "cache_write_tokens", "Cache Write"])
                ]
                for (key, columns) in numeric {
                    if let v = value(columns), !v.isEmpty {
                        guard let n = Double(v.replacingOccurrences(of: ",", with: "")), n.isFinite else { throw ImportError(message: L10n.text("第 \(index + 2) 行的 \(key) 不是数字。")) }
                        obj[key] = n
                    }
                }
                // TokenTracker parseCursorCsv: inclusive input minus uncached input = cache writes.
                if hasSeparateInput, let combined = obj["cacheWrite"] as? Double, let uncached = obj["input"] as? Double {
                    obj["cacheWrite"] = max(0, combined - uncached)
                }
                if let cost = value(["costUSD", "Cost", "Cost ($)"]), !cost.isEmpty {
                    let clean = cost.replacingOccurrences(of: "$", with: "").replacingOccurrences(of: ",", with: "")
                    if let n = Double(clean) { obj["costUSD"] = n }
                    else if !["included", "free", "-", "n/a"].contains(clean.lowercased()) {
                        throw ImportError(message: L10n.text("第 \(index + 2) 行费用无法识别。费用必须是美元数字或 Included。"))
                    }
                }
                obj["id"] = value(["id", "Request ID", "request_id"])
                obj["productID"] = value(["productID"]).flatMap { $0.isEmpty ? nil : $0 }
                if let billed = value(["billedCostUSD"]), !billed.isEmpty {
                    guard let n = Double(billed) else { throw ImportError(message: L10n.text("第 \(index + 2) 行的 \("billedCostUSD") 不是数字。")) }
                    obj["billedCostUSD"] = n
                }
                obj["project"] = value(["project", "Project"])
                obj["session"] = value(["session", "Session"])
                return obj
            }
        } else if format.lowercased() == "json" {
            guard let array = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { throw ImportError(message: L10n.text("JSON 文件需要用量记录数组。")) }
            objects = array
        } else {
            objects = try data.split(separator: 10).map { line in
                guard let obj = try JSONSerialization.jsonObject(with: Data(line)) as? [String: Any] else { throw ImportError(message: L10n.text("JSONL 每行需要一条用量记录。")) }
                return obj
            }
        }
        guard !objects.isEmpty else { throw ImportError(message: L10n.text("没有可导入的记录。")) }
        return try objects.enumerated().map { index, object in
            try record(object, number: index + 1, fallbackTool: tool, requireProductID: false)
        }
    }

    /// The shared inbox requires its own product and upstream ID on every row.
    static func productRecord(_ line: Data) throws -> UsageRecord {
        guard let obj = try JSONSerialization.jsonObject(with: line) as? [String: Any] else {
            throw ImportError(message: L10n.text("JSONL 每行需要一条用量记录。"))
        }
        return try record(obj, number: 1, fallbackTool: .other, requireProductID: true)
    }

    private static func record(_ obj: [String: Any], number: Int, fallbackTool: ToolKind, requireProductID: Bool) throws -> UsageRecord {
        let tool: ToolKind
        if obj["productID"] != nil || requireProductID {
            guard let id = obj["productID"] as? String, let product = ToolKind(rawValue: id) else {
                throw ImportError(message: L10n.text("第 \(number) 条缺少或包含无效的 \("productID")，整份文件未导入。"))
            }
            tool = product
        } else { tool = fallbackTool }
        func fail(_ field: String) -> ImportError {
            ImportError(message: L10n.text("第 \(number) 条缺少或包含无效的 \(field)，整份文件未导入。"), tool: tool)
        }
        guard let date = UsageRecord.date(obj["timestamp"]), date <= Date().addingTimeInterval(300) else { throw fail("timestamp") }
        let productFormat = requireProductID || obj["productID"] != nil
        let rawModel = (obj["model"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard obj["model"] == nil || obj["model"] is String || (productFormat && obj["model"] is NSNull),
              rawModel.count <= 256, productFormat || !rawModel.isEmpty else { throw fail("model") }
        let model = rawModel.isEmpty ? "unknown" : rawModel
        func count(_ key: String, required: Bool = false) throws -> Int {
            guard let value = obj[key] else { if required { throw fail(key) }; return 0 }
            guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
                  n.doubleValue.isFinite, n.doubleValue >= 0, n.doubleValue <= Double(UsageValueSanitizer.maxTokensPerEvent),
                  n.doubleValue.rounded() == n.doubleValue else { throw fail(key) }
            return n.intValue
        }
        let hasCounts = ["input", "output", "cacheWrite", "cacheRead"].contains { obj[$0] != nil }
        let input = try count("input", required: hasCounts), output = try count("output", required: hasCounts)
        let read = try count("cacheRead"), write = try count("cacheWrite")
        func amount(_ key: String) throws -> Double? {
            guard let value = obj[key] else { return nil }
            guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite,
                  n.doubleValue >= 0, n.doubleValue <= UsageValueSanitizer.maxCostPerEvent else { throw fail(key) }
            return n.doubleValue
        }
        let reported = try amount("costUSD"), billed = try amount("billedCostUSD")
        guard hasCounts || billed != nil || reported != nil else { throw fail("input / output / costUSD") }
        let project = String((obj["project"] as? String ?? "导入用量").prefix(256))
        let session = String((obj["session"] as? String ?? "import").prefix(256))
        let explicitID = (obj["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        if (productFormat || !hasCounts) && (explicitID?.isEmpty != false || (explicitID?.utf8.count ?? 0) > 1024) { throw fail("id") }
        // ID-less historical imports included the original (untrimmed) model spelling in their fallback key.
        let identityModel = productFormat ? model : (obj["model"] as? String ?? model)
        let identity = explicitID.flatMap { $0.isEmpty ? nil : $0 } ?? "\(date.timeIntervalSince1970)|\(identityModel)|\(input)|\(output)|\(write)|\(read)|\(project)|\(session)"
        let displayProject = privateLabel(project, isSession: false)
        let displaySession = privateLabel(session, isSession: true)
        return UsageRecord(id: recordID(tool: tool, externalID: identity),
            timestamp: date, tool: tool, model: model, input: input, output: output, cacheWrite: write, cacheRead: read,
            costUSD: billed ?? reported, project: displayProject, session: tool.rawValue + ":" + displaySession,
            isBilledCost: billed != nil ? true : nil, hasTokenCounts: hasCounts ? nil : false,
            hasCacheBreakdown: obj["cacheRead"] != nil)
    }

    /// Preserve short user labels and keep absolute paths out of the ledger and the dashboard.
    private static func privateLabel(_ label: String, isSession: Bool) -> String {
        let value = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let windowsPath = value.count > 2 && value.utf8.dropFirst().first == 58
            && (value.utf8.dropFirst(2).first == 92 || value.utf8.dropFirst(2).first == 47)
        guard value.hasPrefix("/") || value.hasPrefix("~/") || value.hasPrefix("\\\\") || windowsPath || value.lowercased().hasPrefix("file:") else { return label }
        if isSession { return String(AdditionalUsageScanner.digest(Data(value.utf8)).prefix(24)) }
        let path = URL(string: value).flatMap { $0.isFileURL ? $0.path : nil } ?? value
        return path.replacingOccurrences(of: "\\", with: "/").split(separator: "/").last.map(String.init) ?? "导入用量"
    }

    /// RFC 4180 quoting, escaped quotes, CRLF and embedded newlines.
    static func csv(_ text: String) throws -> [[String]] {
        var rows: [[String]] = [], row: [String] = [], field = "", quoted = false
        var it = text.makeIterator(), next = it.next()
        while let c = next {
            next = it.next()
            if c == "\"" {
                if quoted && next == "\"" { field.append("\""); next = it.next() }
                else { quoted.toggle() }
            } else if c == "," && !quoted { row.append(field); field = "" }
            else if (c == "\n" || c == "\r\n" || c == "\r") && !quoted {
                row.append(field); if row.contains(where: { !$0.isEmpty }) { rows.append(row) }; row = []; field = ""
            } else { field.append(c) }
        }
        guard !quoted else { throw ImportError(message: L10n.text("CSV 引号未闭合。")) }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows
    }
}
