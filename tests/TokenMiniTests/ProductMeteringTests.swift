import XCTest
import SQLite3
import Combine
@testable import TokenMini

final class ProductMeteringTests: XCTestCase {
    private var home: URL!
    private var timestamp: Int!

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        timestamp = Int(Date().timeIntervalSince1970)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: home) }

    private func write(_ contents: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try contents.write(to: url, atomically: true, encoding: .utf8)
    }

    func testNativeProductFilesWhenRequested() throws {
        guard ProcessInfo.processInfo.environment["TOKENMINI_VALIDATE_PRODUCT_METERING"] == "1" else {
            throw XCTSkip("Read-only on-device acceptance is opt-in")
        }
        let reader = ProductSessionScanner(home: FileManager.default.homeDirectoryForCurrentUser)
        let result = reader.scan(cutoff: Calendar.current.date(byAdding: .year, value: -1, to: Date())!)
        XCTAssertTrue(result.failures.isEmpty)
        for tool in [ToolKind.workbuddy, .cursor] {
            let distinct = Dictionary(result.records.filter { $0.tool == tool }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let tokens = distinct.values.reduce(0) { $0 + $1.input + $1.output + $1.cacheRead + $1.cacheWrite }
            print("LOCAL_METERING \(tool.rawValue) records=\(distinct.count) tokens=\(tokens)")
            XCTAssertGreaterThan(tokens, 0)
        }
    }

    @MainActor
    func testPublishedProductUpdatesOnScheduledScanWhenRequested() async throws {
        guard ProcessInfo.processInfo.environment["TOKENMINI_VALIDATE_METERING_TIMER"] == "1" else {
            throw XCTSkip("The scheduled scan acceptance waits for the normal one-minute interval")
        }
        let reader = AdditionalUsageScanner(home: home)
        let catalog = ModelCatalogStore(cache: home.appendingPathComponent("catalog.json"), fetch: { _ in
            throw URLError(.notConnectedToInternet)
        })
        let store = UsageStore(catalogStore: catalog, scanOverride: { reader.scanAll().events })
        let initial = expectation(description: "Initial scan finished")
        let updated = expectation(description: "Scheduled scan publishes the new product and model")
        let first = store.$lastScan.compactMap { $0 }.prefix(1).sink { _ in initial.fulfill() }
        let next = store.$dashboard.filter {
            $0.workbench.pairs[ProductModelPair(product: .qwenWork, model: "timer-model")]?.tokens == 13
        }.prefix(1).sink { _ in updated.fulfill() }
        defer { first.cancel(); next.cancel(); store.stop(); catalog.stop() }
        store.start()
        await fulfillment(of: [initial], timeout: 5)
        XCTAssertTrue(store.dashboard.workbench.pairs.isEmpty)
        let when = Date()
        let record = #"{"productID":"qwenWork","id":"timer-request","timestamp":\#(timestamp!),"model":"timer-model","input":9,"output":4,"billedCostUSD":0.01}"#
        try write(record, to: APIUsageScanner.productDirectory(home: home).appendingPathComponent("timer.jsonl"))
        // No call to refresh() or scanAll() here. The production Timer must trigger the read and UI publication.
        await fulfillment(of: [updated], timeout: 80)
        XCTAssertEqual(try UsageImport.load(home: home).count, 1)
        XCTAssertEqual(store.dashboard.workbench.total.billedUSD, 0.01)
        XCTAssertEqual(store.dashboard.workbench.total.records, 1)
        print("SCHEDULED_METERING records=1 tokens=13 elapsed_seconds=\(Int(Date().timeIntervalSince(when)))")
    }

    func testMixedInboxRefreshCopyDamageAndRestart() throws {
        let directory = APIUsageScanner.productDirectory(home: home)
        let file = directory.appendingPathComponent("agent.jsonl")
        let backup = directory.appendingPathComponent("backup.JSONL")
        let scanner = AdditionalUsageScanner(home: home)
        XCTAssertTrue(scanner.scanAll().events.isEmpty)
        let work = #"{"productID":"qwenWork","id":"r1","timestamp":\#(timestamp!),"model":"reported-model","input":8,"output":3,"cacheRead":7,"cacheWrite":2}"#
        let doubao = #"{"productID":"doubaoWork","id":"r1","timestamp":\#(timestamp!),"billedCostUSD":0.7}"#
        let badModel = #"{"productID":"qwenWork","id":"bad","timestamp":\#(timestamp!),"model":false,"input":100,"output":1}"#
        try write([work, doubao, badModel, "{"].joined(separator: "\n"), to: file)
        let first = scanner.scanAll()
        XCTAssertEqual(first.events.count, 2)
        XCTAssertEqual(first.statuses.first { $0.tool == .qwenWork }?.count, 1)
        XCTAssertNotNil(first.statuses.first { $0.tool == .other })
        XCTAssertFalse(first.statuses.contains { $0.tool == .windsurf }, "Unconfigured catalog entries are not scan statuses")
        let charge = try XCTUnwrap(first.events.first { $0.sourceApp == ToolKind.doubaoWork.rawValue })
        XCTAssertEqual(charge.model, "unknown")
        XCTAssertTrue(charge.isBilledCost)
        XCTAssertFalse(charge.hasTokenCounts)
        XCTAssertEqual(charge.costUSD, 0.7)
        XCTAssertEqual(try UsageImport.load(home: home).count, 2)
        XCTAssertEqual(try APIUsageScanner().scanProducts(home: home), [.qwenWork: 1, .other: 1])

        // A well-formed later row fills missing Token dimensions. A conflicting duplicate keeps the verified counts.
        let detail = #"{"productID":"doubaoWork","id":"r1","timestamp":\#(timestamp!),"model":"actual-model","input":11,"output":5}"#
        try write([work, doubao, detail].joined(separator: "\n"), to: backup)
        try write(work.replacingOccurrences(of: "\"input\":8", with: "\"input\":900"), to: file)
        let next = scanner.scanAll()
        XCTAssertEqual(next.events.count, 2)
        XCTAssertEqual(next.events.first { $0.sourceApp == "qwenWork" }?.inputTokens, 8)
        let filled = try XCTUnwrap(next.events.first { $0.sourceApp == "doubaoWork" })
        XCTAssertEqual(filled.inputTokens, 11)
        XCTAssertTrue(filled.hasTokenCounts)
        XCTAssertEqual(filled.model, "actual-model")
        XCTAssertTrue(filled.isBilledCost)
        XCTAssertNil(next.statuses.first { $0.tool == .other })
        try write("{", to: file)
        try FileManager.default.removeItem(at: backup)
        let restarted = AdditionalUsageScanner(home: home).scanAll()
        XCTAssertEqual(restarted.events.count, 2)
        XCTAssertEqual(try UsageImport.load(home: home).count, 2)
        XCTAssertEqual(restarted.events.first { $0.sourceApp == "doubaoWork" }?.costUSD, 0.7)
    }

    func testAutomaticIDValidationLegacyInboxAndUnpricedRows() throws {
        let scanner = APIUsageScanner()
        let legacy = #"{"id":"r1","timestamp":\#(timestamp!),"model":"m","input":10,"output":4}"#
        let product = #"{"productID":"deepseekAPI","id":"r1","timestamp":\#(timestamp!),"model":"m","input":10,"output":4,"costUSD":0.002}"#
        let badID = product.replacingOccurrences(of: "\"id\":\"r1\"", with: "\"id\":\" \"")
        let badProduct = product.replacingOccurrences(of: "deepseekAPI", with: "invented-product")
        try write(legacy, to: APIUsageScanner.directory(home: home).appendingPathComponent("old.jsonl"))
        try write([product, product, legacy, badID, badProduct].joined(separator: "\n"), to: APIUsageScanner.productDirectory(home: home).appendingPathComponent("mixed.jsonl"))
        XCTAssertEqual(try scanner.scan(home: home), 0)
        XCTAssertEqual(try scanner.scanProducts(home: home), [.deepseekAPI: 1, .other: 2])
        XCTAssertEqual(try scanner.scanProducts(home: home), [.deepseekAPI: 1, .other: 2], "Retain the invalid-line count on unchanged files")
        let rows = try UsageImport.load(home: home)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].costUSD, 0.002)
        XCTAssertFalse(rows[0].event.isBilledCost)
        let manuallyReimported = try UsageImport.parse(Data(product.utf8), format: "jsonl", tool: .other)
        XCTAssertEqual(try UsageImport.save(manuallyReimported, home: home), 0)
        XCTAssertEqual(manuallyReimported[0].id, rows[0].id)
        let oldShape = try XCTUnwrap(try JSONSerialization.jsonObject(with: JSONEncoder().encode(rows[0])) as? [String: Any])
        let oldData = try JSONSerialization.data(withJSONObject: oldShape.filter { !["isBilledCost", "hasTokenCounts"].contains($0.key) })
        let oldRow = try JSONDecoder().decode(UsageRecord.self, from: oldData)
        XCTAssertTrue(oldRow.event.hasTokenCounts)
        XCTAssertFalse(oldRow.event.isBilledCost)
        let missingAmounts = #"{"id":"r","productID":"other","timestamp":\#(timestamp!),"model":"m"}"#
        XCTAssertThrowsError(try UsageImport.productRecord(Data(missingAmounts.utf8)))
        let partialTokens = #"{"id":"r","productID":"other","timestamp":\#(timestamp!),"input":1,"billedCostUSD":1.2}"#
        XCTAssertThrowsError(try UsageImport.productRecord(Data(partialTokens.utf8)))
        let csv = "productID,id,timestamp,model,billedCostUSD\nqwenWork,invoice,\(ISO8601DateFormatter().string(from: Date())),,0.12\n"
        let manual = try XCTUnwrap(UsageImport.parse(Data(csv.utf8), format: "csv", tool: .other).first)
        XCTAssertEqual(manual.tool, .qwenWork)
        XCTAssertEqual(manual.model, "unknown")
        XCTAssertTrue(manual.event.isBilledCost)
        XCTAssertFalse(manual.event.hasTokenCounts)
    }

    func testConcurrentImportsAndOversizedLineKeepVerifiedRows() throws {
        let rows = try (0..<12).map { index in
            try UsageImport.productRecord(Data(#"{"productID":"workbuddy","id":"parallel-\#(index)","timestamp":\#(timestamp!),"input":2,"output":1}"#.utf8))
        }
        let root = try XCTUnwrap(home)
        DispatchQueue.concurrentPerform(iterations: rows.count) { index in
            do { _ = try UsageImport.save([rows[index]], home: root) }
            catch { XCTFail("Concurrent save failed: \(error)") }
        }
        XCTAssertEqual(try UsageImport.load(home: root).count, rows.count)
        let file = APIUsageScanner.productDirectory(home: root).appendingPathComponent("long.jsonl")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        var contents = Data(repeating: 32, count: UsageLogReader.maxLineBytes + 1)
        contents.append(contentsOf: #"\#n{"id":"valid","productID":"other","timestamp":\#(timestamp!),"billedCostUSD":0.1}"#.utf8)
        try contents.write(to: file)
        XCTAssertEqual(try APIUsageScanner().scanProducts(home: root), [.other: 1])
        XCTAssertEqual(try UsageImport.load(home: root).count, rows.count + 1)
    }

    func testWorkBuddyAndGrokUseSourceIdentitiesAndExcludeCreditAndContextTotals() throws {
        let wb = home.appendingPathComponent(".workbuddy/projects/p/s.jsonl")
        let gr = home.appendingPathComponent(".grok/sessions/project/sess/updates.jsonl")
        let work = #"{"type":"function_call","sessionId":"s","timestamp":\#(timestamp!),"providerData":{"messageId":"msg-1","model":"auto","rawUsage":{"prompt_tokens":100,"completion_tokens":20,"total_tokens":120,"prompt_tokens_details":{"cached_tokens":60},"prompt_cache_hit_tokens":60,"cache_creation_input_tokens":5,"credit":88,"completion_tokens_details":{"reasoning_tokens":10}}}}"#
        try write([work, work, work.replacingOccurrences(of: "function_call", with: "function_call_result")].joined(separator: "\n"), to: wb)
        try write(work, to: wb.deletingLastPathComponent().appendingPathComponent("copy.jsonl"))
        let grok = #"{"method":"_x.ai/session/update","timestamp":\#(timestamp!),"params":{"sessionId":"gs","_meta":{"totalTokens":99999},"update":{"sessionUpdate":"turn_completed","prompt_id":"p1","usage":{"inputTokens":120,"outputTokens":12,"totalTokens":132,"costUsdTicks":600000000,"modelUsage":{"grok-build-test":{"inputTokens":100,"outputTokens":10,"cachedReadTokens":60,"cacheCreationTokens":8,"totalTokens":110,"reasoningTokens":5,"costUsdTicks":400000000},"second-model":{"inputTokens":20,"outputTokens":2,"totalTokens":22,"costUsdTicks":200000000}}}}}}"#
        try write([grok, grok, grok.replacingOccurrences(of: "turn_completed", with: "agent_message_chunk")].joined(separator: "\n"), to: gr)
        let bill = #"{"productID":"workbuddy","id":"msg-1","timestamp":\#(timestamp!),"billedCostUSD":0.15}"#
        try write(bill, to: APIUsageScanner.productDirectory(home: home).appendingPathComponent("bill.jsonl"))
        let scanner = AdditionalUsageScanner(home: home)
        let first = scanner.scanAll()
        XCTAssertEqual(first.events.count, 3)
        let found = try XCTUnwrap(first.events.first { $0.sourceApp == "workbuddy" })
        XCTAssertEqual(found.inputTokens, 35)
        XCTAssertEqual(found.outputTokens, 20)
        XCTAssertEqual(found.cacheReadTokens, 60)
        XCTAssertEqual(found.cacheCreationTokens, 5)
        XCTAssertEqual(found.model, "unknown")
        XCTAssertEqual(found.costUSD, 0.15)
        XCTAssertTrue(found.isBilledCost)
        let grokEvents = first.events.filter { $0.sourceApp == "cursor" }
        XCTAssertEqual(grokEvents.count, 2)
        let primary = try XCTUnwrap(grokEvents.first { $0.model == "grok-build-test" })
        XCTAssertEqual(primary.inputTokens, 32)
        XCTAssertEqual(primary.outputTokens, 10)
        XCTAssertEqual(primary.cacheReadTokens, 60)
        XCTAssertEqual(primary.cacheCreationTokens, 8)
        XCTAssertEqual(primary.costUSD, 0.04)
        XCTAssertFalse(primary.isBilledCost)
        XCTAssertEqual(first.statuses.first { $0.tool == .cursor }?.count, 2)
        XCTAssertTrue(first.events.allSatisfy { $0.sourceApp != "grok" })
        try FileManager.default.removeItem(at: wb.deletingLastPathComponent())
        try write("{bad \"turn_completed\"", to: gr)
        XCTAssertEqual(AdditionalUsageScanner(home: home).scanAll().events.count, 3)
    }

    func testOpenCodeUsesOnlyDocumentedGoProviderAndMatchedMessageID() throws {
        let path = home.appendingPathComponent(".local/share/opencode/opencode.db")
        try FileManager.default.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(path.path, &db), SQLITE_OK)
        defer { sqlite3_close(db) }
        XCTAssertEqual(sqlite3_exec(db, "CREATE TABLE message (id TEXT, session_id TEXT, time_created INTEGER, data TEXT)", nil, nil, nil), SQLITE_OK)
        let ms = timestamp! * 1000
        for (id, provider) in [("a", "opencode-go"), ("b", "opencode")] {
            let json = #"{"role":"assistant","providerID":"\#(provider)","modelID":"same-model","time":{"created":\#(ms)},"tokens":{"input":4,"output":2}}"#
            XCTAssertEqual(sqlite3_exec(db, "INSERT INTO message VALUES ('\(id)', 's', \(ms), '\(json)')", nil, nil, nil), SQLITE_OK)
        }
        for (id, body) in [
            ("pending", #"{"time":{"created":\#(ms)},"tokens":{"input":0,"output":0}}"#),
            ("failed", #"{"time":{"created":\#(ms),"completed":\#(ms)},"error":{},"tokens":{"input":0,"output":0}}"#),
            ("spent", #"{"time":{"created":\#(ms),"completed":\#(ms)},"error":{},"tokens":{"input":7,"output":0,"cache":{"read":0}}}"#)
        ] {
            var object = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any])
            object["role"] = "assistant"; object["providerID"] = "opencode"; object["modelID"] = id
            let json = String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
            XCTAssertEqual(sqlite3_exec(db, "INSERT INTO message VALUES ('\(id)', 's', \(ms), '\(json)')", nil, nil, nil), SQLITE_OK)
        }
        let line = #"{"productID":"openCodeGo","id":"a","timestamp":\#(timestamp!),"billedCostUSD":0.02}"#
        try write(line, to: APIUsageScanner.productDirectory(home: home).appendingPathComponent("go.jsonl"))
        let events = AdditionalUsageScanner(home: home).scanAll().events
        XCTAssertEqual(events.count, 3)
        let go = try XCTUnwrap(events.first { $0.sourceApp == ToolKind.openCodeGo.rawValue })
        XCTAssertEqual(go.inputTokens, 4)
        XCTAssertTrue(go.isBilledCost)
        XCTAssertEqual(go.costUSD, 0.02)
        XCTAssertEqual(events.first { $0.sourceApp == "opencode" }?.inputTokens, 4)
        XCTAssertFalse(go.hasCacheBreakdown)
        XCTAssertEqual(events.first { $0.model == "spent" }?.hasCacheBreakdown, true)
        XCTAssertFalse(events.contains { $0.model == "pending" || $0.model == "failed" })
    }

    func testClaudeNativeIDJoinsBillWithoutDroppingNativeCacheDetail() throws {
        let base = home.appendingPathComponent("claude")
        let path = base.appendingPathComponent("projects/p/s.jsonl")
        let date = ISO8601DateFormatter().string(from: Date())
        let native = #"{"timestamp":"\#(date)","requestId":"request-1","message":{"id":"msg-1","model":"observed","usage":{"input_tokens":10,"output_tokens":5,"cache_creation_input_tokens":4,"cache_creation":{"ephemeral_1h_input_tokens":2}}}}"#
        try write(native, to: path)
        let previous = getenv("CLAUDE_CONFIG_DIR").map { String(cString: $0) }
        setenv("CLAUDE_CONFIG_DIR", base.path, 1)
        defer { if let previous { setenv("CLAUDE_CONFIG_DIR", previous, 1) } else { unsetenv("CLAUDE_CONFIG_DIR") } }
        let local = UsageScanner().scanAll()
        let charge = try UsageImport.productRecord(Data(#"{"productID":"claude","id":"msg-1:request-1","timestamp":\#(timestamp!),"billedCostUSD":0.01}"#.utf8)).event
        let distinct = try UsageImport.productRecord(Data(#"{"productID":"claude","id":"another","timestamp":\#(timestamp!),"input":10,"output":5}"#.utf8)).event
        let merged = UsageImport.join(native: local, additional: [charge, distinct])
        XCTAssertEqual(merged.count, 2)
        XCTAssertEqual(merged[0].model, "observed")
        XCTAssertEqual(merged[0].cacheCreation1hTokens, 2)
        XCTAssertEqual(merged[0].costUSD, 0.01)
        XCTAssertTrue(merged[0].isBilledCost)
        XCTAssertTrue(merged[0].hasTokenCounts)
        XCTAssertEqual(merged[1].meteringID, distinct.meteringID)
    }
}

extension ProductMeteringTests {
    func testUnsupportedAndMalformedLedgerRowsSurviveAppendAndSupplement() throws {
        let date = timestamp!
        let source = #"{"id":"existing","productID":"workbuddy","timestamp":\#(date),"model":"m","input":5,"output":2}"#
        let first = try UsageImport.productRecord(Data(source.utf8))
        var known = try XCTUnwrap(try JSONSerialization.jsonObject(with: JSONEncoder().encode(first)) as? [String: Any])
        known["futureAnnotation"] = ["revision": 7]
        var unknown = known
        unknown["tool"] = "next-version-product"
        unknown["id"] = "future-only-id"
        var invalid = known
        invalid["id"] = "bad-counter"
        invalid["input"] = -1
        let location = UsageImport.location(home: home)
        try FileManager.default.createDirectory(at: location.deletingLastPathComponent(), withIntermediateDirectories: true)
        let initial = try JSONSerialization.data(withJSONObject: [known, unknown, invalid], options: [.sortedKeys])
        try initial.write(to: location)
        let scanner = AdditionalUsageScanner(home: home)
        let result = scanner.scanAll()
        XCTAssertEqual(result.events.count, 1)
        XCTAssertNotNil(result.statuses.first { $0.tool == .other })
        XCTAssertEqual(try UsageImport.verifiedLedger(at: location).unreadable, 2)
        let fresh = try UsageImport.productRecord(Data(source.replacingOccurrences(of: "existing", with: "second").utf8))
        XCTAssertEqual(try UsageImport.save([fresh], home: home), 1)
        XCTAssertTrue(try Data(contentsOf: location).starts(with: initial.dropLast()), "A new row leaves original JSON bytes intact")
        let update = #"{"id":"existing","productID":"workbuddy","timestamp":\#(date),"billedCostUSD":0.01}"#
        XCTAssertEqual(try UsageImport.save([UsageImport.productRecord(Data(update.utf8))], home: home), 0)
        let saved = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: location)) as? [[String: Any]])
        XCTAssertEqual(saved.count, 4)
        XCTAssertEqual((saved[0]["futureAnnotation"] as? [String: Int])?["revision"], 7)
        XCTAssertEqual(saved[1]["tool"] as? String, "next-version-product")
        XCTAssertEqual(saved[2]["input"] as? Int, -1)
        let reloaded = AdditionalUsageScanner(home: home).scanAll().events
        XCTAssertEqual(reloaded.count, 2)
        XCTAssertTrue(reloaded.contains { $0.costUSD == 0.01 && $0.isBilledCost })
    }

    func testManualProductBillingNeedsIdentityAndAbsolutePathsArePrivate() throws {
        let bill = #"{"productID":"doubaoWork","timestamp":\#(timestamp!),"billedCostUSD":0.3}"#
        XCTAssertThrowsError(try UsageImport.parse(Data(bill.utf8), format: "jsonl", tool: .other))
        let csv = "productID,timestamp,model,input,output\nworkbuddy,\(ISO8601DateFormatter().string(from: Date())),m,1,2\n"
        XCTAssertThrowsError(try UsageImport.parse(Data(csv.utf8), format: "csv", tool: .workbuddy))
        let sample = #"{"productID":"workbuddy","id":"one","timestamp":\#(timestamp!),"input":1,"output":2,"project":"/Users/private-account/private-directory/example","session":"C:\\private-directory\\workspace"}"#
        let row = try UsageImport.productRecord(Data(sample.utf8))
        XCTAssertEqual(row.project, "example")
        XCTAssertFalse(row.session.contains("private-directory"))
        XCTAssertEqual(try UsageImport.save([row], home: home), 1)
        XCTAssertFalse(try String(contentsOf: UsageImport.location(home: home)).contains("private-"))
    }

    func testClaudeMatchedModelOnlyFillsUnknownAndKeepsExistingAmount() throws {
        let imported = try UsageImport.productRecord(Data(#"{"productID":"claude","id":"msg:req","timestamp":\#(timestamp!),"model":"identified","input":10,"output":3}"#.utf8)).event
        let native = UsageEvent(timestamp: imported.timestamp, model: "unknown", inputTokens: 10, outputTokens: 3,
            cacheCreationTokens: 8, cacheCreation1hTokens: 7, cacheReadTokens: 5, speed: "fast", costUSD: 0.4,
            sourceApp: "claude", project: "p", sessionID: "s", meteringID: imported.meteringID)
        let events = UsageImport.join(native: [native], additional: [imported])
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].model, "identified")
        XCTAssertEqual(events[0].costUSD, 0.4)
        XCTAssertEqual(events[0].cacheCreation1hTokens, 7)
    }

    func testTraePreviewReadsHistoricalCopyAndOnlyWritesItsOwnDirectory() throws {
        let end = timestamp!, start = end - 30 * 86400
        let old = UsageRecord(id: "traeWork:prior", timestamp: Date(timeIntervalSince1970: Double(start - 60)), tool: .traeWork,
                              model: "previous", input: 4, output: 3)
        let new = UsageRecord(id: "traeWork:recent", timestamp: Date(timeIntervalSince1970: Double(end - 60)), tool: .traeWork,
                              model: "current", input: 5, output: 1)
        let formal = TraeUsageClient.cacheURL(home: home, supportDirectory: "TokenMini")
        let preview = TraeUsageClient.cacheURL(home: home, supportDirectory: "TokenMini-Workbench")
        let original = try JSONEncoder().encode([old])
        try FileManager.default.createDirectory(at: formal.deletingLastPathComponent(), withIntermediateDirectories: true)
        try original.write(to: formal)
        XCTAssertEqual(try TraeUsageClient.cached(home: home, supportDirectory: "TokenMini-Workbench").map(\.id), [old.id])
        try TraeUsageClient.saveCompletedWindow([new], start: start, end: end, home: home, supportDirectory: "TokenMini-Workbench")
        XCTAssertEqual(try Data(contentsOf: formal), original)
        XCTAssertTrue(FileManager.default.fileExists(atPath: preview.path))
        XCTAssertEqual(Set(try TraeUsageClient.cached(home: home, supportDirectory: "TokenMini-Workbench").map(\.id)), [old.id, new.id])
        XCTAssertEqual(try TraeUsageClient.cached(home: home, supportDirectory: "TokenMini").map(\.id), [old.id])
    }

    func testCodexKnownZeroCacheAndAbsentCacheSurviveRestart() throws {
        let folder = home.appendingPathComponent("rollouts")
        let ledger = home.appendingPathComponent("codex.plist")
        let t = ISO8601DateFormatter().string(from: Date())
        let missing = #"{"timestamp":"\#(t)","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":12,"output_tokens":1}}}}"#
        let zero = #"{"timestamp":"\#(t)","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":13,"cached_input_tokens":0,"output_tokens":1}}}}"#
        try write([missing, zero].joined(separator: "\n"), to: folder.appendingPathComponent("rollout-coverage.jsonl"))
        let first = CodexScanner(baseDirectories: [folder], ledgerURL: ledger).scanAll()
        XCTAssertEqual(first.map(\.hasCacheBreakdown), [false, true])
        try FileManager.default.removeItem(at: folder)
        XCTAssertEqual(CodexScanner(baseDirectories: [folder], ledgerURL: ledger).scanAll().map(\.hasCacheBreakdown), [false, true])
    }
}
