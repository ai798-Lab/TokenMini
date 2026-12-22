import XCTest
@testable import TokenMini

final class LatestModelPricingTests: XCTestCase {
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
