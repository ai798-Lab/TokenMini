import Foundation
import SQLite3

/// MiniMax Code 本机用量账本扫描器(只读)。
/// 数据源:
/// - ~/.minimax/v2/sqlite/runtime-state.sqlite 的 local_runtime_token_usage(当前运行时)
/// - ~/.minimax/sqlite.db 的同构 token_usage(旧运行时)
/// 每次模型调用一行,库内 id 唯一。
///
/// 口径:
/// - 两个库的整数 id 会相撞,去重键按 session_id 命名空间。
/// - cost_usd 为 0 表示运行时没有该模型价格(如 MiniMax-M4),不是"已计价 0 元";
///   按未知处理,交给 TokenMini 估价或标记待定价。正数费用才作为权威费用。
/// - 会话工作区常是 ~/.mavis/sessions/mvs_*/workspace 这类临时目录,不能当项目名;
///   优先取项目表登记的工作区,其次会话工作区,都没有才退回工具名。
///
/// 线程契约:只在 UsageStore 的串行 scanQueue 上调用。
final class MiniMaxCodeScanner: @unchecked Sendable {
    struct Result: Sendable { var records: [UsageRecord]; var failures: Int }

    private enum Failure: Error { case open, query }
    private struct Source { let path: String; let sql: String }

    static let fallbackProject = "MiniMax Code"

    private static let timestampUnitBoundary: Int64 = 100_000_000_000
    /// 两类账本都可能混用秒和毫秒。分开查询两个范围，可利用已有 ts 索引。
    private static let recentUsage = """
    WHERE (u.ts >= ?1 AND u.ts <= \(timestampUnitBoundary))
       OR (u.ts > \(timestampUnitBoundary) AND u.ts >= ?2)
    """
    private static let v2SQL = """
    SELECT u.id, u.session_id, u.model, u.ts, u.input_tokens, u.output_tokens,
           u.cache_read_tokens, u.cache_write_tokens, u.cost_usd,
           s.workspace_dir, p.workspace_dir, p.display_name
    FROM local_runtime_token_usage u
    LEFT JOIN local_runtime_sessions s ON s.session_id = u.session_id
    LEFT JOIN local_runtime_projects p ON p.project_id = s.project_id
    \(recentUsage)
    """
    private static let legacySQL = """
    SELECT u.id, u.session_id, u.model, u.ts, u.input_tokens, u.output_tokens,
           u.cache_read_tokens, u.cache_write_tokens, u.cost_usd,
           s.workspace_dir, NULL, NULL
    FROM token_usage u
    LEFT JOIN sessions s ON s.session_id = u.session_id
    \(recentUsage)
    """

    private let home: URL

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser) { self.home = home }

    func scanAll(cutoff: Date) -> Result {
        var records: [UsageRecord] = []
        var failures = 0
        var seen = Set<String>()
        let sources = [
            Source(path: home.appendingPathComponent(".minimax/v2/sqlite/runtime-state.sqlite").path,
                   sql: Self.v2SQL),
            Source(path: home.appendingPathComponent(".minimax/sqlite.db").path, sql: Self.legacySQL)
        ]
        for source in sources where FileManager.default.fileExists(atPath: source.path) {
            do {
                for row in try read(source: source, cutoff: cutoff) where seen.insert(row.id).inserted {
                    records.append(row)
                }
            } catch {
                failures += 1     // 读失败要报出来,不能当成"没有用量"
            }
        }
        return Result(records: records, failures: failures)
    }

    private func read(source: Source, cutoff: Date) throws -> [UsageRecord] {
        var db: OpaquePointer?
        guard sqlite3_open_v2(source.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            if db != nil { sqlite3_close(db) }
            throw Failure.open
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 500)
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, source.sql, -1, &statement, nil) == SQLITE_OK else { throw Failure.query }
        defer { sqlite3_finalize(statement) }
        let seconds = cutoff.timeIntervalSince1970
        guard sqlite3_bind_double(statement, 1, seconds) == SQLITE_OK,
              sqlite3_bind_double(statement, 2, seconds * 1000) == SQLITE_OK else { throw Failure.query }

        var rows: [UsageRecord] = []
        var step = sqlite3_step(statement)
        while step == SQLITE_ROW {
            defer { step = sqlite3_step(statement) }
            guard let session = Self.text(statement, 1), !session.isEmpty,
                  let when = Self.date(statement, 3), when >= cutoff else { continue }
            let input = Self.tokens(statement, 4), output = Self.tokens(statement, 5)
            let cacheRead = Self.tokens(statement, 6), cacheWrite = Self.tokens(statement, 7)
            guard input + output + cacheRead + cacheWrite > 0 else { continue }
            let rawID = Self.text(statement, 0) ?? String(sqlite3_column_int64(statement, 0))
            let model = (Self.text(statement, 2) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            // 0 费用是"运行时没有价格",不是权威账单;只有正数才覆盖 TokenMini 的估价。
            let cost: Double? = sqlite3_column_type(statement, 8) == SQLITE_NULL
                ? nil : UsageValueSanitizer.cost(sqlite3_column_double(statement, 8))
            rows.append(UsageRecord(
                id: "minimax:" + session + ":" + rawID,
                timestamp: when,
                tool: .minimaxCode,
                model: model.isEmpty ? "unknown" : model,
                input: input, output: output, cacheWrite: cacheWrite, cacheRead: cacheRead,
                costUSD: (cost ?? 0) > 0 ? cost : nil,
                project: Self.project(sessionWorkspace: Self.text(statement, 9),
                                      projectWorkspace: Self.text(statement, 10),
                                      displayName: Self.text(statement, 11)),
                session: "minimax:" + session, hasCacheBreakdown: sqlite3_column_type(statement, 6) != SQLITE_NULL))
        }
        guard step == SQLITE_DONE else { throw Failure.query }
        return rows
    }

    private static func text(_ statement: OpaquePointer?, _ index: Int32) -> String? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL,
              let raw = sqlite3_column_text(statement, index) else { return nil }
        let value = String(cString: raw).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private static func tokens(_ statement: OpaquePointer?, _ index: Int32) -> Int {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL else { return 0 }
        return UsageValueSanitizer.tokens(Double(sqlite3_column_int64(statement, index)))
    }

    private static func date(_ statement: OpaquePointer?, _ index: Int32) -> Date? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL else { return nil }
        let value = sqlite3_column_double(statement, index)
        guard value.isFinite, value > 0 else { return nil }
        return Date(timeIntervalSince1970: value > Double(timestampUnitBoundary) ? value / 1000 : value)
    }

    private static func project(sessionWorkspace: String?, projectWorkspace: String?, displayName: String?) -> String {
        for candidate in [projectWorkspace, sessionWorkspace] {
            guard let candidate, !candidate.isEmpty, !isSessionWorkspace(candidate) else { continue }
            let name = (candidate as NSString).lastPathComponent.trimmingCharacters(in: .whitespaces)
            if !name.isEmpty, name != "/", name != "." { return name }
        }
        if let displayName, !displayName.isEmpty { return displayName }
        return fallbackProject
    }

    /// ~/.mavis/sessions/mvs_*/workspace 之类的会话临时工作区不是项目目录。
    private static func isSessionWorkspace(_ path: String) -> Bool {
        let url = URL(fileURLWithPath: path)
        return url.lastPathComponent == "workspace"
            && url.deletingLastPathComponent().lastPathComponent.hasPrefix("mvs_")
    }
}
