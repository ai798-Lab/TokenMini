import XCTest
@testable import TokenMini

final class ProductDirectoryTests: XCTestCase {
    func testEveryProductHasOneEntryAndRealProductsHaveHTTPSDestinations() {
        let ids = ProductDirectory.entries.map(\.tool)
        XCTAssertEqual(ids.count, Set(ids).count)
        XCTAssertEqual(Set(ids), Set(ToolKind.allCases))
        for entry in ProductDirectory.entries where entry.tool != .other {
            XCTAssertEqual(entry.officialURL?.scheme, "https", entry.title)
            XCTAssertNotNil(entry.officialURL?.host, entry.title)
        }
        let required: [ToolKind] = [
            .kimi, .kimiPlatform, .kimiChat, .deepseekHarness, .deepseekAPI, .deepseekChat,
            .minimaxCode, .minimaxPlatform, .traeCN, .traeInternational, .traeWork, .traeWorkInternational,
            .qwenCode, .qoder, .qoderWork, .codeBuddy, .workbuddy, .mimoCode, .mimo, .baiduComate,
            .huaweiCodeArts, .codeFlicker, .bailian, .volcengine, .zai, .tencentTokenHub, .qianfan,
            .stepFun, .siliconFlow, .huaweiMaaS, .iflytekMaaS, .modelScope, .longCat, .doubao, .doubaoWork,
            .qwenChat, .qwenWork, .yuanbao, .ima, .baiduWenxin, .zhipuChat, .sparkDesk, .lingguang, .cherryStudio,
            .chatbox, .coze, .dify, .jimeng, .kling, .hailuo, .wan, .codex, .claude, .antigravity, .gemini,
            .opencode, .openCodeGo, .cursor, .copilot, .windsurf, .kiro, .jetBrainsAI, .junie, .zed, .cline,
            .kiloCode, .aider, .continueDev, .amp, .factoryDroid, .augment, .warp, .openAI, .anthropic,
            .googleAIStudio, .vertexAI, .azureOpenAI, .bedrock, .openRouter, .xai, .mistral, .groq, .cohere,
            .together, .fireworks, .huggingFace, .vercelAIGateway, .chatGPT, .claudeChat, .geminiChat,
            .grok, .perplexity, .poe, .microsoft365Copilot, .notebookLM, .notionAI, .manus, .openClaw,
            .hermes, .openWebUI, .lobeHub, .ollama, .lmStudio, .replit, .lovable, .bolt, .v0,
            .midjourney, .runway, .firefly, .suno, .elevenLabs
        ]
        XCTAssertTrue(Set(required).isSubset(of: Set(ids)))
    }

    func testAliasesAndFiltersResolveToDistinctProducts() {
        useInterfaceLanguage(.simplifiedChinese)
        XCTAssertEqual(ProductDirectory.search("豆包办公").map(\.tool), [.doubaoWork])
        XCTAssertEqual(ProductDirectory.search("qWeN-wOrK").map(\.tool), [.qwenWork])
        XCTAssertEqual(ProductDirectory.search("千文办公").map(\.tool), [.qwenWork])
        XCTAssertEqual(ProductDirectory.search("Workbody").map(\.tool), [.workbuddy])
        XCTAssertEqual(ProductDirectory.search("Windsurf").map(\.tool), [.windsurf])
        XCTAssertEqual(ProductDirectory.search("Grok Build").map(\.tool), [.cursor])
        XCTAssertEqual(ProductDirectory.search("Grok", category: .conversation).map(\.tool), [.grok])
        XCTAssertEqual(ProductDirectory.search("claude", region: .international, category: .conversation).map(\.tool), [.claudeChat])
        XCTAssertTrue(ProductDirectory.search("OpenCode", region: .domestic).isEmpty)
        XCTAssertEqual(ProductDirectory.search("").count, ToolKind.allCases.count)
    }

