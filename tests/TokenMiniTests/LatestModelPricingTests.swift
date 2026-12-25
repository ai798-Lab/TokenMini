import XCTest
@testable import TokenMini

final class LatestModelPricingTests: XCTestCase {
    func testKimiFlashAndTencentRates() throws {
        let snapshot = PricingSnapshot(catalog: nil, overrides: [:])
        for id in ["kimi-k3.2-flash", "Kimi K3.2 Flash", "kimi-code/k3.2-flash", "Kimi-K3.2", "k3.2"] {
            let p = try XCTUnwrap(snapshot.pricing(for: id, at: Date()), id)
            XCTAssertEqual(p.inputPerMTok, 0.30)
            XCTAssertEqual(p.outputPerMTok, 1.20)
            XCTAssertEqual(p.cacheReadPerMTok, 0.006)
            XCTAssertEqual(p.cacheWritePerMTok, 0.30)
            XCTAssertEqual(p.cacheWrite1hPerMTok, 0.60)
            XCTAssertEqual(p.cost(input: 100_000, output: 10_000, cacheWrite: 60_000,
                                  cacheWrite1h: 20_000, cacheRead: 500_000), 0.069, accuracy: 1e-9)
        }
        for (id, input, output, read) in [
            ("tencent/HY3", 0.132, 0.528, 0.033), ("hy3-202608", 0.132, 0.528, 0.033),
            ("Hy4", 0.834, 2.501, 0.042), ("hy4-preview", 0.834, 2.501, 0.042),
            ("hy4-flash", 0.07, 0.281, 0.003), ("Hy4.1 Flash", 0.07, 0.281, 0.003),
            ("hunyuan-t1-latest", 1 / 7.2, 4 / 7.2, 1 / 7.2),
            ("tencent/hunyuan-turbos-latest", 0.8 / 7.2, 2 / 7.2, 0.8 / 7.2),
            ("hunyuan-role-latest", 2.4 / 7.2, 9.6 / 7.2, 2.4 / 7.2),
            ("hy-mt2-lite", 0.3 / 7.2, 1.2 / 7.2, 0.3 / 7.2)
        ] {
            let p = try XCTUnwrap(PricingTable.pricing(for: id), id)
            XCTAssertEqual(p.inputPerMTok, input, accuracy: 1e-9, id)
            XCTAssertEqual(p.outputPerMTok, output, accuracy: 1e-9, id)
            XCTAssertEqual(p.cacheReadPerMTok, read, accuracy: 1e-9, id)
        }
        for id in ["kimi-k3.2-pro", "kimi-k3.2-flash-highspeed", "hy4.1", "hy4-turbo", "hunyuan",
                   "hy", "Seed-2.2-Pro", "doubao-seed-2-2-turbo-279999", "seedance-2.1-turbo"] {
            XCTAssertNil(PricingTable.pricing(for: id), id)
        }
    }

