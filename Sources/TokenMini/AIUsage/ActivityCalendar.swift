import Foundation

enum ActivityScale: CaseIterable, Identifiable {
    case daily, weekly, cumulative, intraday
    var id: Self { self }
    var label: String {
        switch self {
        case .daily: return L10n.text("每天")
        case .weekly: return L10n.text("每周")
        case .cumulative: return L10n.text("累计")
        case .intraday: return L10n.text("24 小时")
        }
    }
}

/// Column-major dates keep pointer, keyboard and VoiceOver navigation on the same calendar.
struct ActivityCalendar {
    struct Cell {
        let interval: DateInterval
        let tally: UsageTally
        var future = false
    }
    struct Tick {
        let column: Int
        let date: Date
    }

    var rows = 7
    var columns = 0
    var cells: [Cell?] = []
    var ticks: [Tick] = []
    var window: DateInterval?
    var thresholds: [Int] = []

    init() {}

    init(history: UsageHistory, range: UsageFilter.TimeRange, scale: ActivityScale,
         day: Date?, calendar cal: Calendar = .current) {
        guard let now = history.scannedAt else { return }
        if scale == .intraday {
            guard let span = cal.dateInterval(of: .day, for: min(day ?? now, now)) else { return }
            window = span
            rows = 4
            // A local civil day can have 23 or 25 hours. Keep both repeated hours separately.
            columns = Int(ceil(span.duration / 3600))
            for i in 0..<(4 * columns) {
                let start = span.start.addingTimeInterval(Double(i) * 900)
                guard start < span.end else { cells.append(nil); continue }
                let end = min(start.addingTimeInterval(900), span.end)
                let future = start >= now
                let effectiveEnd = future ? end : min(end, now)
                cells.append(Cell(interval: DateInterval(start: start, end: effectiveEnd),
                                  tally: history.quarters[UsageHistory.quarterIndex(start)] ?? UsageTally(), future: future))
                if i % 12 == 0 { ticks.append(Tick(column: i / 4, date: start)) }
            }
        } else {
            let (start, end) = UsageAggregator.timeBounds(range, now: now, cal: cal)
            window = DateInterval(start: start, end: end)
            let first = cal.startOfDay(for: start)
            let last = cal.startOfDay(for: end)
            let weekday = (cal.component(.weekday, from: first) + 5) % 7
            guard let monday = cal.date(byAdding: .day, value: -weekday, to: first) else { return }
            let dayCount = (cal.dateComponents([.day], from: first, to: last).day ?? 0) + 1
            let weeks = (weekday + dayCount + 6) / 7
            let firstMonth = cal.dateInterval(of: .month, for: monday)?.start ?? monday
            if scale == .weekly {
                rows = 5
                columns = 1 + (cal.dateComponents([.month], from: firstMonth, to: last).month ?? 0)
            } else {
                columns = weeks
            }
            cells = Array(repeating: nil, count: columns * rows)
            var cumulative = UsageTally()
            var lastMonth: Int?
            for w in 0..<weeks {
                guard let week = cal.date(byAdding: .day, value: w * 7, to: monday),
                      let nextWeek = cal.date(byAdding: .day, value: 7, to: week) else { continue }
                var weekTally = UsageTally()
                for row in 0..<7 {
                    guard let date = cal.date(byAdding: .day, value: row, to: week),
                          date >= first, date <= last,
                          let tomorrow = cal.date(byAdding: .day, value: 1, to: date) else { continue }
                    let tally = history.daily[date] ?? UsageTally()
                    weekTally += tally
                    if scale != .weekly {
                        cumulative += tally
                        cells[w * rows + row] = Cell(interval: DateInterval(start: date, end: min(tomorrow, end)),
                                                     tally: scale == .cumulative ? cumulative : tally)
                        let month = cal.component(.month, from: date)
                        if month != lastMonth { ticks.append(Tick(column: w, date: date)); lastMonth = month }
                    }
                }
                if scale == .weekly {
                    let column = cal.dateComponents([.month], from: firstMonth, to: week).month ?? 0
                    let row = (cal.component(.day, from: week) - 1) / 7
                    cells[column * rows + row] = Cell(interval: DateInterval(start: max(first, week), end: min(end, nextWeek)), tally: weekTally)
                    if ticks.last?.column != column { ticks.append(Tick(column: column, date: week)) }
                }
            }
        }
        let active = cells.compactMap { $0?.tally.tokens }.filter { $0 > 0 }.sorted()
        if !active.isEmpty { thresholds = [0.25, 0.5, 0.75].map { active[Int(Double(active.count - 1) * $0)] } }
    }

    func level(_ tally: UsageTally) -> Int {
        guard tally.tokens > 0 else { return 0 }
        return 1 + thresholds.filter { tally.tokens > $0 }.count
    }
}