    func testDirectoryReflectsMeteringAndKeepsCursorAndWorkBuddyImports() {
        XCTAssertEqual(ToolKind.cursor.product.access, .local)
        XCTAssertEqual(ToolKind.workbuddy.product.access, .local)
        XCTAssertEqual(ToolKind.openCodeGo.product.access, .local)
        XCTAssertEqual(ToolKind.traeWork.product.access, .officialSync)
        XCTAssertEqual(ToolKind.deepseekAPI.product.access, .usageLog)
        let importable = Set(ProductDirectory.importable.map(\.tool))
        XCTAssertTrue(Set<ToolKind>([.claude, .codex, .cursor, .workbuddy, .grok, .doubaoWork, .qwenWork, .other]).isSubset(of: importable))
        XCTAssertFalse(importable.contains(.midjourney))
        XCTAssertFalse(importable.contains(.chatGPT))
    }

    func testOldLedgerAndReimportsKeepOriginalProductIDs() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let legacy = """
        [{"id":"historic","timestamp":700000000,"tool":"windsurf","model":"old-model","input":13,
          "output":2,"cacheWrite":0,"cacheRead":0,"project":"test","session":"old"}]
        """
        let file = UsageImport.location(home: home)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(legacy.utf8).write(to: file)
        let csv = "Date,Model,Input Tokens,Output Tokens,Request ID\n2026-01-01T00:00:00Z,test,8,4,one\n"
        let cursor = try UsageImport.parse(Data(csv.utf8), format: "csv", tool: .cursor)
        let grokChat = try UsageImport.parse(Data(csv.utf8), format: "csv", tool: .grok)
        XCTAssertEqual(try UsageImport.save(cursor + grokChat, home: home), 2)
        XCTAssertEqual(try UsageImport.save(cursor, home: home), 0)
        let rows = try UsageImport.load(home: home)
        XCTAssertEqual(rows.map { $0.event.sourceApp }, ["windsurf", "cursor", "grok"])
        XCTAssertEqual(rows[0].tool.label, "Devin Desktop")
        XCTAssertEqual(rows[0].input, 13)
    }

    func testSelectedProductImportAcceptsUndisclosedModelOrBillAndRejectsMixedFile() throws {
        let bill = #"{"productID":"qwenWork","id":"one","timestamp":"2026-01-01T00:00:00Z","billedCostUSD":0.25}"#
        let other = #"{"productID":"doubaoWork","id":"two","timestamp":"2026-01-01T00:00:00Z","input":20,"output":5}"#
        let rows = try UsageSourcesView.records(in: Data(bill.utf8), format: "jsonl", selectedTool: .qwenWork, target: .qwenWork)
        XCTAssertEqual(rows.first?.model, "unknown")
        XCTAssertEqual(rows.first?.costUSD, 0.25)
        XCTAssertEqual(rows.first?.hasTokenCounts, false)
        let mixed = Data((bill + "\n" + other).utf8)
        XCTAssertThrowsError(try UsageSourcesView.records(in: mixed, format: "jsonl", selectedTool: .qwenWork, target: .qwenWork))
        XCTAssertEqual(try UsageSourcesView.records(in: mixed, format: "jsonl", selectedTool: .qwenWork, target: nil).map(\.tool),
                       [.qwenWork, .doubaoWork])
    }

    @MainActor func testPinnedProductsSurviveRelaunchAndCanBeRemovedWithoutUsage() throws {
        let suite = "TokenMiniTests.Products." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let pins = ProductPins(defaults: defaults)
        XCTAssertTrue(pins.tools.isEmpty)
        pins.toggle(.doubaoWork)
        pins.toggle(.grok)
        let reopened = ProductPins(defaults: defaults)
        XCTAssertEqual(reopened.tools, [.doubaoWork, .grok])
        reopened.toggle(.doubaoWork)
        XCTAssertEqual(ProductPins(defaults: defaults).tools, [.grok])
    }
}