    func testSeedOfficialIdsAndTraeInputAccounting() throws {
        for (id, input, output, read) in [
            ("doubao-seed-2-2-turbo-261215", 3.0, 15.0, 0.15), ("Seed-2.2-Turbo", 3, 15, 0.15),
            ("doubao-seed-evolving", 3, 15, 0.15), ("Seed-2.1-Turbo", 3, 15, 0.60),
            ("volcengine/doubao-seed-2-1-pro-260915", 6, 30, 1.20),
            ("doubao-seed-2-1-lite-260915", 0.8, 2.7, 0.16), ("bytedance/seed-2-1-turbo", 3, 15, 0.60)
        ] {
            let p = try XCTUnwrap(PricingTable.pricing(for: id), id)
            XCTAssertEqual(p.inputPerMTok * 7.2, input, accuracy: 1e-9, id)
            XCTAssertEqual(p.outputPerMTok * 7.2, output, accuracy: 1e-9, id)
            XCTAssertEqual(p.cacheReadPerMTok * 7.2, read, accuracy: 1e-9, id)
        }
        let data = #"{"data":{"user_usage_group_by_sessions":[{"session_id":"s","model_name":"Seed-2.1-Turbo","usage_time":1798128000,"input_token":100000,"cache_read_token":30000,"cache_write_token":40000,"output_token":10000}]}}"#
        let event = try XCTUnwrap(TraeUsageClient.parsePage(Data(data.utf8)).rows.first?.event)
        let price = PricedEvent.from(event, snapshot: PricingSnapshot(catalog: nil, overrides: [:]))
        XCTAssertEqual(price.totalTokens, 110_000)
        XCTAssertEqual(price.cost.total * 7.2, 0.378, accuracy: 1e-9)
        XCTAssertTrue(price.isPriced)

        let grouped = data.replacingOccurrences(of: "Seed-2.1-Turbo", with: "Seed-2.0-Pro")
        let session = try XCTUnwrap(TraeUsageClient.parsePage(Data(grouped.utf8)).rows.first?.event)
        XCTAssertFalse(PricedEvent.from(session).isPriced)
        XCTAssertEqual(PricedEvent.from(session).totalTokens, 110_000)
        let custom = ModelPricing(inputPerMTok: 1, outputPerMTok: 1, cacheWritePerMTok: 1, cacheReadPerMTok: 1)
        let overridden = PricingSnapshot(catalog: nil, overrides: ["seed-2.0-pro": custom])
        XCTAssertEqual(PricedEvent.from(session, snapshot: overridden).cost.total, 0.11, accuracy: 1e-9)
    }

    func testSeedFullRequestTiersIncludeCache() throws {
        for (id, prompt, input, output, read) in [
            ("Seed-2.0-Pro", 32_768, 3.2, 16.0, 0.64),
            ("doubao-seed-2-0-pro-260215", 32_769, 4.8, 24, 0.96),
            ("doubao-seed-2-0-lite-260428", 131_072, 0.9, 5.4, 0.18),
            ("Seed-2.0-Lite", 131_073, 1.8, 10.8, 0.36),
            ("doubao-seed-2-0-mini-260215", 32_769, 0.4, 4, 0.08),
            ("Seed-2.0-Mini", 131_073, 0.8, 8, 0.16),
            ("doubao-seed-character-260628", 32_769, 1.2, 6, 0.16)
        ] {
            let p = try XCTUnwrap(PricingTable.pricing(for: id), id)
            let b = p.breakdown(input: 1000, output: 2000, cacheWrite: 1000,
                                cacheWrite1h: 0, cacheRead: prompt - 2000)
            XCTAssertEqual(b.input * 7.2, input * 0.001, accuracy: 1e-9, id)
            XCTAssertEqual(b.cacheWrite, b.input, accuracy: 1e-9, id)
            XCTAssertEqual(b.output * 7.2, output * 0.002, accuracy: 1e-9, id)
            XCTAssertEqual(b.cacheRead * 7.2, read * Double(prompt - 2000) / 1e6, accuracy: 1e-9, id)
            XCTAssertEqual(p.cacheSaved(cacheRead: prompt - 2000, input: 1000, cacheWrite: 1000) * 7.2,
                           (input - read) * Double(prompt - 2000) / 1e6, accuracy: 1e-9, id)
        }
    }

