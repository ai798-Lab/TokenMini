import Foundation

/// A missing price, a recorded zero and an interval without a record have distinct meanings.
struct UsageTally: Sendable {
    var tokens = 0
    var cacheRead = 0
    var costUSD = 0.0
    var records = 0
    var tokenRecords = 0
    var unpriced = 0

    init() {}

    init(_ event: PricedEvent, types: Set<TokenType> = []) {
        tokens = event.tokens(types)
        cacheRead = types.isEmpty || types.contains(.cacheRead) ? event.cacheRead : 0
        costUSD = event.costUSD(for: types)
        records = 1
        tokenRecords = event.hasTokenCounts ? 1 : 0
        unpriced = event.hasPrice(for: types) ? 0 : 1
    }

    static func += (lhs: inout Self, rhs: Self) {
        lhs.tokens += rhs.tokens
        lhs.cacheRead += rhs.cacheRead
        lhs.costUSD += rhs.costUSD
        lhs.records += rhs.records
        lhs.tokenRecords += rhs.tokenRecords
        lhs.unpriced += rhs.unpriced
    }
}

/// Only occupied local days and 15-minute intervals are stored. All chart selections use these counts.
struct UsageHistory: Sendable {
    let id = UUID()
    var scannedAt: Date?
    private(set) var daily: [Date: UsageTally] = [:]
    private(set) var quarters: [Int: UsageTally] = [:]

    static func quarterIndex(_ date: Date) -> Int { Int(floor(date.timeIntervalSince1970 / 900)) }

    mutating func record(_ tally: UsageTally, at date: Date, day: Date) {
        daily[day, default: UsageTally()] += tally
        quarters[Self.quarterIndex(date), default: UsageTally()] += tally
    }

    func points(for range: UsageFilter.TimeRange, calendar: Calendar = .current) -> [TrendPoint] {
        guard let scannedAt else { return [] }
        let (start, end) = UsageAggregator.timeBounds(range, now: scannedAt, cal: calendar)
        let plan = BucketPlan(start: start, end: end, cal: calendar)
        var points = plan.emptyPoints()
        for (day, tally) in daily where day >= start && day < end {
            guard let i = plan.bucketIndex(for: day), points.indices.contains(i) else { continue }
            points[i].totals += tally
            if plan.unit == .week { points[i].daily[day] = tally }
        }
        return points
    }
}
