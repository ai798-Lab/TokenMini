import Foundation

/// Both file inboxes feed the existing atomic metering ledger. Input files and the producer's account stay untouched.
final class APIUsageScanner {
    private struct CachedFile {
        let size: Int
        let modified: Date
        let attributesChanged: Date
        let errors: [ToolKind: Int]
    }
    private var cache: [URL: CachedFile] = [:]

    static func directory(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        home.appendingPathComponent("Library/Application Support/TokenMini/api-usage/deepseek")
    }

    static func productDirectory(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        home.appendingPathComponent("Library/Application Support/TokenMini/product-usage")
    }

    /// Existing DeepSeek bridge and its callers keep their original location, ID format, and return value.
    func scan(home: URL) throws -> Int {
        try ingest(directory: Self.directory(home: home), home: home, fixedTool: .deepseekAPI).values.reduce(0, +)
    }

    func scanProducts(home: URL) throws -> [ToolKind: Int] {
        try ingest(directory: Self.productDirectory(home: home), home: home, fixedTool: nil)
    }

    private func ingest(directory: URL, home: URL, fixedTool: ToolKind?) throws -> [ToolKind: Int] {
        let files: [URL]
        do {
            files = try FileManager.default.contentsOfDirectory(at: directory,
                includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey, .attributeModificationDateKey, .isRegularFileKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles]).filter { $0.pathExtension.lowercased() == "jsonl" }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile { files = [] }
        let visited = Set(files)
        cache = cache.filter { $0.key.deletingLastPathComponent().path != directory.path || visited.contains($0.key) }
        var errors: [ToolKind: Int] = [:]
        var completed: [URL: CachedFile] = [:]
        var rows: [UsageRecord] = []
        let unknown = fixedTool ?? .other
        for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            var fileErrors: [ToolKind: Int] = [:]
            do {
                let values = try file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .attributeModificationDateKey, .isRegularFileKey, .isSymbolicLinkKey])
                guard values.isRegularFile == true, values.isSymbolicLink != true else { continue }
                let size = values.fileSize ?? 0, modified = values.contentModificationDate ?? .distantPast
                let changed = values.attributeModificationDate ?? .distantPast
                if let hit = cache[file], hit.size == size, hit.modified == modified, hit.attributesChanged == changed {
                    errors.merge(hit.errors, uniquingKeysWith: +)
                    continue
                }
                try UsageLogReader.forEachLine(at: file, onOversized: { fileErrors[unknown, default: 0] += 1 }) { line in
                    autoreleasepool {
                        do {
                            if let fixedTool {
                                let parsed = try UsageImport.parse(line, format: "jsonl", tool: fixedTool)
                                guard parsed.allSatisfy({ $0.tool == fixedTool }) else { fileErrors[fixedTool, default: 0] += 1; return }
                                rows.append(contentsOf: parsed)
                            } else {
                                rows.append(try UsageImport.productRecord(line))
                            }
                        } catch { fileErrors[fixedTool ?? (error as? UsageImport.ImportError)?.tool ?? .other, default: 0] += 1 }
                    }
                }
                completed[file] = CachedFile(size: size, modified: modified, attributesChanged: changed, errors: fileErrors)
            } catch { fileErrors[unknown, default: 0] += 1 }
            errors.merge(fileErrors, uniquingKeysWith: +)
        }
        // Never mark files as processed before persistence succeeds. A malformed line does not hide its valid siblings.
        if !rows.isEmpty { _ = try UsageImport.save(rows, home: home) }
        cache.merge(completed) { _, new in new }
        return errors
    }
}