    func testProviderPricingAndLeaderboardTotalsAreIndependent() throws {
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-25T02:00:00Z"))
        let snapshot = PricingSnapshot(catalog: nil, overrides: [:])
        for id in ["deepinfra/hy3", "novita/hy3", "deepinfra/ByteDance/Seed-2.0-mini",
                   "bytedance-seed/seed-2-1-turbo", "bytedance/seed-2.1-turbo", "bytedance/doubao-seed-2.1-turbo",
                   "bytedance/doubao-seed-2.1-pro", "bytedance/doubao-seed-character"] {
            let original = try XCTUnwrap(PricingTable.communityPrices[id])
            XCTAssertEqual(snapshot.pricing(for: id, at: now)?.inputPerMTok, original.inputPerMTok)
            XCTAssertEqual(snapshot.pricing(for: id, at: now)?.outputPerMTok, original.outputPerMTok)
            XCTAssertEqual(snapshot.pricing(for: id, at: now)?.cacheReadPerMTok, original.cacheReadPerMTok)
        }
        XCTAssertEqual(snapshot.pricing(for: "openrouter/bytedance-seed/seed-2-1-turbo", at: now)?.outputPerMTok, 2.5)
        func event(_ model: String, _ billed: Double? = nil) -> PricedEvent {
            PricedEvent.from(UsageEvent(timestamp: now.addingTimeInterval(-60), model: model, inputTokens: 10_000,
                outputTokens: 1000, cacheCreationTokens: 0, cacheCreation1hTokens: 0, cacheReadTokens: 200_000,
                speed: nil, costUSD: billed, sourceApp: "opencode", project: "demo", sessionID: "test"), snapshot: snapshot)
        }
        let events = [event("claude-opus-5-6"), event("claude-sonnet-5-6"), event("kimi-code/k3.2-flash"),
                      event("hy4", 0.35), event("Seed-2.1-Turbo"), event("unknown-variant")]
        XCTAssertTrue(events.dropLast().allSatisfy(\.isPriced))
        XCTAssertFalse(try XCTUnwrap(events.last).isPriced)
        XCTAssertEqual(events[3].cost.total, 0.35, accuracy: 1e-9)
        let total = UsageStore.rankingDailyAggregate(events: events, now: now, appVersion: "test")
        XCTAssertEqual(total.totalTokens, 6 * 211_000)
        XCTAssertEqual(total.estimatedCostMicroUSD, Int64((events.reduce(0) { $0 + $1.cost.total } * 1e6).rounded()))
    }

    func testOpus55CachingAndFastPrices() throws {
        let p = try XCTUnwrap(PricingTable.pricing(for: "anthropic/claude-opus-5-5"))
        XCTAssertEqual(p.inputPerMTok, 4)
        XCTAssertEqual(p.outputPerMTok, 20)
        XCTAssertEqual(p.cacheReadPerMTok, 0.2)
        XCTAssertEqual(p.cacheWritePerMTok, 5)
        XCTAssertEqual(p.cacheWrite1hPerMTok, 8)
        XCTAssertEqual(PricingTable.fastMultiplier(for: "claude-opus-5-5"), 2)
        XCTAssertEqual(p.cost(input: 1_000_000, output: 1_000_000,
                              cacheWrite: 2_000_000, cacheWrite1h: 1_000_000,
                              cacheRead: 1_000_000), 37.2, accuracy: 0.000001)
    }

    func testGPT6SolAndLunaFullRequestThresholdIncludesCache() throws {
        for (model, input, output, read, write) in [
            ("gpt-6-sol", 2.0, 10.0, 0.2, 2.5),
            ("gpt-6-luna", 0.1, 0.5, 0.01, 0.125)
        ] {
            let p = try XCTUnwrap(PricingTable.pricing(for: model))
            XCTAssertEqual(p.inputPerMTok, input)
            XCTAssertEqual(p.outputPerMTok, output)
            XCTAssertEqual(p.cacheReadPerMTok, read)
            XCTAssertEqual(p.cacheWritePerMTok, write)
            XCTAssertEqual(PricingTable.fastMultiplier(for: model), 2)
            let at = p.breakdown(input: 2_000, output: 1000, cacheWrite: 0, cacheWrite1h: 0, cacheRead: 270_000)
            let over = p.breakdown(input: 2_001, output: 1000, cacheWrite: 0, cacheWrite1h: 0, cacheRead: 270_000)
            XCTAssertEqual(at.output, output * 0.001, accuracy: 0.000001)
            XCTAssertEqual(over.output, output * 0.0015, accuracy: 0.000001)
            XCTAssertEqual(over.cacheRead, read * 0.54, accuracy: 0.000001)
        }
        XCTAssertNil(PricingTable.pricing(for: "gpt-6-sol-unknown"))
        XCTAssertEqual(PricingTable.fastMultiplier(for: "claude-opus-4-80"), 1)
    }

