import XCTest
@testable import TokenMini

final class UsageHistoryTests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return cal
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    private func event(_ when: Date, priced: Bool = true, project: String = "A") -> PricedEvent {
        PricedEvent(timestamp: when, tool: .codex, model: "example", project: project, session: project,
                    input: 13, output: 3, cacheWrite: 2, cacheRead: 5,
                    cost: CostBreakdown(input: priced ? 1 : 0, output: priced ? 2 : 0),
                    cacheSavedUSD: 0, isPriced: priced)
    }

    func testCalendarPresetsAndWeekDrillDownAgreeAcrossSurfaces() throws {
        let now = date(2024, 3, 1, 12, 34)
        let events = [event(date(2023, 3, 1)), event(date(2023, 3, 2)), event(date(2023, 9, 2)),
                      event(date(2023, 12, 3)), event(date(2024, 2, 29), priced: false), event(now)]
        let menu = UsageStore.aggregate(priced: events, now: now, calendar: calendar).history
        for (range, start, count) in [(UsageFilter.TimeRange.last90Days, date(2023, 12, 3), 2),
                                      (.lastHalfYear, date(2023, 9, 2), 3),
                                      (.lastYear, date(2023, 3, 2), 4)] {
            let bounds = UsageAggregator.timeBounds(range, now: now, cal: calendar)
            XCTAssertEqual(bounds.0, start)
            XCTAssertEqual(bounds.1, now)
            let dashboard = UsageAggregator.run(events, filter: UsageFilter(time: range), now: now, calendar: calendar)
            let small = menu.points(for: range, calendar: calendar)
            XCTAssertEqual(small.map(\.tokens), dashboard.trend.map(\.tokens))
            XCTAssertEqual(small.map(\.costUSD), dashboard.trend.map(\.costUSD))
            XCTAssertEqual(small.reduce(0) { $0 + $1.totals.records }, count)
            XCTAssertEqual(small.reduce(0) { $0 + $1.tokens }, count * 23)
            XCTAssertEqual(dashboard.overview.eventCount, count)
            XCTAssertEqual(small.last?.interval?.end, now)
            for point in small where point.unit == .week {
                XCTAssertEqual(point.daily.values.reduce(0) { $0 + $1.tokens }, point.tokens)
                XCTAssertEqual(point.daily.keys.sorted(), dashboard.trend[point.id].daily.keys.sorted())
            }
        }
    }

    func testActivityCalendarAndIntradayDrillDownRespectDSTAndFilter() throws {
        let now = date(2026, 11, 1, 4, 35)
        let day = calendar.startOfDay(for: now)
        let events = [event(day.addingTimeInterval(-1)), event(day), event(day.addingTimeInterval(900)),
                      event(now.addingTimeInterval(-1), priced: false), event(now.addingTimeInterval(-2), project: "B"), event(now)]
        let history = UsageStore.aggregate(priced: events, now: now, calendar: calendar).history
        let slots = ActivityCalendar(history: history, range: .lastYear, scale: .intraday, day: day, calendar: calendar)
        XCTAssertEqual(slots.columns, 25)
        XCTAssertEqual(slots.cells.count, 100)
        XCTAssertEqual(slots.cells[0]?.interval.start, day)
        XCTAssertEqual(slots.cells[1]?.tally.tokens, 23)
        XCTAssertEqual(slots.cells[2]?.tally.records, 0)
        XCTAssertEqual(slots.cells.compactMap { $0 }.reduce(0) { $0 + $1.tally.tokens }, history.daily[day]?.tokens)
        XCTAssertTrue(try XCTUnwrap(slots.cells.last!).future)
        var filter = UsageFilter(time: .lastYear)
        filter.projects = ["A"]
        filter.tokenTypes = [.cacheRead]
        let board = UsageAggregator.run(events, filter: filter, now: now, calendar: calendar)
        XCTAssertEqual(board.activity.daily[day]?.tokens, 15)
        XCTAssertEqual(board.activity.daily[day]?.unpriced, 1)
        XCTAssertNil(board.overview.deltaPct)
        for scale in [ActivityScale.daily, .weekly, .cumulative] {
            let grid = ActivityCalendar(history: board.activity, range: .lastYear, scale: scale, day: nil, calendar: calendar)
            let cells = grid.cells.compactMap { $0 }
            if scale == .cumulative {
                XCTAssertEqual(cells.last?.tally.tokens, board.overview.totalTokens)
            } else {
                XCTAssertEqual(cells.reduce(0) { $0 + $1.tally.tokens }, board.overview.totalTokens)
            }
            XCTAssertEqual(Set(cells.map { $0.interval.start }).count, cells.count)
        }
        let spring = date(2026, 3, 8)
        XCTAssertEqual(ActivityCalendar(history: history, range: .lastYear, scale: .intraday, day: spring, calendar: calendar).columns, 23)
        XCTAssertEqual(ActivityCalendar(history: history, range: .lastYear, scale: .intraday, day: date(2026, 3, 9), calendar: calendar).columns, 24)
    }

    func testRepeatedLocalHourHasSeparateSelectableLabels() {
        let now = date(2026, 11, 1, 4)
        let repeat1 = date(2026, 11, 1, 1, 30)
        let board = UsageAggregator.run([event(repeat1), event(repeat1.addingTimeInterval(3600))],
                                        filter: UsageFilter(time: .today), now: now, calendar: calendar)
        XCTAssertEqual(board.trend.count, 5)
        XCTAssertEqual(Set(board.trend.map(\.label)).count, 5)
        XCTAssertEqual(board.trend.filter { $0.totals.records == 1 }.count, 2)
    }

    func testVersionTwoLedgerReopensUnchangedSourceForAnnualHistory() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let now = date(2026, 12, 5, 15)
        let file = root.appendingPathComponent("rollout-old.jsonl")
        let row = #"{"timestamp":"2026-03-01T12:00:00Z","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":23,"output_tokens":3}}}}"#
        try (row + "\n").write(to: file, atomically: true, encoding: .utf8)
        let attributes = try file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let old: [String: Any] = ["parserVersion": 2, "mtime": try XCTUnwrap(attributes.contentModificationDate),
                                  "size": try XCTUnwrap(attributes.fileSize), "events": [], "session": "rollout-old", "project": "A"]
        let ledger = root.appendingPathComponent("ledger.plist")
        try PropertyListSerialization.data(fromPropertyList: [file.path: old], format: .binary, options: 0).write(to: ledger)
        func scan() -> [UsageEvent] { CodexScanner(baseDirectories: [root], ledgerURL: ledger).scanAll(now: now) }
        XCTAssertEqual(scan().map(\.inputTokens), [23])
        XCTAssertEqual(scan().map(\.outputTokens), [3])
        try FileManager.default.removeItem(at: file)
        XCTAssertEqual(scan().count, 1)
    }
}
