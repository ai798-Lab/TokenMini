import XCTest
@testable import TokenMini

final class ProductQuotaTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_797_000_000)

    private func connection(_ source: ProductQuotaSource, _ tool: ToolKind,
                            account: String = "fixture", id: String? = nil, plan: ArkQuotaPlan? = nil) -> ProductQuotaConnection {
        .init(id: UUID(), tool: tool, account: account, source: source, accountID: id, arkPlan: plan)
    }

    private func read(_ raw: String, _ source: ProductQuotaSource, _ tool: ToolKind) throws -> ProductQuotaSnapshot {
        try ProductQuotaReceipts.read(Data(raw.utf8), for: connection(source, tool), now: now).snapshot
    }

    func testOpenCodeUsesUsedPercentKeepsMissingWindowUnknownAndExpiresAfterReset() throws {
        let data = #"{"usage":{"rolling":{"status":"ok","percent":31,"resetsAt":"2027-01-01T05:00:00Z"},"weekly":{"status":"rate-limited","percent":100,"resetsAt":"2027-01-04T00:00:00Z"}}}"#
        let snapshot = try read(data, .openCodeGo, .openCodeGo)
        XCTAssertEqual(snapshot.meters.map(\.percentLeft), [69, 0, nil])
        XCTAssertFalse(snapshot.expired(snapshot.meters[0], now: now))
        XCTAssertTrue(snapshot.expired(snapshot.meters[0], now: now.addingTimeInterval(901)))
        let elapsed = ProductQuotaMeter(label: "5h", percentLeft: 69, resetsAt: now)
        XCTAssertTrue(snapshot.expired(elapsed, now: now))
        XCTAssertThrowsError(try read(#"{"usage":{"rolling":{"status":"ok","percent":false,"resetsAt":"2027-01-01T05:00:00Z"}}}"#, .openCodeGo, .openCodeGo))
        XCTAssertThrowsError(try read(data, .openCodeGo, .opencode))
    }

    func testAntigravityPreservesGroupsCountsUnknownAndUnsetReset() throws {
        let data = #"{"status":"SUCCESS","command":{"name":"usage","data":{"groups":[{"name":"Gemini","buckets":[{"window":"weekly","remaining_fraction":0.34,"reset_time":"2027-01-10T09:00:00Z"},{"window":"5h","remaining_fraction":1,"reset_time":"1970-01-01T00:00:00Z"}]},{"name":"Partner","buckets":[{"window":"weekly","remaining_amount":12},{"window":"5h"},{"window":"weekly","disabled":true,"remaining_fraction":1}]}]}}}"#
        let meters = try read(data, .antigravity, .antigravity).meters
        XCTAssertEqual(meters.count, 4)
        XCTAssertEqual(try XCTUnwrap(meters[0].percentLeft), 34, accuracy: 0.001)
        XCTAssertNil(meters[1].resetsAt)
        XCTAssertEqual(meters[2].remaining, 12)
        XCTAssertNil(meters[3].valueText)
        XCTAssertThrowsError(try read(#"{"status":"ERROR","response":"Sign in with a supported account"}"#, .antigravity, .antigravity))
        XCTAssertEqual(try ProductQuotaTransport.cliArguments(connection(.antigravity, .antigravity)), ["usage", "--json"])
        XCTAssertFalse(ProductQuotaTransport.supportsAntigravityUsage(Data("1.5.21".utf8)))
        XCTAssertFalse(ProductQuotaTransport.supportsAntigravityUsage(Data("unknown".utf8)))
        XCTAssertTrue(ProductQuotaTransport.supportsAntigravityUsage(Data("agy v1.5.22".utf8)))
        XCTAssertTrue(ProductQuotaTransport.supportsAntigravityUsage(Data("1.10.0".utf8)))
    }

    func testKimiPrefersNativeCountWhenRatioContradictsSameWindow() throws {
        let data = #"{"usage":{"limit":"100","remaining":"0","resetTime":"2026-12-30T01:09:07Z"},"limits":[{"window":{"duration":300,"timeUnit":"TIME_UNIT_MINUTE"},"detail":{"limit":"30","used":"12","resetTime":"2026-12-24T01:09:07Z"}}],"usages":{"limit_7d":{"used_ratio":0,"reset_time":"2026-12-30T01:09:06Z"},"limit_5h":{"used_ratio":0.4,"reset_time":"2026-12-24T01:09:06Z"},"limit_month_total":{"used_ratio":0.25,"reset_time":"2027-01-01T00:00:00Z"}}}"#
        let meters = try read(data, .kimi, .kimi).meters
        XCTAssertEqual(meters.count, 3)
        XCTAssertEqual(meters[0].remaining, 0)
        XCTAssertEqual(meters[1].remaining, 18)
        XCTAssertEqual(meters[2].percentLeft, 75)
    }

    func testMiniMaxDoesNotInterpretRemainingPercentAsUsedOrZeroTotalAsExhausted() throws {
        let data = #"{"base_resp":{"status_code":0},"model_remains":[{"model_name":"general","current_interval_total_count":0,"current_interval_usage_count":0,"current_interval_remaining_percent":86,"remains_time":10000,"current_weekly_remaining_percent":40,"weekly_remains_time":20000},{"model_name":"legacy","current_interval_total_count":100,"current_interval_usage_count":76},{"model_name":"outside-plan","current_interval_status":3,"current_interval_remaining_percent":0}]}"#
        let meters = try read(data, .miniMaxCN, .minimaxCode).meters
        XCTAssertEqual(meters.map(\.percentLeft), [86, 40, nil])
        XCTAssertEqual(meters[2].remaining, 76)
        XCTAssertEqual(meters[0].resetsAt, now.addingTimeInterval(10))
        XCTAssertEqual(meters[1].resetsAt, now.addingTimeInterval(20))
        XCTAssertThrowsError(try read(#"{"base_resp":{"status_code":1004},"model_remains":[]}"#, .miniMaxGlobal, .minimaxCode))
    }

    @MainActor
    func testMiniMaxModelWindowsAreExactAndTheGeneralMeterIsShared() throws {
        useInterfaceLanguage(.simplifiedChinese)
        let data = Data(#"{"base_resp":{"status_code":0},"model_remains":[{"model_name":"general","current_interval_remaining_percent":80},{"model_name":"MiniMax-M2.7","current_interval_remaining_percent":14,"current_weekly_remaining_percent":63},{"model_name":"MiniMax-M2.7-highspeed","current_interval_remaining_percent":43},{"model_name":"MiniMax-M*","current_interval_remaining_percent":1}]}"#.utf8)
        var item = connection(.miniMaxCN, .minimaxCode)
        item.snapshot = try ProductQuotaReceipts.read(data, for: item, now: now).snapshot
        let suite = "QuotaModel." + UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(try JSONEncoder().encode([item]), forKey: "tokenmini.productQuota.connections.v1")
        let store = QuotaStore(defaults: defaults)
        XCTAssertEqual(store.modelQuotaProducts(tools: []), ["MiniMax-M2.7": [.minimaxCode], "MiniMax-M2.7-highspeed": [.minimaxCode]])
        XCTAssertTrue(store.modelQuotaProducts(tools: [.deepseekAPI]).isEmpty)
        let selected = try XCTUnwrap(store.productQuotaAccounts(tools: [.minimaxCode], models: ["MiniMax-M2.7"]).first?.snapshot)
        XCTAssertEqual(selected.meters.map(\.percentLeft), [80, 14, 63])
        XCTAssertEqual(selected.meters.compactMap(\.modelIDs), [["MiniMax-M2.7"], ["MiniMax-M2.7"]])
        let exact = try XCTUnwrap(store.compactQuotaText(for: .minimaxCode, now: now, models: ["MiniMax-M2.7"]))
        XCTAssertTrue(exact.contains("模型专属"))
        XCTAssertTrue(exact.contains("14%"))
        for spelling in ["minimax-m2.7", "MiniMax-M2", "MiniMax-M2.7-high", "provider/MiniMax-M2.7"] {
            let meters = store.productQuotaAccounts(tools: [.minimaxCode], models: [spelling]).first?.snapshot?.meters
            XCTAssertEqual(meters?.map(\.percentLeft), [80])
            XCTAssertTrue(store.compactQuotaText(for: .minimaxCode, now: now, models: [spelling])?.contains("账户共享") == true)
        }
        XCTAssertEqual(store.productQuotaAccounts(tools: [.minimaxCode]).first?.snapshot?.meters.last?.modelGroup, "MiniMax-M*")
        let both = store.productQuotaAccounts(tools: [.minimaxCode], models: ["MiniMax-M2.7", "MiniMax-M2.7-highspeed"])
        XCTAssertEqual(both.first?.snapshot?.meters.map(\.percentLeft), [80, 14, 63, 43])
    }

    @MainActor
    func testLocalModelIDsValidateAndSupplyProductsIndependentlyOfUsageHistory() throws {
        useInterfaceLanguage(.simplifiedChinese)
        let suite = "QuotaLocalModel." + UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        func file(_ selected: Any?, tool: ToolKind = .workbuddy) throws -> Data {
            var object = try XCTUnwrap(JSONSerialization.jsonObject(with: localJSON(tool, account: "fixture", left: 30, date: now)) as? [String: Any])
            var row: [String: Any] = ["label":"Team pool","unit":"credits","remaining":25,"total":100]
            row["models"] = selected
            object["meters"] = [row]
            return try JSONSerialization.data(withJSONObject: object)
        }
        let connectionA = connection(.file, .workbuddy)
        for invalid: Any in [[], ["  "], [" x"], ["a\nb"], ["*"], ["Model-?"], ["a", 2], "a", NSNull(),
                             Array(repeating: "m", count: 65), [String(repeating: "a", count: 257)]] as [Any] {
            XCTAssertThrowsError(try ProductQuotaReceipts.read(file(invalid), for: connectionA, now: now))
        }
        let legacy = try ProductQuotaReceipts.read(file(nil), for: connectionA, now: now)
        XCTAssertNil(legacy.snapshot.meters[0].modelIDs)
        var first = connectionA
        first.snapshot = try ProductQuotaReceipts.read(file(["provider/A", "provider/a", "provider/A"]), for: first, now: now).snapshot
        XCTAssertEqual(first.snapshot?.meters.first?.modelIDs, ["provider/A", "provider/a"])
        var second = connection(.file, .kimi)
        second.snapshot = try ProductQuotaReceipts.read(file(["provider/A"], tool: .kimi), for: second, now: now).snapshot
        var unrelated = connection(.file, .traeWork)
        unrelated.snapshot = try ProductQuotaReceipts.read(file(nil, tool: .traeWork), for: unrelated, now: now).snapshot
        defaults.set(try JSONEncoder().encode([first, second, unrelated]), forKey: "tokenmini.productQuota.connections.v1")
        let store = QuotaStore(defaults: defaults)
        XCTAssertEqual(store.modelQuotaProducts(tools: []), ["provider/A": [.workbuddy, .kimi], "provider/a": [.workbuddy]])
        XCTAssertEqual(store.modelQuotaProducts(tools: [.kimi]), ["provider/A": [.kimi]])
        XCTAssertNil(store.compactQuotaText(for: .kimi, now: now, models: ["provider/a"]))
        XCTAssertTrue(store.compactQuotaText(for: .workbuddy, now: now, models: ["provider/A"])?.contains("指定模型共享") == true)
        XCTAssertEqual(Set(store.productQuotaAccounts(tools: [], models: ["provider/A"]).map(\.tool)), [.kimi, .workbuddy])
        XCTAssertTrue(store.productQuotaAccounts(tools: [], models: ["unknown-model"]).isEmpty)
    }

    @MainActor
    func testGroupNameAndOldDisplayLabelsNeverBecomeModelIdentifiers() throws {
        let agy = #"{"status":"SUCCESS","command":{"name":"usage","data":{"groups":[{"name":"Claude and GPT models","buckets":[{"window":"weekly","remaining_fraction":0.4}]}]}}}"#
        let group = try XCTUnwrap(read(agy, .antigravity, .antigravity).meters.first)
        XCTAssertEqual(group.modelGroup, "Claude and GPT models")
        XCTAssertNil(group.modelIDs)
        XCTAssertFalse(group.matches(models: ["Claude and GPT models"]))
        XCTAssertTrue(group.matches(models: []))
        let suite = "QuotaLegacyModel." + UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var old = connection(.miniMaxCN, .minimaxCode)
        old.snapshot = .init(asOf: now, validUntil: now.addingTimeInterval(900), meters: [
            .init(label: "套餐共享 · 5 小时额度", percentLeft: 50),
            .init(label: "MiniMax-M2 · 5 小时额度", percentLeft: 20)])
        let oldData = try JSONEncoder().encode([old])
        XCTAssertFalse(String(decoding: oldData, as: UTF8.self).contains("modelIDs"))
        defaults.set(oldData, forKey: "tokenmini.productQuota.connections.v1")
        let restored = QuotaStore(defaults: defaults)
        XCTAssertEqual(restored.productQuotaAccounts(tools: []).first?.snapshot?.meters.count, 2)
        XCTAssertTrue(restored.modelQuotaProducts(tools: []).isEmpty)
        XCTAssertEqual(restored.productQuotaAccounts(tools: [.minimaxCode], models: ["MiniMax-M2"]).first?.snapshot?.meters.map(\.percentLeft), [50])
    }

    func testMiMoReturnsCreditsAndBillingPeriodWithoutPromisingRenewal() throws {
        let data = #"{"object":"token_plan","plan_code":"pro","period":{"start_at":"2026-09-21 23:59:59","end_at":"2027-09-21 23:59:59"},"quota":{"total_credits":10000000,"used_credits":1500000,"remaining_credits":8500000},"auto_renew":false}"#
        let snapshot = try read(data, .mimo, .mimo)
        let meter = try XCTUnwrap(snapshot.meters.first)
        XCTAssertEqual(meter.remaining, 8_500_000)
        XCTAssertEqual(meter.unit, "Credits")
        XCTAssertEqual(meter.periodEnd, ProductQuotaReceipts.date("2027-09-21T23:59:59Z"))
        XCTAssertNil(meter.resetsAt)
        XCTAssertThrowsError(try read(data, .mimo, .mimoCode))
    }

    func testTencentUsesOnlyReadOnlyActionAndNeverTurnsCycleAllocationIntoAvailableCredits() throws {
        let credentials = TencentProductQuota.Credentials(secretID: "AKID-test-fixture", secretKey: "synthetic-test-secret", temporaryToken: "session-fixture")
        let request = try TencentProductQuota.request(key: credentials.packed(), region: .singapore, plan: .personal,
                                                     now: Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(request.url?.host, "tokenhub.tencentcloudapi.com")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-TC-Action"), "DescribeTokenPlanPersonalPackage")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-TC-Region"), "ap-singapore")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-TC-Token"), "session-fixture")
        XCTAssertTrue(try XCTUnwrap(request.value(forHTTPHeaderField: "Authorization")).hasSuffix("b03fa01e3f5bfbd41dc19f766e73074bdd6a7f7b9d61f9d28c3f3a4e1a02a94e"))
        XCTAssertFalse(String(describing: request.allHTTPHeaderFields).contains("synthetic-test-secret"))
        let data = Data(#"{"Response":{"ProductType":"personal","PackageStatus":"active","TotalCredits":"50000000","TotalUsed":"8362150","CycleCredits":"5000000","PeriodEndDate":"2027-01-01T00:00:00Z"}}"#.utf8)
        var connection = connection(.tencent, .tencentTokenHub)
        connection.tencentPlan = .personal
        let result = try ProductQuotaReceipts.read(data, for: connection, now: now)
        XCTAssertEqual(result.snapshot.meters[0].remaining, 41_637_850)
        XCTAssertEqual(result.snapshot.meters[1].total, 5_000_000)
        XCTAssertNil(result.snapshot.meters[1].remaining)
        connection.tencentPlan = .hunyuan
        XCTAssertThrowsError(try ProductQuotaReceipts.read(data, for: connection, now: now))
    }

    func testZAIIdentifiesRealWindowsAndLeavesUnrecognizedUnitsOut() throws {
        let data = #"{"success":true,"data":{"limits":[{"type":"TOKENS_LIMIT","unit":3,"number":5,"percentage":24,"nextResetTime":1800000000000},{"type":"TOKENS_LIMIT","unit":6,"number":1,"percentage":52},{"type":"TIME_LIMIT","unit":5,"number":1,"usage":120,"currentValue":29,"percentage":24},{"type":"UNDEFINED","percentage":0}]}}"#
        let meters = try read(data, .zaiCN, .zai).meters
        XCTAssertEqual(meters.map(\.percentLeft), [76, 48, 76])
        XCTAssertEqual(meters[2].remaining, 91)
        XCTAssertEqual(meters[0].resetsAt, Date(timeIntervalSince1970: 1_800_000_000))
        let request = try ProductQuotaTransport.urlRequest(source: .zaiGlobal, key: "fixture-key")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "fixture-key")
        XCTAssertEqual(request.url?.host, "api.z.ai")
        XCTAssertFalse(request.httpShouldHandleCookies)
    }

    func testArkUsesChosenPlanNativeUnitsAndPinnedViewer() throws {
        let data = Data(#"{"viewer":{"profile":"work","account_id":"synthetic-account","user_id":"synthetic-user"},"items":[{"product":"agent-plan","subscribed":true,"periods":[{"label":"5h","used":140,"total":200,"percent":70,"reset_at":"2027-01-01T05:00:00Z"}]},{"product":"coding-plan","subscribed":true,"periods":[{"label":"weekly","percent":19}]}]}"#.utf8)
        let agent = connection(.ark, .volcengine, account: "work", plan: .agent)
        let reading = try ProductQuotaReceipts.read(data, for: agent, now: now)
        XCTAssertEqual(reading.snapshot.meters.first?.remaining, 60)
        XCTAssertEqual(reading.snapshot.meters.first?.unit, "AFP")
        XCTAssertEqual(reading.identity?.count, 64)
        var coding = connection(.ark, .volcengine, account: "work", plan: .coding)
        let codingRow = try XCTUnwrap(ProductQuotaReceipts.read(data, for: coding, now: now).snapshot.meters.first)
        XCTAssertNil(codingRow.remaining)
        XCTAssertEqual(codingRow.percentLeft, 81)
        coding.accountID = "former-account"
        XCTAssertThrowsError(try ProductQuotaReceipts.read(data, for: coding, now: now))
        XCTAssertThrowsError(try ProductQuotaReceipts.read(data, for: connection(.ark, .volcengine, account: "wrong", plan: .agent), now: now))
        XCTAssertEqual(try ProductQuotaTransport.cliArguments(agent), ["usage", "plan", "--product", "agent-plan", "--profile", "work", "--format", "json"])
        XCTAssertThrowsError(try ProductQuotaTransport.cliArguments(connection(.ark, .volcengine, account: "--all", plan: .agent)))
    }

    func testFailedHTTPResponseNeverBecomesAnEmptyBalance() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FakeQuotaProtocol.self]
        for (code, failure) in [(302, ProductQuotaFailure.connection), (401, .denied), (403, .denied), (429, .rateLimit), (503, .connection)] {
            do {
                _ = try await ProductQuotaTransport.request(source: .openCodeGo, key: String(code), configuration: config)
                XCTFail("Expected failure")
            } catch { XCTAssertEqual(error as? ProductQuotaFailure, failure) }
        }
        let data = try await ProductQuotaTransport.request(source: .openCodeGo, key: "200", configuration: config)
        XCTAssertThrowsError(try ProductQuotaReceipts.read(data, for: connection(.openCodeGo, .openCodeGo), now: now))
    }

    func testCredentialsStayBoundToExplicitAccountProductEndpointRegionAndPlan() throws {
        let id = UUID()
        func item(_ tool: ToolKind = .minimaxCode, _ source: ProductQuotaSource = .miniMaxCN,
                  _ account: String = "Sample account", id connectionID: UUID? = nil) -> ProductQuotaConnection {
            .init(id: connectionID ?? id, tool: tool, account: account, source: source)
        }
        let key = "fixture-key-for-scope"
        let storage = try ProductQuotaKeychain.dataForStorage(key, connection: item())
        XCTAssertEqual(try ProductQuotaKeychain.validatedKey(in: storage, connection: item()), key)
        for wrong in [item(.minimaxCode, .miniMaxGlobal), item(.kimi, .kimi), item(.minimaxCode, .miniMaxCN, "Other"), item(id: UUID())] {
            XCTAssertThrowsError(try ProductQuotaKeychain.validatedKey(in: storage, connection: wrong)) {
                XCTAssertEqual($0 as? ProductQuotaFailure, .identity)
            }
        }
        XCTAssertThrowsError(try ProductQuotaKeychain.validatedKey(in: Data(key.utf8), connection: item())) {
            XCTAssertEqual($0 as? ProductQuotaFailure, .credential)
        }
        XCTAssertThrowsError(try ProductQuotaKeychain.dataForStorage(key, connection: item(.minimaxCode, .miniMaxCN, "Account " + key))) {
            XCTAssertEqual($0 as? ProductQuotaFailure, .account)
        }
        let credentials = TencentProductQuota.Credentials(secretID: "AKID-test-fixture", secretKey: "sample-tencent-secret", temporaryToken: "sample-session-token")
        let packed = try credentials.packed()
        var original = item(.tencentTokenHub, .tencent)
        original.tencentRegion = .guangzhou
        original.tencentPlan = .personal
        let tencent = try ProductQuotaKeychain.dataForStorage(packed, connection: original)
        var otherRegion = original, otherPlan = original
        otherRegion.tencentRegion = .singapore
        otherPlan.tencentPlan = .hunyuan
        for wrong in [otherRegion, otherPlan] {
            XCTAssertThrowsError(try ProductQuotaKeychain.validatedKey(in: tencent, connection: wrong)) {
                XCTAssertEqual($0 as? ProductQuotaFailure, .identity)
            }
        }
        for secret in [credentials.secretID, credentials.secretKey, credentials.temporaryToken] {
            XCTAssertThrowsError(try ProductQuotaKeychain.dataForStorage(packed, connection: item(.tencentTokenHub, .tencent, "Alias " + secret))) {
                XCTAssertEqual($0 as? ProductQuotaFailure, .account)
            }
        }
        XCTAssertThrowsError(try ProductQuotaKeychain.dataForStorage("broken", connection: original)) {
            XCTAssertEqual($0 as? ProductQuotaFailure, .credential)
        }
    }

    func testUnknownDestinationAndIncompatibleProductAreRejectedBeforeCredentialRead() async {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FakeQuotaProtocol.self]
        do {
            _ = try await ProductQuotaTransport.readAccountRequest(URLRequest(url: URL(string: "https://example.invalid/usage")!), configuration: config)
            XCTFail("Expected an unapproved destination to fail")
        } catch { XCTAssertEqual(error as? ProductQuotaFailure, .identity) }
        do {
            _ = try await ProductQuotaTransport.fetch(connection(.openCodeGo, .kimi))
            XCTFail("Expected inconsistent product and source to fail")
        } catch { XCTAssertEqual(error as? ProductQuotaFailure, .identity) }
    }

    func testInvalidAndFutureReadingsStayUnknown() throws {
        let snapshot = try read(#"{"usage":{"rolling":{"status":"rate-limited","percent":30,"resetsAt":"2027-01-01T00:00:00Z"},"weekly":{"status":"ok","percent":31,"resetsAt":"2027-01-02T00:00:00Z"}}}"#, .openCodeGo, .openCodeGo)
        XCTAssertNil(snapshot.meters[0].valueText)
        XCTAssertTrue(snapshot.expired(snapshot.meters[1], now: now.addingTimeInterval(-120)))
        XCTAssertThrowsError(try read(#"{"is_available":true,"balance_infos":[]}"#, .deepSeek, .deepseekAPI)) {
            XCTAssertEqual($0 as? ProductQuotaFailure, .malformed)
        }
    }

    func testLocalSnapshotMaintainsOwnershipUnitsAndExpiry() throws {
        let source = connection(.file, .mimo, id: "local")
        let data = try localJSON(.mimo, account: "local", left: 5, date: now)
        let result = try ProductQuotaReceipts.read(data, for: source, now: now)
        XCTAssertEqual(result.snapshot.meters.map(\.unit), ["%", "CNY", "credits"])
        XCTAssertEqual(result.snapshot.meters[1].remaining, 19.5)
        XCTAssertTrue(result.snapshot.expired(result.snapshot.meters[0], now: now.addingTimeInterval(61)))
        XCTAssertThrowsError(try ProductQuotaReceipts.read(data, for: connection(.file, .antigravity), now: now))
        XCTAssertThrowsError(try ProductQuotaReceipts.read(data, for: connection(.file, .mimo, id: "other"), now: now))
        XCTAssertThrowsError(try ProductQuotaReceipts.read(try localJSON(.mimo, account: "local", left: false, date: now), for: source, now: now))
    }

    @MainActor
    func testIdenticalDeepSeekKeySharesOneWalletAcrossExplicitProductsWithoutSummingOtherKeys() {
        let key = ProductQuotaAccount.deepSeekWalletID("fixture-key-one")
        XCTAssertNotEqual(key, "fixture-key-one")
        let other = ProductQuotaAccount.deepSeekWalletID("fixture-key-two")
        let meter = ProductQuotaMeter(label: "Wallet", unit: "CNY", remaining: 14.6)
        let snapshot = ProductQuotaSnapshot(asOf: now, validUntil: now.addingTimeInterval(900), meters: [meter])
        let accounts = [
            ProductQuotaAccount(id: "builtin", tool: .deepseekAPI, name: "Local", source: "api.deepseek.com", snapshot: snapshot, lastSuccess: now, error: nil, walletKeyID: key),
            ProductQuotaAccount(id: "explicit", tool: .deepseekAPI, name: "A", source: "api.deepseek.com", snapshot: snapshot, lastSuccess: now, error: nil, walletKeyID: key),
            ProductQuotaAccount(id: "harness", tool: .deepseekHarness, name: "A-Harness", source: "api.deepseek.com", snapshot: snapshot, lastSuccess: now, error: nil, walletKeyID: key),
            ProductQuotaAccount(id: "other", tool: .deepseekAPI, name: "B", source: "api.deepseek.com", snapshot: snapshot, lastSuccess: now, error: nil, walletKeyID: other),
            ProductQuotaAccount(id: "unidentified", tool: .deepseekAPI, name: "Manual", source: "file", snapshot: snapshot, lastSuccess: now, error: nil)
        ]
        let unique = QuotaStore.uniqueQuotaAccounts(accounts)
        XCTAssertEqual(unique.count, 3)
        XCTAssertEqual(unique.filter { $0.products.contains(.deepseekHarness) }.count, 1)
        XCTAssertEqual(unique.filter { $0.products.contains(.deepseekAPI) }.count, 3)
        XCTAssertEqual(unique[0].products, [.deepseekHarness, .deepseekAPI])
        XCTAssertEqual(unique[0].snapshot?.meters.first?.remaining, 14.6)
    }

    @MainActor
    func testMergedWalletReportsLatestFailureAlongsideMostRecentSuccess() throws {
        let key = ProductQuotaAccount.deepSeekWalletID("fixture-wallet-A")
        let snapshot = ProductQuotaSnapshot(asOf: now, validUntil: now.addingTimeInterval(900), meters: [.init(label: "Cash", unit: "CNY", remaining: 22)])
        var success = ProductQuotaAccount(id: "A", tool: .deepseekAPI, name: "API", source: "api.deepseek.com", snapshot: snapshot, lastSuccess: now, error: nil, walletKeyID: key, lastResultAt: now)
        let failed = ProductQuotaAccount(id: "B", tool: .deepseekHarness, name: "Harness", source: "api.deepseek.com", snapshot: nil, lastSuccess: nil, error: "fixture-denied", walletKeyID: key, lastResultAt: now.addingTimeInterval(15))
        let result = try XCTUnwrap(QuotaStore.uniqueQuotaAccounts([success, failed]).first)
        XCTAssertEqual(result.lastSuccess, now)
        XCTAssertEqual(result.error, "fixture-denied")
        XCTAssertEqual(result.snapshot?.meters.first?.remaining, 22)
        XCTAssertEqual(result.products, [.deepseekAPI, .deepseekHarness])
        success.lastResultAt = now.addingTimeInterval(30)
        XCTAssertNil(QuotaStore.uniqueQuotaAccounts([failed, success]).first?.error)
    }

    @MainActor
    func testDeepSeekWalletChangeClearsOldBalanceAndModelsEvenWhenNextReadIsDenied() async throws {
        let suite = "ProductQuotaWallet." + UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var key: String? = "fixture-wallet-A", reject = false
        let store = QuotaStore(defaults: defaults, readDeepSeekKey: {
            guard let key else { throw DeepSeekAccountReader.Failure.missingCredential }
            return key
        }, fetchDeepSeekBalance: { _ in
            if reject { throw DeepSeekAccountReader.Failure.unauthorized }
            return .init(available: true, amounts: [.init(currency: "CNY", total: "15.00")], asOf: Date())
        }, fetchDeepSeekModels: { _ in ["fixture-model"] })
        func awaitRefresh() async throws {
            for _ in 0..<100 where store.deepSeekRefreshing { try await Task.sleep(nanoseconds: 5_000_000) }
            XCTAssertFalse(store.deepSeekRefreshing)
        }
        store.setDeepSeekAccessEnabled(true)
        try await awaitRefresh()
        XCTAssertEqual(store.deepSeekBalance?.amounts.first?.total, "15.00")
        XCTAssertEqual(store.deepSeekModels, ["fixture-model"])
        reject = true
        store.refreshDeepSeek()
        try await awaitRefresh()
        XCTAssertEqual(store.deepSeekBalance?.amounts.first?.total, "15.00")
        XCTAssertNotNil(store.productQuotaAccounts(tools: [.deepseekAPI]).first?.error)
        key = "fixture-wallet-B"
        store.refreshDeepSeek()
        try await awaitRefresh()
        let second = try XCTUnwrap(store.productQuotaAccounts(tools: [.deepseekAPI]).first)
        XCTAssertEqual(second.walletKeyID, ProductQuotaAccount.deepSeekWalletID("fixture-wallet-B"))
        XCTAssertNotNil(second.error)
        XCTAssertNil(second.snapshot)
        XCTAssertNil(second.lastSuccess)
        XCTAssertTrue(store.deepSeekModels.isEmpty)
        key = nil
        store.refreshDeepSeek()
        try await awaitRefresh()
        XCTAssertNil(store.productQuotaAccounts(tools: [.deepseekAPI]).first?.walletKeyID)
    }

    @MainActor
    func testRemovingConnectionBeforeTaskStartsPerformsNoRead() async throws {
        let suite = "ProductQuotaCancel." + UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ProductQuotaConnectionStore(defaults: defaults, read: { _ in
            XCTFail("Removed connection should never start a reader")
            throw ProductQuotaFailure.cli
        })
        try store.add(tool: .antigravity, source: .antigravity, account: "")
        let id = try XCTUnwrap(store.accounts.first?.id)
        try store.remove(id)
        try await Task.sleep(nanoseconds: 20_000_000)
        XCTAssertTrue(store.accounts.isEmpty)
        XCTAssertTrue(store.refreshing.isEmpty)
    }

    @MainActor
    func testTwoAccountsRefreshFileAndKeepLastSuccessOnMismatchWithoutAttributingOtherProducts() async throws {
        let suite = "ProductQuotaTests." + UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("a.json"), file2 = folder.appendingPathComponent("b.json")
        let date = Date().addingTimeInterval(-10)
        try localJSON(.deepseekAPI, account: "a", left: 87, date: date).write(to: file)
        try localJSON(.deepseekAPI, account: "b", left: 7, date: date).write(to: file2)
        let store = QuotaStore(defaults: defaults)
        try store.productConnections.add(tool: .deepseekAPI, source: .file, account: "", file: file)
        try store.productConnections.add(tool: .deepseekAPI, source: .file, account: "", file: file2)
        XCTAssertEqual(store.connectedProductTools, [.deepseekAPI])
        XCTAssertEqual(store.productQuotaAccounts(tools: []).count, 2)
        XCTAssertTrue(store.productQuotaAccounts(tools: [.deepseekHarness, .workbuddy]).isEmpty)
        XCTAssertThrowsError(try store.productConnections.add(tool: .deepseekAPI, source: .file, account: "", file: file))
        let id = try XCTUnwrap(store.productConnections.accounts.first?.id)
        try localJSON(.deepseekAPI, account: "a", left: 61, date: Date()).write(to: file, options: .atomic)
        store.productConnections.start()
        await waitUntilIdle(store.productConnections)
        store.productConnections.stop()
        XCTAssertEqual(store.productConnections.accounts.first?.snapshot?.meters[0].percentLeft, 61)
        let saved = store.productConnections.accounts.first?.lastSuccess
        try localJSON(.deepseekAPI, account: "b", left: 100, date: Date()).write(to: file, options: .atomic)
        store.productConnections.refresh(id)
        await waitUntilIdle(store.productConnections)
        XCTAssertEqual(store.productConnections.accounts.first?.failure, .identity)
        XCTAssertEqual(store.productConnections.accounts.first?.lastSuccess, saved)
        XCTAssertEqual(store.productConnections.accounts.first?.snapshot?.meters[0].percentLeft, 61)
        let restarted = QuotaStore(defaults: defaults)
        XCTAssertEqual(restarted.productConnections.accounts.count, 2)
        try restarted.productConnections.remove(id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        XCTAssertEqual(restarted.productQuotaAccounts(tools: [.deepseekAPI]).map(\.name), ["b"])
    }

    @MainActor private func waitUntilIdle(_ store: ProductQuotaConnectionStore) async {
        for _ in 0..<100 where !store.refreshing.isEmpty { try? await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertTrue(store.refreshing.isEmpty)
    }

    @MainActor
    func testRecurringTimerReadsReplacementWithoutCallingRefresh() async throws {
        let suite = "QuotaTimer." + UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        let store = ProductQuotaConnectionStore(defaults: defaults, pollInterval: 0.04)
        defer { store.stop(); defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: file) }
        try localJSON(.workbuddy, account: "timer", left: 63, date: Date().addingTimeInterval(-4)).write(to: file)
        try store.add(tool: .workbuddy, source: .file, account: "", file: file)
        store.start()
        await waitUntilIdle(store)
        try localJSON(.workbuddy, account: "timer", left: 12, date: Date()).write(to: file, options: .atomic)
        for _ in 0..<150 where store.accounts.first?.snapshot?.meters.first?.percentLeft != 12 {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(store.accounts.first?.snapshot?.meters.first?.percentLeft, 12)
    }

    @MainActor
    func testCodexWeeklyQuotaRemainsValidUntilResetAndStaleCopyAvoidsExpiredAlarm() throws {
        useInterfaceLanguage(.simplifiedChinese)
        let suite = "QuotaCodexValidUntil." + UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = QuotaStore(defaults: defaults)
        let sessionAt = now
        let fiveHourReset = sessionAt.addingTimeInterval(5 * 3600)
        let weeklyReset = sessionAt.addingTimeInterval(6 * 86400)
        let codex = ToolQuota(
            tool: .codex,
            plan: "pro",
            windows: [
                QuotaWindow(tool: .codex, kind: .fiveHour, usedPercent: 40, resetsAt: fiveHourReset, asOf: sessionAt),
                QuotaWindow(tool: .codex, kind: .weekly, usedPercent: 100, resetsAt: weeklyReset, asOf: sessionAt),
            ],
            authoritative: false,
            asOf: sessionAt
        )
        store.injectForPreview([codex])

        // 25 hours later (past 24h, past 5h reset, still 5 days before weekly reset):
        // weekly meter remains valid; 5h meter expires cleanly at its reset.
        let later = sessionAt.addingTimeInterval(25 * 3600)
        let account = try XCTUnwrap(store.productQuotaAccounts(tools: [.codex]).first)
        let snapshot = try XCTUnwrap(account.snapshot)
        XCTAssertTrue(snapshot.expired(snapshot.meters[0], now: later))
        XCTAssertFalse(snapshot.expired(snapshot.meters[1], now: later))
        let compact = try XCTUnwrap(store.compactQuotaText(for: .codex, now: later))
        XCTAssertTrue(compact.contains("0%"))
        XCTAssertFalse(compact.contains("额度已过期"))

        // After the weekly reset passes with no new Codex turn, copy says cycle reset pending sync.
        let afterReset = weeklyReset.addingTimeInterval(60)
        let postResetCompact = try XCTUnwrap(store.compactQuotaText(for: .codex, now: afterReset))
        XCTAssertEqual(postResetCompact, "周期已重置 · 待同步")
    }

    private func localJSON(_ product: ToolKind, account: String, left: Any, date: Date) throws -> Data {
        let iso = ISO8601DateFormatter()
        let rows: [[String: Any]] = [["label":"Window","unit":"%","remaining":left],
                                     ["label":"Wallet","unit":"CNY","remaining":19.5],
                                     ["label":"Bonus","unit":"credits","remaining":20,"total":100]]
        return try JSONSerialization.data(withJSONObject: ["version":1,"product":product.rawValue,"account":account,
                    "asOf":iso.string(from:date),"validUntil":iso.string(from:date.addingTimeInterval(60)),"meters":rows])
    }
}

private final class FakeQuotaProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let status = Int(request.value(forHTTPHeaderField: "Authorization")?.split(separator: " ").last ?? "") ?? 500
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("{}".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