    func testMiniMaxM4OfficialRatesAndUnpublishedVariants() throws {
        let p = try XCTUnwrap(PricingTable.pricing(for: "minimax/MiniMax-M4"))
        XCTAssertEqual(p.inputPerMTok, 0.8)
        XCTAssertEqual(p.outputPerMTok, 3.1)
        XCTAssertEqual(p.cacheReadPerMTok, 0.05)
        XCTAssertEqual(p.cacheWritePerMTok, 0, "官方未公布缓存写入价,不能凭空定价")
        XCTAssertEqual(PricingTable.fastMultiplier(for: "minimax-m4"), 1)
        // 官方没有公布的变体不能套用 M4 的价格。
        XCTAssertNil(PricingTable.pricing(for: "minimax-m4-highspeed"))
        XCTAssertNil(PricingTable.pricing(for: "minimax/MiniMax-M4.1"))
    }

    func testGPT63AstraOfficialRatesAndLongContextTier() throws {
        let p = try XCTUnwrap(PricingTable.pricing(for: "gpt-6.3-astra"))
        XCTAssertEqual(p.inputPerMTok, 8)
        XCTAssertEqual(p.outputPerMTok, 40)
        XCTAssertEqual(p.cacheReadPerMTok, 0.4)
        XCTAssertEqual(p.cacheWritePerMTok, 10)
        XCTAssertEqual(PricingTable.fastMultiplier(for: "gpt-6.3-astra"), 2)

        // 输入超过 272K 时整个请求按长上下文计费:输入 2x($16)、输出 1.5x($60),缓存读随输入倍率($0.80)。
        let standard = p.breakdown(input: 2_000, output: 1_000, cacheWrite: 0, cacheWrite1h: 0, cacheRead: 270_000)
        let long = p.breakdown(input: 2_001, output: 1_000, cacheWrite: 0, cacheWrite1h: 0, cacheRead: 270_000)
        XCTAssertEqual(standard.output, 40 * 0.001, accuracy: 0.000001)
        XCTAssertEqual(long.input, 16 * 0.002001, accuracy: 0.000001)
        XCTAssertEqual(long.output, 60 * 0.001, accuracy: 0.000001)
        XCTAssertEqual(long.cacheRead, 0.8 * 0.27, accuracy: 0.000001)

        // 官方没有公布的变体不能套用 Astra 的价格。
        XCTAssertNil(PricingTable.pricing(for: "gpt-6.3-astra-highspeed"))
        XCTAssertEqual(PricingTable.fastMultiplier(for: "gpt-6.3-astra-highspeed"), 1)
    }

    func testAntigravityClaudeEffortAliases() throws {
        let opusBase = try XCTUnwrap(PricingTable.pricing(for: "claude-opus-5-5"))
        for suffix in ["low", "medium", "high", "extra", "xhigh"] {
            let aliased = try XCTUnwrap(PricingTable.pricing(for: "claude-opus-5-5-\(suffix)"))
            XCTAssertEqual(aliased.inputPerMTok, opusBase.inputPerMTok)
            XCTAssertEqual(aliased.outputPerMTok, opusBase.outputPerMTok)
            XCTAssertEqual(PricingTable.fastMultiplier(for: "claude-opus-5-5-\(suffix)"), 2)
        }
        let sonnetBase = try XCTUnwrap(PricingTable.pricing(for: "claude-sonnet-5-5"))
        XCTAssertEqual(try XCTUnwrap(PricingTable.pricing(for: "claude-sonnet-5-5-medium")).inputPerMTok, sonnetBase.inputPerMTok)
        let fableBase = try XCTUnwrap(PricingTable.pricing(for: "claude-fable-5-2"))
        XCTAssertEqual(try XCTUnwrap(PricingTable.pricing(for: "claude-fable-5-2-high")).outputPerMTok, fableBase.outputPerMTok)
        // 未声明的未知变体仍不误套价格
        XCTAssertNil(PricingTable.pricing(for: "claude-opus-5-5-turbo"))
    }

