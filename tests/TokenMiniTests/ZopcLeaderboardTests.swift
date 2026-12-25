import AppKit
import XCTest
@testable import TokenMini

private final class MockZopcURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest, Data?) throws -> (Int, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        var bodyData = request.httpBody
        if bodyData == nil, let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var buf = Data()
            var chunk = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let n = stream.read(&chunk, maxLength: chunk.count)
                if n > 0 { buf.append(chunk, count: n) } else { break }
            }
            bodyData = buf
        }
        do {
            guard let handler = Self.handler else { throw URLError(.badServerResponse) }
            let (status, data) = try handler(request, bodyData)
            let response = HTTPURLResponse(
                url: request.url ?? URL(string: "https://zopc.test")!,
                statusCode: status,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

final class ZopcLeaderboardTests: XCTestCase {
    func testSixteenBuiltinAvatarsHaveValidSixteenBySixteenGrids() {
        XCTAssertEqual(ZopcBuiltinAvatars.all.count, 16)
        XCTAssertEqual(Set(ZopcBuiltinAvatars.all.map(\.id)).count, 16)
        for spec in ZopcBuiltinAvatars.all {
            XCTAssertEqual(spec.grid.count, 16, "Avatar \(spec.id) should have 16 rows")
            for row in spec.grid {
                XCTAssertEqual(row.count, 16, "Avatar \(spec.id) row should have 16 columns")
            }
        }
        XCTAssertNotNil(ZopcBuiltinAvatars.spec(for: "sym-mobius"))
        XCTAssertNotNil(ZopcBuiltinAvatars.spec(for: "sym-prism"))
        XCTAssertNotNil(ZopcBuiltinAvatars.spec(for: "sym-wave"))
    }

    func testAvatarProcessorCropsToSquare512PNGWithValidSHA256() throws {
        // 创建一个 200×100 非正方形测试 PNG
        let rep = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 200,
            pixelsHigh: 100,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        let srcPng = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        let processed = try ZopcAvatarImageProcessor.processSquare512PNG(from: srcPng)
        XCTAssertEqual(processed.width, 512)
        XCTAssertEqual(processed.height, 512)
        XCTAssertEqual(processed.mime, "image/png")
        XCTAssertEqual(processed.sha256Hex.count, 64)
        let decoded = try XCTUnwrap(NSBitmapImageRep(data: processed.pngData))
        XCTAssertEqual(decoded.pixelsWide, 512)
        XCTAssertEqual(decoded.pixelsHigh, 512)
    }

    @MainActor
    func testZopcOtpLoginProfileEditingAndLeaderboardSync() async throws {
        var currentNickname = "林舟"
        var currentAvatarRef = "sym-pyramid"
        var currentAvatarVersion = "v1"
        var currentPublic = true
        var verifiedClient: String?

        MockZopcURLProtocol.handler = { req, body in
            let path = req.url?.path ?? ""
            let jsonBody = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]

            switch path {
            case "/auth/otp/send":
                return (200, Data(#"{"ok":true,"retryAfterSeconds":45}"#.utf8))
            case "/auth/otp/verify":
                verifiedClient = jsonBody["client"] as? String
                return (200, Data(#"{"ok":true,"token":"acc_123","refreshToken":"ref_456"}"#.utf8))
            case "/member/profile/nickname":
                currentNickname = (jsonBody["nickname"] as? String) ?? currentNickname
                return (200, Data("{\"ok\":true,\"nickname\":\"\(currentNickname)\"}".utf8))
            case "/member/avatar/select-builtin":
                XCTAssertEqual(jsonBody["visibility"] as? String, "self")
                XCTAssertEqual(jsonBody["expectedProfileVersion"] as? String, currentAvatarVersion)
                currentAvatarRef = (jsonBody["avatarId"] as? String) ?? currentAvatarRef
                currentAvatarVersion = "v2"
                return (200, Data("{\"ok\":true,\"profileVersion\":\"v2\",\"avatarRef\":\"\(currentAvatarRef)\"}".utf8))
            case "/tokenmini/me/privacy":
                currentPublic = (jsonBody["publicProfile"] as? Bool) ?? currentPublic
                return (200, Data(#"{"ok":true}"#.utf8))
            case "/tokenmini/rankings/me":
                let payload = """
                {
                  "ok": true,
                  "period": "week",
                  "periodStart": "2026-12-14",
                  "profile": {
                    "id": "tm_abc",
                    "displayId": "ZOPC 017",
                    "memberCode": "ZOPC 017",
                    "isMember": true,
                    "nickname": "\(currentNickname)",
                    "avatarRef": "\(currentAvatarRef)",
                    "avatarUrl": null,
                    "avatarProfileVersion": "\(currentAvatarVersion)",
                    "displayMode": "\(currentPublic ? "public" : "masked")",
                    "publicProfile": \(currentPublic ? "true" : "false"),
                    "joinedAt": "2026-12-14T00:00:00Z"
                  },
                  "tokens": { "rank": 2, "value": 563200000 },
                  "cost": { "rank": 3, "value": 642800000 }
                }
                """
                return (200, Data(payload.utf8))
            case "/tokenmini/rankings":
                let payload = """
                {
                  "ok": true,
                  "metric": "tokens",
                  "period": "week",
                  "periodStart": "2026-12-14",
                  "entries": [
                    {
                      "rank": 1,
                      "userId": "tm_abc",
                      "name": "\(currentNickname)",
                      "displayId": "ZOPC 017",
                      "memberCode": "ZOPC 017",
                      "isMember": true,
                      "avatarRef": "\(currentAvatarRef)",
                      "avatarUrl": null,
                      "isMasked": \(!currentPublic ? "true" : "false"),
                      "isMe": true,
                      "value": 563200000,
                      "tokens": 563200000,
                      "costMicroUsd": 642800000
                    }
                  ]
                }
                """
                return (200, Data(payload.utf8))
            default:
                return (404, Data(#"{"ok":false,"error":"not_found"}"#.utf8))
            }
        }
        defer { MockZopcURLProtocol.handler = nil }

        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [MockZopcURLProtocol.self]
        let store = LeaderboardStore(
            baseURL: URL(string: "https://zopc.test")!,
            sessionConfiguration: cfg,
            persistTokens: false
        )
        XCTAssertEqual(store.period, .day)

        let wait = try await store.sendOTP(phone: "+86 138-0013-8017")
        XCTAssertEqual(wait, 45)

        try await store.loginWithOTP(phone: "13800138017", code: "884210")
        XCTAssertEqual(verifiedClient, "tokenmini")
        XCTAssertTrue(store.isJoined)
        XCTAssertEqual(store.profile?.nickname, "林舟")
        XCTAssertEqual(store.profile?.displayId, "ZOPC 017")
        XCTAssertEqual(store.profile?.avatarRef, "sym-pyramid")
        XCTAssertEqual(store.profile?.publicProfile, true)

        try await store.updateNickname("林舟Pro")
        XCTAssertEqual(store.profile?.nickname, "林舟Pro")
        XCTAssertEqual(store.ranking?.entries.first?.name, "林舟Pro")

        try await store.selectBuiltinAvatar("sym-prism")
        XCTAssertEqual(store.profile?.avatarRef, "sym-prism")
        XCTAssertEqual(store.profile?.avatarProfileVersion, "v2")
        XCTAssertEqual(store.ranking?.entries.first?.avatarRef, "sym-prism")

        await store.setPublicProfile(false)
        XCTAssertEqual(store.profile?.publicProfile, false)
        XCTAssertEqual(store.ranking?.entries.first?.isMasked, true)
    }

    func testRankingBackfillCoversCurrentMonthAndCrossMonthWeek() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!

        func shanghaiDate(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 10) -> Date {
            cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
        }

        func makeEvent(date: Date, tokens: Int, costUSD: Double) -> PricedEvent {
            PricedEvent(
                timestamp: date,
                tool: .claude,
                model: "claude-opus-4-6",
                project: "demo",
                session: "s1",
                input: tokens,
                output: 0,
                cacheWrite: 0,
                cacheRead: 0,
                cost: CostBreakdown(input: costUSD, output: 0, cacheWrite: 0, cacheRead: 0),
                cacheSavedUSD: 0
            )
        }

        // Case 1: Mid-month (2026-12-17) should backfill Dec 1–13 as well as current week Dec 14–17,
        // skip zero-usage past days, ignore November, and always include today.
        let eventsMidMonth = [
            makeEvent(date: shanghaiDate(2026, 11, 30, 22), tokens: 999, costUSD: 9.0),
            makeEvent(date: shanghaiDate(2026, 12, 3, 12), tokens: 1000, costUSD: 1.5),
            makeEvent(date: shanghaiDate(2026, 12, 14, 9), tokens: 2000, costUSD: 2.0),
            makeEvent(date: shanghaiDate(2026, 12, 17, 11), tokens: 500, costUSD: 0.5),
        ]
        let midResult = UsageStore.rankingBackfillAggregates(
            events: eventsMidMonth,
            now: shanghaiDate(2026, 12, 17, 11),
            appVersion: "0.18.0"
        )
        XCTAssertEqual(midResult.map(\.localDay), ["2026-12-03", "2026-12-14", "2026-12-17"])
        XCTAssertEqual(midResult.map(\.totalTokens), [1000, 2000, 500])
        XCTAssertEqual(midResult.map(\.estimatedCostMicroUSD), [1_500_000, 2_000_000, 500_000])

        // Case 2: Early month where ISO week starts in previous month (2027-01-01 is Friday; Monday is 2026-12-28).
        let eventsCrossMonth = [
            makeEvent(date: shanghaiDate(2026, 12, 27, 15), tokens: 111, costUSD: 0.1), // Sunday before week start
            makeEvent(date: shanghaiDate(2026, 12, 29, 15), tokens: 3000, costUSD: 3.0), // Tuesday in current week
        ]
        let crossResult = UsageStore.rankingBackfillAggregates(
            events: eventsCrossMonth,
            now: shanghaiDate(2027, 1, 1, 10),
            appVersion: "0.18.0"
        )
        // Includes Dec 29 (in current ISO week) + Jan 1 (today, even with 0 usage)
        XCTAssertEqual(crossResult.map(\.localDay), ["2026-12-29", "2027-01-01"])
        XCTAssertEqual(crossResult.map(\.totalTokens), [3000, 0])
    }

    @MainActor
    func testReconcileOwnEntryOverlaysFreshProfileFields() {
        let staleList = RankingListResponse(
            metric: .tokens,
            period: "day",
            periodStart: "2026-12-18",
            entries: [
                RankingEntry(rank: 1, userId: "u1", name: "Sin在仰泳", displayId: "ZOPC000", isMember: true, isMe: false, value: 900, tokens: 900, costMicroUsd: 100),
                RankingEntry(rank: 2, userId: "u2", name: "走神的机器人", displayId: "ZOPC160", isMember: true, avatarRef: "sym-old", isMasked: false, isMe: true, value: 700, tokens: 700, costMicroUsd: 80),
            ],
            meEntry: RankingEntry(rank: 2, userId: "u2", name: "走神的机器人", displayId: "ZOPC160", isMember: true, avatarRef: "sym-old", isMasked: false, isMe: true, value: 700, tokens: 700, costMicroUsd: 80)
        )
        let freshProfile = RankingProfile(
            id: "u2",
            displayId: "ZOPC160",
            memberCode: "ZOPC160",
            isMember: true,
            nickname: "亨了个特",
            avatarRef: "sym-new",
            avatarUrl: "https://example.com/a.webp",
            avatarProfileVersion: "v2",
            displayMode: "masked",
            publicProfile: false,
            joinedAt: "2026-12-18T00:00:00Z"
        )
        let patched = LeaderboardStore.reconcileOwnEntry(in: staleList, with: freshProfile)
        XCTAssertEqual(patched.entries[0].name, "Sin在仰泳")
        XCTAssertEqual(patched.entries[1].name, "亨了个特")
        XCTAssertEqual(patched.entries[1].avatarRef, "sym-new")
        XCTAssertEqual(patched.entries[1].avatarUrl, "https://example.com/a.webp")
        XCTAssertTrue(patched.entries[1].isMasked)
        XCTAssertEqual(patched.meEntry?.name, "亨了个特")
    }

    @MainActor
    func testRankingIdentitySurvivesRestartAndIsSeparatePerInstallation() throws {
        let first = "test.ranking.\(UUID())", second = "test.ranking.\(UUID())"
        defer {
            UserDefaults.standard.removePersistentDomain(forName: first)
            UserDefaults.standard.removePersistentDomain(forName: second)
        }
        let id = LeaderboardStore.installationID(in: try XCTUnwrap(UserDefaults(suiteName: first)))
        XCTAssertNotNil(UUID(uuidString: id))
        XCTAssertEqual(LeaderboardStore.installationID(in: try XCTUnwrap(UserDefaults(suiteName: first))), id)
        XCTAssertNotEqual(LeaderboardStore.installationID(in: try XCTUnwrap(UserDefaults(suiteName: second))), id)
    }

    func testDailyDigestMatchesWindowsAndDoesNotDependOnOrderingOrCost() throws {
        let now = Date(timeIntervalSince1970: 1_798_164_010)
        func event(_ seconds: Double, _ input: Int, _ output: Int, _ write: Int, _ read: Int, _ cost: Double, tool: ToolKind = .codex) -> PricedEvent {
            PricedEvent(timestamp: Date(timeIntervalSince1970: seconds), tool: tool, model: "hidden",
                        project: "hidden", session: "hidden", input: input, output: output,
                        cacheWrite: write, cacheRead: read, cost: CostBreakdown(input: cost), cacheSavedUSD: 0)
        }
        let first = event(1_798_164_000.001, 120, 40, 10, 30, 1)
        let second = event(1_798_164_001.999, 11, 22, 33, 44, 0)
        let changed = event(1_798_164_000.001, 120, 40, 10, 30, 5)
        let empty = event(1_798_164_002, 0, 0, 0, 0, 0)
        let expected = "e970eefec5ef02ebf4408b823cceba1bd2b8b866e60d6dbd952521edd87c4408"
        var today = UsageStore.rankingDailyAggregate(events: [second, first], now: now, appVersion: "local")
        let backfill = UsageStore.rankingBackfillAggregates(events: [changed, empty, second], now: now, appVersion: "local")
        XCTAssertEqual(today.usageDigest, expected)
        XCTAssertEqual(backfill.last?.usageDigest, expected)
        for other in [event(1_798_164_000.999, 120, 40, 10, 30, 1),
                      event(1_798_164_000.001, 120, 40, 10, 30, 1, tool: .kimi)] {
            let independent = UsageStore.rankingDailyAggregate(events: [other, second], now: now, appVersion: "local")
            XCTAssertNotEqual(independent.usageDigest, today.usageDigest)
        }
        XCTAssertNotEqual(today.uploadFingerprint, backfill.last?.uploadFingerprint)
        let fingerprint = today.uploadFingerprint
        today.sampledAtMs = 100
        XCTAssertEqual(today.uploadFingerprint, fingerprint)
        today.deviceID = UUID().uuidString
        XCTAssertNotEqual(today.uploadFingerprint, fingerprint)
        XCTAssertNotEqual(today.uploadFingerprint, "\(today.totalTokens):\(today.estimatedCostMicroUSD)")
    }

    @MainActor
    func testSyncSkipsZeroBeforeInitialScanCompletes() async throws {
        var uploadedBodies: [[String: Any]] = []
        MockZopcURLProtocol.handler = { req, body in
            let path = req.url?.path ?? ""
            func json(_ obj: Any, status: Int = 200) -> (Int, Data) {
                (status, try! JSONSerialization.data(withJSONObject: obj))
            }
            switch (req.httpMethod ?? "GET", path) {
            case ("POST", "/auth/otp/verify"):
                return json(["ok": true, "token": "acc-guard", "refreshToken": "ref-guard"])
            case ("PUT", "/tokenmini/me/daily-usage"):
                let parsed = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
                uploadedBodies.append(parsed)
                return json(["ok": true])
            case ("GET", "/tokenmini/rankings"):
                return json(["ok": true, "metric": "tokens", "period": "day", "periodStart": "2026-12-21", "entries": []])
            case ("GET", "/tokenmini/rankings/me"):
                return json([
                    "ok": true, "period": "day", "periodStart": "2026-12-21",
                    "profile": ["id": "u-guard", "displayId": "ZOPC000", "isMember": true, "nickname": "Sin", "publicProfile": true, "joinedAt": "2026-12-21T00:00:00Z"],
                    "tokens": ["rank": NSNull(), "value": 0],
                    "cost": ["rank": NSNull(), "value": 0],
                ])
            default:
                return json(["ok": false], status: 404)
            }
        }
        defer { MockZopcURLProtocol.handler = nil }

        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [MockZopcURLProtocol.self]
        let store = LeaderboardStore(baseURL: URL(string: "https://zopc.test")!, sessionConfiguration: cfg, persistTokens: false)
        let eventTime = Date().addingTimeInterval(-1)
        let usage = UsageStore(scanOverride: {
            [UsageEvent(timestamp: eventTime, model: "unknown", inputTokens: 120, outputTokens: 40,
                        cacheCreationTokens: 10, cacheCreation1hTokens: 0, cacheReadTokens: 30, speed: nil,
                        costUSD: nil, sourceApp: "codex", project: "private", sessionID: "private")]
        })
        XCTAssertNil(usage.lastScan)

        store.start(usage: usage)
        try await store.loginWithOTP(phone: "13800138017", code: "123456")
        await store.syncIfNeeded(force: true)

        // Before initial scan completes (`usage.lastScan == nil`), zero-usage payloads MUST NEVER be uploaded.
        XCTAssertTrue(uploadedBodies.isEmpty, "Must not upload 0:0 before initial local scan completes")
        usage.refresh()
        for _ in 0..<200 {
            if store.lastSyncAt != nil && !store.syncing { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        let body = try XCTUnwrap(uploadedBodies.first)
        XCTAssertEqual(Set(body.keys), ["local_day", "total_tokens", "estimated_cost_micro_usd", "pricing_version",
                                        "app_version", "device_id", "sampled_at_ms", "usage_digest"])
        XCTAssertEqual(body["total_tokens"] as? Int, 200)
        XCTAssertEqual((body["usage_digest"] as? String)?.count, 64)
        XCTAssertNotNil(UUID(uuidString: (body["device_id"] as? String) ?? ""))
        XCTAssertEqual(body["sampled_at_ms"] as? Int64, Int64(try XCTUnwrap(usage.lastScan).timeIntervalSince1970 * 1000))
        await store.syncIfNeeded(force: true)
        XCTAssertEqual(uploadedBodies.count, 1)
    }
}
