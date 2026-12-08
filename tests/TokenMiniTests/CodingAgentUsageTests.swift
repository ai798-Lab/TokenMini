import XCTest
import SQLite3
@testable import TokenMini

/// DeepSeek Harness 与 MiniMax Code 的本地计量口径回归。
final class CodingAgentUsageTests: XCTestCase {
    private func makeHome() -> URL {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        return home
    }

    private func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    private func execute(_ sql: String, at path: URL) throws {
        try FileManager.default.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(path.path, &db), SQLITE_OK)
        defer { sqlite3_close(db) }
        var error: UnsafeMutablePointer<CChar>?
        let status = sqlite3_exec(db, sql, nil, nil, &error)
        let message = error.map { String(cString: $0) } ?? ""
        if let error { sqlite3_free(error) }
        XCTAssertEqual(status, SQLITE_OK, message)
    }

    private var cutoff: Date { Date().addingTimeInterval(-90 * 86400) }

    func testDeepSeekHarnessCountsEachCallOnce() throws {
        let home = makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let now = Int(Date().timeIntervalSince1970 * 1000)
        let old = now - Int(100 * 86400 * 1000)
        let usage = #"{"inputTokens":1000,"outputTokens":200,"cacheReadTokens":300,"cacheWriteTokens":40,"totalTokens":1540}"#
        let lines = [
            #"{"type":"session","version":4,"id":"session-abc","createdAt":\#(now),"cwd":"/Users/me/proj"}"#,
            #"{"type":"request/header","seq":1,"time":\#(now),"data":{"header":{"config":{"provider":"deepseek-account","model":"deepseek-flash"}}}}"#,
            #"{"type":"assistant/message","seq":2,"time":\#(now),"data":{"turn":1,"step":1,"message":{"role":"assistant","id":"m1","source":{"kind":"model","model":"deepseek-flash","replayState":{"response":{"model":"deepseek-flash"}}}},"usage":\#(usage),"stream":[{"chunk":{"usage":\#(usage)}}]}}"#,
            #"{"type":"assistant/chunk","seq":3,"time":\#(now),"data":{"chunk":{"usage":\#(usage)}}}"#,
            #"{"type":"assistant/message","seq":4,"time":\#(now),"data":{"message":{"role":"assistant"},"usage":{"inputTokens":0,"outputTokens":0,"cacheReadTokens":0,"cacheWriteTokens":0,"totalTokens":0}}}"#,
            #"{"type":"assistant/message","seq":5,"time":\#(now + 1000),"data":{"message":{"role":"assistant","source":{"kind":"model","model":"deepseek-v4-flash"}},"usage":{"inputTokens":500,"outputTokens":100,"totalTokens":700,"cacheReadTokens":100,"reasoningTokens":50}}}"#,
            #"{"type":"assistant/message","seq":6,"time":\#(old),"data":{"message":{"role":"assistant"},"usage":{"inputTokens":9,"outputTokens":9,"totalTokens":18}}}"#
        ]
        let file = home.appendingPathComponent(".dsh/sessions/--Users-me-proj--/session-abc/session.v4.jsonl")
        try write(lines.joined(separator: "\n") + "\n", to: file)

        let scanner = DeepSeekHarnessScanner(home: home)
        let first = scanner.scanAll(cutoff: cutoff)
        XCTAssertEqual(first.failures, 0)
        // stream[].chunk.usage 与 assistant/chunk 是同一次调用的重复快照,零用量与超窗口事件都不计。
        XCTAssertEqual(first.records.count, 2)

        let a = try XCTUnwrap(first.records.first)
        XCTAssertEqual(a.tool, .deepseekHarness)
        XCTAssertEqual(a.input, 1000)
        XCTAssertEqual(a.output, 200)
        XCTAssertEqual(a.cacheRead, 300)
        XCTAssertEqual(a.cacheWrite, 40)
        XCTAssertEqual(a.model, "deepseek-flash")
        XCTAssertEqual(a.project, "proj")
        XCTAssertEqual(a.session, "dsh:session-abc")
        XCTAssertTrue(PricedEvent.from(a.event).isPriced)
        XCTAssertGreaterThan(PricedEvent.from(a.event).cost.total, 0)

        let b = try XCTUnwrap(first.records.last)
        XCTAssertEqual(b.input, 500)
        XCTAssertEqual(b.output, 100, "reasoningTokens 已含在 outputTokens 内,不能相加")
        XCTAssertEqual(b.cacheRead, 100)
        XCTAssertEqual(b.cacheWrite, 0)
        XCTAssertEqual(b.model, "deepseek-v4-flash")
        XCTAssertNotEqual(a.id, b.id)

        // size/mtime 未变时走缓存,重复扫描结果一致。
        XCTAssertEqual(scanner.scanAll(cutoff: cutoff).records.map(\.id), first.records.map(\.id))

        // 会话追加后重新解析,新增一条。
        let appended = lines + [#"{"type":"assistant/message","seq":7,"time":\#(now + 2000),"data":{"message":{"role":"assistant"},"usage":{"inputTokens":1,"outputTokens":2,"cacheReadTokens":0,"cacheWriteTokens":0,"totalTokens":3}}}"#]
        try write(appended.joined(separator: "\n") + "\n", to: file)
        XCTAssertEqual(scanner.scanAll(cutoff: cutoff).records.count, 3)
    }

    func testOutOfRangeSequenceUsesFallbackIdentity() throws {
        let home = makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let now = Int(Date().timeIntervalSince1970)
        let line = #"{"type":"assistant/message","seq":1e30,"time":\#(now),"data":{"usage":{"inputTokens":1e30,"outputTokens":1e30,"cacheReadTokens":1e30,"cacheWriteTokens":1e30}}}"#
        try write([line, line].joined(separator: "\n"),
                  to: home.appendingPathComponent(".dsh/sessions/project/session-x/session.jsonl"))
        let result = DeepSeekHarnessScanner(home: home).scanAll(cutoff: cutoff)
        XCTAssertEqual(result.failures, 0)
        XCTAssertEqual(result.records.count, 1)
        let row = try XCTUnwrap(result.records.first)
        XCTAssertFalse(row.id.contains("|seq:"))
        XCTAssertEqual([row.input, row.output, row.cacheRead, row.cacheWrite],
                       Array(repeating: UsageValueSanitizer.maxTokensPerEvent, count: 4))
    }

    func testDeepSeekHarnessReportsUnreadableArchive() throws {
        let home = makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        try write("not a zstd frame", to: home.appendingPathComponent(".dsh/sessions/--p--/session-x/session.v4.jsonl.zstd"))
        let result = DeepSeekHarnessScanner(home: home).scanAll(cutoff: cutoff)
        XCTAssertEqual(result.failures, 1, "读取失败必须报出来,不能当成没有用量")
        XCTAssertTrue(result.records.isEmpty)
    }

    func testMiniMaxCodeLedgersAndUnknownCost() throws {
        let home = makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let now = Int(Date().timeIntervalSince1970 * 1000)
        let old = now - Int(200 * 86400 * 1000)
        try execute("""
        CREATE TABLE local_runtime_token_usage (id INTEGER PRIMARY KEY, session_id TEXT, agent_name TEXT, framework_type TEXT, turn_id TEXT, model TEXT, ts INTEGER, input_tokens INTEGER, output_tokens INTEGER, reasoning_tokens INTEGER, cache_read_tokens INTEGER, cache_write_tokens INTEGER, cost_usd REAL, raw TEXT);
        CREATE TABLE local_runtime_sessions (session_id TEXT PRIMARY KEY, workspace_dir TEXT, project_id INTEGER);
        CREATE TABLE local_runtime_projects (project_id INTEGER PRIMARY KEY, workspace_dir TEXT, display_name TEXT);
        INSERT INTO local_runtime_projects VALUES (7, '/Users/me/proj', 'proj'), (1, NULL, NULL);
        INSERT INTO local_runtime_sessions VALUES ('mvs_a', '/Users/me/proj', 7), ('mvs_b', '/Users/me/.mavis/sessions/mvs_b/workspace', 1);
        INSERT INTO local_runtime_token_usage VALUES (1, 'mvs_a', 'mavis', 'pi-agent', 't1', 'minimax/MiniMax-M4', \(now), 100, 20, 0, 300, 0, 0.0, NULL);
        INSERT INTO local_runtime_token_usage VALUES (2, 'mvs_b', 'mavis', 'pi-agent', 't2', 'minimax/MiniMax-M2.7', \(now), 10, 5, 0, 0, 0, 0.25, NULL);
        INSERT INTO local_runtime_token_usage VALUES (3, 'mvs_a', 'mavis', 'pi-agent', 't3', 'minimax/MiniMax-M4', \(old), 1, 1, 0, 0, 0, 0.0, NULL);
        INSERT INTO local_runtime_token_usage VALUES (4, 'mvs_a', 'mavis', 'pi-agent', 't4', 'minimax/MiniMax-M4', \(now), 0, 0, 0, 0, 0, 0.0, NULL);
        INSERT INTO local_runtime_token_usage VALUES (5, 'mvs_a', 'mavis', 'pi-agent', 't5', 'minimax/MiniMax-M4-unpublished', \(now), 3, 1, 0, 0, 0, 0.0, NULL);
        """, at: home.appendingPathComponent(".minimax/v2/sqlite/runtime-state.sqlite"))
        try execute("""
        CREATE TABLE token_usage (id INTEGER PRIMARY KEY, session_id TEXT, agent_name TEXT, framework_type TEXT, turn_id TEXT, model TEXT, ts INTEGER, input_tokens INTEGER, output_tokens INTEGER, reasoning_tokens INTEGER, cache_read_tokens INTEGER, cache_write_tokens INTEGER, cost_usd REAL, raw TEXT);
        CREATE TABLE sessions (session_id TEXT PRIMARY KEY, workspace_dir TEXT);
        INSERT INTO sessions VALUES ('mvs_c', '/Users/me/legacy');
        INSERT INTO token_usage VALUES (1, 'mvs_c', 'mavis', 'opencode', 't1', 'minimax/MiniMax-M3', \(now), 7, 3, 0, 0, 0, 0.5, NULL);
        """, at: home.appendingPathComponent(".minimax/sqlite.db"))

        let result = MiniMaxCodeScanner(home: home).scanAll(cutoff: cutoff)
        XCTAssertEqual(result.failures, 0)
        XCTAssertEqual(result.records.count, 4, "超窗口与零用量行不计")
        XCTAssertEqual(Set(result.records.map(\.id)).count, 4, "两个库的整数 id 相同也不能撞")

        let m4 = try XCTUnwrap(result.records.first { $0.model == "minimax/MiniMax-M4" })
        XCTAssertEqual(m4.tool, .minimaxCode)
        XCTAssertEqual(m4.project, "proj")
        XCTAssertEqual(m4.input, 100)
        XCTAssertEqual(m4.cacheRead, 300)
        XCTAssertNil(m4.costUSD, "运行时 0 费用是缺价格,不能当成权威的 0 元")

        // 官方未公布的型号必须保持待定价:内置价格表是精确匹配,不会继承 M4 的价格。
        let unpublished = try XCTUnwrap(result.records.first { $0.model == "minimax/MiniMax-M4-unpublished" })
        XCTAssertNil(unpublished.costUSD)
        XCTAssertFalse(PricedEvent.from(unpublished.event).isPriced)

        let m27 = try XCTUnwrap(result.records.first { $0.model == "minimax/MiniMax-M2.7" })
        XCTAssertEqual(m27.project, "MiniMax Code", "会话临时工作区不是项目目录")
        XCTAssertEqual(m27.costUSD, 0.25)
        XCTAssertEqual(PricedEvent.from(m27.event).cost.total, 0.25, accuracy: 0.0001)

        let m3 = try XCTUnwrap(result.records.first { $0.model == "minimax/MiniMax-M3" })
        XCTAssertEqual(m3.project, "legacy")
        XCTAssertEqual(m3.costUSD, 0.5)
    }

    func testRecentUsageBeyondOneMillionHistoricalRows() throws {
        let home = makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let boundary = 1_700_000_000
        try execute("""
        CREATE TABLE token_usage (id INTEGER PRIMARY KEY, session_id TEXT, model TEXT, ts INTEGER,
            input_tokens INTEGER, output_tokens INTEGER, cache_read_tokens INTEGER,
            cache_write_tokens INTEGER, cost_usd REAL);
        CREATE TABLE sessions (session_id TEXT PRIMARY KEY, workspace_dir TEXT);
        WITH RECURSIVE ids(n) AS (VALUES(1) UNION ALL SELECT n + 1 FROM ids WHERE n < 1000000)
        INSERT INTO token_usage(id, ts) SELECT n, \(boundary - 1) FROM ids;
        INSERT INTO token_usage(session_id, ts, input_tokens) VALUES
            ('old-ms', \(boundary * 1000 - 1), 1),
            ('seconds', \(boundary), 1),
            ('millis', \(boundary * 1000), 1);
        """, at: home.appendingPathComponent(".minimax/sqlite.db"))
        let result = MiniMaxCodeScanner(home: home).scanAll(cutoff: Date(timeIntervalSince1970: Double(boundary)))
        XCTAssertEqual(result.failures, 0)
        XCTAssertEqual(result.records.map(\.session).sorted(), ["minimax:millis", "minimax:seconds"])
    }

    func testAdditionalScannerPublishesBothSources() throws {
        let home = makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let now = Int(Date().timeIntervalSince1970 * 1000)
        let lines = [
            #"{"type":"session","version":4,"id":"session-abc","createdAt":\#(now),"cwd":"/Users/me/proj"}"#,
            #"{"type":"assistant/message","seq":2,"time":\#(now),"data":{"message":{"role":"assistant","source":{"model":"deepseek-flash"}},"usage":{"inputTokens":100,"outputTokens":10,"cacheReadTokens":0,"cacheWriteTokens":0,"totalTokens":110}}}"#
        ]
        try write(lines.joined(separator: "\n") + "\n",
                  to: home.appendingPathComponent(".dsh/sessions/--Users-me-proj--/session-abc/session.v4.jsonl"))
        try execute("""
        CREATE TABLE local_runtime_token_usage (id INTEGER PRIMARY KEY, session_id TEXT, agent_name TEXT, framework_type TEXT, turn_id TEXT, model TEXT, ts INTEGER, input_tokens INTEGER, output_tokens INTEGER, reasoning_tokens INTEGER, cache_read_tokens INTEGER, cache_write_tokens INTEGER, cost_usd REAL, raw TEXT);
        CREATE TABLE local_runtime_sessions (session_id TEXT PRIMARY KEY, workspace_dir TEXT, project_id INTEGER);
        CREATE TABLE local_runtime_projects (project_id INTEGER PRIMARY KEY, workspace_dir TEXT, display_name TEXT);
        INSERT INTO local_runtime_token_usage VALUES (1, 'mvs_a', 'mavis', 'pi-agent', 't1', 'minimax/MiniMax-M4', \(now), 50, 5, 0, 0, 0, 0.0, NULL);
        """, at: home.appendingPathComponent(".minimax/v2/sqlite/runtime-state.sqlite"))

        let result = AdditionalUsageScanner(home: home).scanAll()
        XCTAssertTrue(result.events.contains { $0.sourceApp == ToolKind.deepseekHarness.rawValue })
        XCTAssertTrue(result.events.contains { $0.sourceApp == ToolKind.minimaxCode.rawValue })
        let counts = Dictionary(uniqueKeysWithValues: result.statuses.map { ($0.tool, $0.count) })
        XCTAssertEqual(counts[.deepseekHarness], 1)
        XCTAssertEqual(counts[.minimaxCode], 1)
    }
}