    func testClaude56AndGeminiHeliumOfficialRates() throws {
        let opus56 = try XCTUnwrap(PricingTable.pricing(for: "anthropic/claude-opus-5-6"))
        XCTAssertEqual(opus56.inputPerMTok, 4, accuracy: 1e-9)
        XCTAssertEqual(opus56.outputPerMTok, 20, accuracy: 1e-9)
        XCTAssertEqual(opus56.cacheWritePerMTok, 5, accuracy: 1e-9)
        XCTAssertEqual(opus56.cacheWrite1hPerMTok, 8)
        XCTAssertEqual(opus56.cacheReadPerMTok, 0.2, accuracy: 1e-9)
        XCTAssertEqual(PricingTable.fastMultiplier(for: "claude-opus-5-6"), 2)
        XCTAssertEqual(PricingTable.fastMultiplier(for: "claude-opus-5.6"), 2)
        XCTAssertEqual(try XCTUnwrap(PricingTable.pricing(for: "claude-opus-5.6")).inputPerMTok, 4, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(PricingTable.pricing(for: "claude-opus-5-6[1m]")).outputPerMTok, 20, accuracy: 1e-9)
        for suffix in ["low", "medium", "high", "extra", "xhigh"] {
            let aliased = try XCTUnwrap(PricingTable.pricing(for: "claude-opus-5-6-\(suffix)"))
            XCTAssertEqual(aliased.inputPerMTok, 4, accuracy: 1e-9)
            XCTAssertEqual(PricingTable.fastMultiplier(for: "claude-opus-5-6-\(suffix)"), 2)
        }
        XCTAssertNil(PricingTable.pricing(for: "claude-opus-5-6-turbo"))

        let sonnet56 = try XCTUnwrap(PricingTable.pricing(for: "claude-sonnet-5-6"))
        XCTAssertEqual(sonnet56.inputPerMTok, 2, accuracy: 1e-9)
        XCTAssertEqual(sonnet56.outputPerMTok, 10, accuracy: 1e-9)
        XCTAssertEqual(sonnet56.cacheWritePerMTok, 2.5, accuracy: 1e-9)
        XCTAssertEqual(sonnet56.cacheWrite1hPerMTok, 4)
        XCTAssertEqual(sonnet56.cacheReadPerMTok, 0.1, accuracy: 1e-9)
        XCTAssertEqual(PricingTable.fastMultiplier(for: "claude-sonnet-5-6"), 1)
        XCTAssertEqual(try XCTUnwrap(PricingTable.pricing(for: "claude-sonnet-5.6")).inputPerMTok, 2, accuracy: 1e-9)
        for suffix in ["low", "medium", "high", "extra", "xhigh"] {
            let aliased = try XCTUnwrap(PricingTable.pricing(for: "claude-sonnet-5-6-\(suffix)"))
            XCTAssertEqual(aliased.outputPerMTok, 10, accuracy: 1e-9)
        }
        XCTAssertNil(PricingTable.pricing(for: "claude-sonnet-5-6-turbo"))

        let helium = try XCTUnwrap(PricingTable.pricing(for: "gemini-helium-tiered-high"))
        XCTAssertEqual(helium.inputPerMTok, 1.5, accuracy: 1e-9)
        XCTAssertEqual(helium.outputPerMTok, 7.5, accuracy: 1e-9)
        XCTAssertEqual(helium.cacheWritePerMTok, 0, accuracy: 1e-9)
        XCTAssertEqual(helium.cacheReadPerMTok, 0.075, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(PricingTable.pricing(for: "gemini-4-helium-tiered-xhigh")).inputPerMTok, 1.5, accuracy: 1e-9)
        XCTAssertNil(PricingTable.pricing(for: "gemini-helium-ultra"))
    }
}
