import XCTest
@testable import TokenMini

final class WorkbenchBreakdownTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_797_000_000)
    private let calendar = Calendar(identifier: .gregorian)

    private func record(_ product: ToolKind, _ model: String, tokens: Int, cost: Double?, billed: Bool = false,
                        metered: Bool = true, estimated: Bool = false) -> PricedEvent {
        PricedEvent(timestamp: now.addingTimeInterval(-120), tool: product, model: model, project: "workspace", session: "session",
                    input: tokens, output: 0, cacheWrite: 0, cacheRead: 0,
                    cost: CostBreakdown(input: cost ?? 0), cacheSavedUSD: 0,
                    isPriced: cost != nil, reportedCostUSD: estimated ? nil : cost, isBilledCost: billed,
                    costHasNoTokenBreakdown: !estimated && cost != nil, hasTokenCounts: metered)
    }

    func testBothAxesAndTrendCountTheSameRecordsExactlyOnce() throws {
        let events = [record(.workbuddy, "shared", tokens: 100, cost: 1, billed: true),
                      record(.cursor, "shared", tokens: 20, cost: 2),
                      record(.workbuddy, "version-2", tokens: 5, cost: 3, estimated: true),
                      record(.grok, "unknown", tokens: 7, cost: nil)]
        let result = UsageAggregator.run(events, filter: UsageFilter(time: .last7Days), now: now, calendar: calendar)
        let metrics = result.workbench
        XCTAssertEqual(metrics.total.tokens, 132)
        XCTAssertEqual(metrics.total.tokenRecords, 4)
        XCTAssertEqual(metrics.products[.workbuddy]?.tokens, 105)
        XCTAssertEqual(metrics.models["shared"]?.tokens, 120)
        XCTAssertEqual(metrics.models["unknown"]?.tokens, 7)
        XCTAssertEqual(metrics.total.unpriced, 1)
        XCTAssertEqual(metrics.total.billedUSD, 1)
        XCTAssertEqual(metrics.total.reportedUSD, 2)
        XCTAssertEqual(metrics.total.estimatedUSD, 3)
        XCTAssertEqual(metrics.total.estimatedRecords, 1)
        XCTAssertEqual(result.overview.totalTokens, metrics.total.tokens)
        XCTAssertEqual(result.trend.flatMap { $0.productUsage.values }.reduce(0) { $0 + $1.tokens }, 132)
        XCTAssertEqual(result.trend.flatMap { $0.modelUsage.values }.reduce(0) { $0 + $1.costUSD }, 6)
        let selected = UsageFilter(time: .last7Days, tools: [.workbuddy], models: ["shared"])
        let subset = UsageAggregator.run(events, filter: selected, now: now, calendar: calendar).workbench
        XCTAssertEqual(subset.products.count, 1)
        XCTAssertEqual(subset.models.count, 1)
        XCTAssertEqual(subset.total.tokens, 100)
        XCTAssertEqual(subset.total.records, 1)
    }

    func testReceiptWithoutTokensAndUnpricedSubsetStayUnknown() throws {
        let events = [record(.grok, "unknown", tokens: 0, cost: 0, billed: true, metered: false)]
        let all = UsageAggregator.run(events, filter: UsageFilter(time: .last24h), now: now, calendar: calendar).workbench.total
        XCTAssertEqual(all.tokenRecords, 0)
        XCTAssertEqual(all.billedRecords, 1)
        XCTAssertEqual(all.billedUSD, 0)
        let subset = UsageAggregator.run(events, filter: UsageFilter(time: .last24h, tokenTypes: [.input]), now: now, calendar: calendar)
        XCTAssertEqual(subset.workbench.total.billedRecords, 0)
        XCTAssertEqual(subset.workbench.total.unpriced, 1)
        XCTAssertEqual(subset.trend.flatMap { $0.modelUsage.values }.reduce(0) { $0 + $1.unpriced }, 1)
    }

    func testUnreportedCacheAndUnallocatedBilledAmount() throws {
        let scanTime = Date()
        let stamp = scanTime.addingTimeInterval(-120).timeIntervalSince1970
        let missingCache = try UsageImport.productRecord(Data("""
            {"productID":"grok","timestamp":\(stamp),"id":"a","model":"unspecified-model","input":70,"output":30}
            """.utf8))
        let explicitRead = try UsageImport.productRecord(Data("""
            {"productID":"workbuddy","timestamp":\(stamp),"id":"b","model":"unspecified-model","input":80,"output":10,"cacheRead":20}
            """.utf8))
        let bill = try UsageImport.productRecord(Data("""
            {"productID":"doubaoWork","timestamp":\(stamp),"id":"c","billedCostUSD":2.5}
            """.utf8))
        let events = [missingCache, explicitRead, bill].map { PricedEvent.from($0.event) }
        let all = UsageAggregator.run(events, filter: UsageFilter(time: .last24h), now: scanTime, calendar: calendar)
        XCTAssertEqual(all.workbench.total.tokens, 210)
        XCTAssertEqual(all.workbench.total.measuredInput, 100)
        XCTAssertEqual(all.workbench.total.cachedInput, 20)
        XCTAssertEqual(all.workbench.total.billedUSD, 2.5)
        XCTAssertEqual(all.trend.reduce(0) { $0 + $1.byType.unallocated }, 2.5)
        XCTAssertEqual(events[2].costUSD(for: [.input]), 0)
        XCTAssertFalse(events[2].hasPrice(for: [.input]))
        var historical = explicitRead
        historical.hasCacheBreakdown = nil
        XCTAssertTrue(historical.supplement(with: explicitRead))
        XCTAssertEqual(historical.hasCacheBreakdown, true)
        XCTAssertFalse(historical.supplement(with: explicitRead))
    }
}
