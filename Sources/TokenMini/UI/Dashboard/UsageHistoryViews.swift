import SwiftUI
import Charts
import AppKit

extension DisplaySettings {
    var historyInk: Color {
        switch theme {
        case .prism: Prism.silver
        case .klein: Klein.text
        case .gameboy: GameBoy.lcdInk
        case .walkman: Walkman.chrome
        case .popart: PopArt.ink
        case .hud: HUD.text
        case .led: LED.text
        case .classic: .primary
        }
    }

    var historySecondary: Color {
        switch theme {
        case .prism: Prism.secondary
        case .klein: Klein.secondary
        case .gameboy: GameBoy.lcdDark
        case .walkman: Walkman.secondary
        case .popart: PopArt.muted
        case .hud: HUD.dim
        case .led: LED.dim
        case .classic: .secondary
        }
    }
}

enum HistoryText {
    enum Stamp { case date, time }

    static func stamp(_ date: Date, _ style: Stamp) -> String {
        let format: Date.FormatString = style == .date ? "\(year: .defaultDigits)/\(month: .twoDigits)/\(day: .twoDigits)" : "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)"
        return date.formatted(Date.VerbatimFormatStyle(format: format, timeZone: .current, calendar: .current))
    }

    static func hourRange(_ interval: DateInterval) -> String {
        let cal = Calendar.current
        let start = stamp(interval.start, .date) + " " + stamp(interval.start, .time)
        let end = (cal.isDate(interval.start, inSameDayAs: interval.end) ? "" : stamp(interval.end, .date) + " ") + stamp(interval.end, .time)
        if cal.timeZone.secondsFromGMT(for: interval.start) != cal.timeZone.secondsFromGMT(for: interval.end) {
            return start + " " + (cal.timeZone.abbreviation(for: interval.start) ?? "") + " – " + end + " " + (cal.timeZone.abbreviation(for: interval.end) ?? "")
        }
        return start + " – " + end
    }

    static func title(_ point: TrendPoint) -> String {
        guard let interval = point.interval else { return stamp(point.date, .date) }
        switch point.unit {
        case .hour: return hourRange(interval)
        case .day: return stamp(point.date, .date)
        case .week:
            return stamp(interval.start, .date) + " – " + stamp(max(interval.start, interval.end.addingTimeInterval(-0.001)), .date)
        }
    }

    static func exactTokens(_ tally: UsageTally) -> String {
        if tally.records > 0 && tally.tokenRecords == 0 { return L10n.text("Token 未提供") }
        return tally.tokens.formatted(.number.locale(AppLanguage.current.locale)) + " Token"
    }

    @MainActor static func cost(_ tally: UsageTally, _ settings: DisplaySettings) -> String {
        if tally.records == 0 { return L10n.text("无用量记录") }
        if tally.unpriced == tally.records { return L10n.text("费用待定价") }
        let amount = settings.currencyStr(tally.costUSD)
        return tally.unpriced > 0 ? L10n.text("已定价部分 \(amount)") : L10n.text("已知费用 \(amount)")
    }
}

// The hit target is the entire category band, including an empty day or an unpriced model.
private struct PlotPointerReader: NSViewRepresentable {
    let moved: (CGFloat?) -> Void

    final class Reader: NSView {
        var moved: ((CGFloat?) -> Void)?
        private var monitor: Any?
        private var trackingArea: NSTrackingArea?
        private var observers: [NSObjectProtocol] = []
        private var watchdog: Timer?
        private var lastReportedX: CGFloat?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let trackingArea { removeTrackingArea(trackingArea) }
            let area = NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            trackingArea = area
        }

        override func mouseMoved(with event: NSEvent) {
            syncWithCurrentMouseLocation()
        }

        override func mouseExited(with event: NSEvent) {
            emit(nil)
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard let window else {
                emit(nil)
                return
            }
            window.acceptsMouseMovedEvents = true
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .scrollWheel]) { [weak self] event in
                guard let self else { return event }
                if event.window === self.window {
                    self.syncWithCurrentMouseLocation()
                } else {
                    self.emit(nil)
                }
                return event
            }
            let nc = NotificationCenter.default
            observers.append(nc.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
                self?.emit(nil)
            })
            observers.append(nc.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
                self?.emit(nil)
            })
            observers.append(nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                self?.emit(nil)
            })
            if let clipView = enclosingScrollView?.contentView {
                clipView.postsBoundsChangedNotifications = true
                observers.append(nc.addObserver(forName: NSView.boundsDidChangeNotification, object: clipView, queue: .main) { [weak self] _ in
                    self?.syncWithCurrentMouseLocation()
                })
            }
        }

        private func syncWithCurrentMouseLocation() {
            guard let window, window.isVisible else {
                emit(nil)
                return
            }
            let screenPoint = NSEvent.mouseLocation
            guard window.frame.contains(screenPoint) else {
                emit(nil)
                return
            }
            let topWindow = NSWindow.windowNumber(at: screenPoint, belowWindowWithWindowNumber: 0)
            if topWindow != 0 && topWindow != window.windowNumber {
                emit(nil)
                return
            }
            let windowPoint = window.convertPoint(fromScreen: screenPoint)
            let localPoint = convert(windowPoint, from: nil)
            guard bounds.contains(localPoint), visibleRect.contains(localPoint) else {
                emit(nil)
                return
            }
            emit(localPoint.x)
        }

        private func emit(_ x: CGFloat?) {
            if x == nil && lastReportedX == nil { return }
            lastReportedX = x
            if x != nil {
                startWatchdogIfNeeded()
            } else {
                stopWatchdog()
            }
            moved?(x)
        }

        private func startWatchdogIfNeeded() {
            guard watchdog == nil else { return }
            let timer = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in
                self?.syncWithCurrentMouseLocation()
            }
            RunLoop.main.add(timer, forMode: .common)
            watchdog = timer
        }

        private func stopWatchdog() {
            watchdog?.invalidate()
            watchdog = nil
        }

        func stop() {
            stopWatchdog()
            if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
            for observer in observers { NotificationCenter.default.removeObserver(observer) }
            observers.removeAll()
            lastReportedX = nil
        }
    }

    func makeNSView(context: Context) -> Reader { Reader() }
    func updateNSView(_ view: Reader, context: Context) { view.moved = moved }
    static func dismantleNSView(_ view: Reader, coordinator: ()) { view.stop() }
}

struct UsagePlotOverlay: View {
    let proxy: ChartProxy
    let points: [TrendPoint]
    @Binding var selected: String?
    let accent: Color
    var onSelect: (TrendPoint) -> Void = { _ in }
    @ObservedObject private var settings = DisplaySettings.shared

    var body: some View {
        GeometryReader { geometry in
            if let anchor = proxy.plotFrame {
                let frame = geometry[anchor]
                ZStack(alignment: .topLeading) {
                    Rectangle().fill(.clear).contentShape(Rectangle())
                        .background {
                            PlotPointerReader { x in
                                let key: String? = x.flatMap { proxy.value(atX: $0) }
                                if selected != key { selected = key }
                            }.allowsHitTesting(false)
                        }
                        .onTapGesture { location in
                            guard let key: String = proxy.value(atX: location.x),
                                  let point = points.first(where: { $0.label == key }) else { return }
                            onSelect(point)
                        }
                        .onDisappear { selected = nil }
                        .accessibilityHidden(true)
                    if let selected, let point = points.first(where: { $0.label == selected }),
                       let x = proxy.position(forX: selected) {
                        Rectangle().fill(accent.opacity(0.7)).frame(width: 1, height: frame.height)
                            .offset(x: x).allowsHitTesting(false)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(HistoryText.title(point)).font(.caption2)
                            if point.totals.records > 0 {
                                Text(HistoryText.exactTokens(point.totals)).font(.caption.bold())
                                    .lineLimit(1).minimumScaleFactor(0.8)
                            }
                            if point.totals.cacheRead > 0 { Text(L10n.text("其中缓存读 \(settings.tokens(point.totals.cacheRead))")).font(.caption2) }
                            Text(HistoryText.cost(point.totals, settings)).font(.caption2)
                        }
                        .monospacedDigit().foregroundStyle(settings.historyInk)
                        .padding(.horizontal, 7).padding(.vertical, 4)
                        .background(tooltipFill, in: RoundedRectangle(cornerRadius: tooltipRadius))
                        .overlay {
                            RoundedRectangle(cornerRadius: tooltipRadius)
                                .strokeBorder(tooltipStroke, lineWidth: settings.isGameBoy || settings.isPopArt ? 1.5 : 1)
                        }
                        .frame(width: max(1, (x > frame.width / 2 ? x : frame.width - x) - 7),
                               alignment: x > frame.width / 2 ? .trailing : .leading)
                        .offset(x: x > frame.width / 2 ? 0 : x + 7, y: 3).allowsHitTesting(false)
                    }
                }
                .frame(width: frame.width, height: frame.height)
                .position(x: frame.midX, y: frame.midY)
            }
        }
    }

    private var tooltipRadius: CGFloat {
        switch settings.theme {
        case .gameboy: return 0
        case .klein: return 8
        default: return 5
        }
    }

    private var tooltipFill: AnyShapeStyle {
        switch settings.theme {
        case .klein: return AnyShapeStyle(Color(red: 9/255, green: 24/255, blue: 76/255).opacity(0.92))
        case .gameboy: return AnyShapeStyle(GameBoy.lcdLightest)
        case .walkman: return AnyShapeStyle(Walkman.shell.opacity(0.96))
        case .popart: return AnyShapeStyle(PopArt.yellow)
        case .prism, .hud, .led: return AnyShapeStyle(Color(white: 0.13))
        case .classic: return AnyShapeStyle(.regularMaterial)
        }
    }

    private var tooltipStroke: Color {
        switch settings.theme {
        case .gameboy: return GameBoy.lcdInk
        case .popart: return PopArt.ink
        case .klein: return Color.white.opacity(0.26)
        default: return accent.opacity(0.55)
        }
    }
}

struct CompactUsageHistoryView: View {
    @EnvironmentObject private var usage: UsageStore
    @ObservedObject private var settings = DisplaySettings.shared
    @State private var range: UsageFilter.TimeRange = .last7Days
    @State private var points: [TrendPoint] = []
    @State private var weekKey: String?
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(L10n.text("等价成本趋势")).font(.system(size: 12, weight: .semibold)).foregroundStyle(settings.historyInk)
                Spacer()
                Menu {
                    Picker(L10n.text("时间范围"), selection: $range) {
                        ForEach(UsageFilter.TimeRange.historyPresets, id: \.self) { Text($0.label).tag($0) }
                    }
                } label: {
                    Label(range.label, systemImage: "calendar").foregroundStyle(settings.historyInk)
                }
                .menuStyle(.borderlessButton).fixedSize().controlSize(.small).accessibilityLabel(L10n.text("时间范围") + " · " + range.label)
            }
            if usage.menuHistory.scannedAt == nil {
                ProgressView(L10n.text("正在扫描本地会话…")).controlSize(.small)
                    .foregroundStyle(settings.historySecondary)
                    .frame(maxWidth: .infinity, minHeight: 90)
            } else {
                if let week = points.first(where: { $0.label == weekKey }) {
                    WeekUsageDetail(week: week, accent: accent) { weekKey = nil }
                } else {
                    DailyCostPlot(points: points, accent: accent) { if $0.unit == .week { weekKey = $0.label } }
                    Text(points.first?.unit == .week ? L10n.text("点按周柱查看每天") : L10n.text("移到柱子查看 Token 和费用"))
                        .font(.caption2).foregroundStyle(settings.historySecondary)
                    if let first = usage.menuHistory.daily.keys.min(), let start = points.first?.date, first > start,
                       range == .last90Days || range == .lastHalfYear || range == .lastYear {
                        Text(L10n.text("最早可见记录 \(HistoryText.stamp(first, .date))")).font(.caption2).foregroundStyle(settings.historySecondary)
                    }
                }
                Divider()
                TokenActivityView(history: usage.menuHistory, range: range, accent: accent, compact: true)
            }
        }
        .onChange(of: range, initial: true) { _, new in
            weekKey = nil
            points = usage.menuHistory.points(for: new)
        }
        .onChange(of: usage.menuHistory.scannedAt) { _, _ in points = usage.menuHistory.points(for: range) }
    }
}

struct DailyCostPlot: View {
    let points: [TrendPoint]
    let accent: Color
    var onSelect: (TrendPoint) -> Void = { _ in }
    @State private var selected: String?
    @ObservedObject private var settings = DisplaySettings.shared

    var body: some View {
        let domain = points.map(\.label)
        let step = max(1, Int(ceil(Double(domain.count) / 7)))
        let ticks = stride(from: 0, to: domain.count, by: step).map { domain[$0] }
        Chart(points) { point in
            BarMark(x: .value(L10n.text("日期"), point.label), y: .value(L10n.text("等价成本"), point.costUSD), width: .ratio(0.62))
                .foregroundStyle(
                    settings.isGameBoy
                        ? LinearGradient(colors: [GameBoy.lcdInk, GameBoy.lcdDark], startPoint: .top, endPoint: .bottom)
                        : LinearGradient(colors: [accent, accent.opacity(0.3)], startPoint: .top, endPoint: .bottom)
                )
                .cornerRadius(settings.isGameBoy ? 0 : 2)
                .accessibilityLabel(HistoryText.title(point))
                .accessibilityValue(HistoryText.exactTokens(point.totals) + " · " + HistoryText.cost(point.totals, settings))
            if point.costUSD == 0 && point.totals.records > 0 {
                PointMark(x: .value(L10n.text("日期"), point.label), y: .value(L10n.text("等价成本"), 0))
                    .symbolSize(15).foregroundStyle(accent)
            }
        }
        .chartXScale(domain: domain)
        .chartXAxis {
            AxisMarks(values: ticks) { value in
                if let label = value.as(String.self) { AxisValueLabel { Text(String(label.suffix(5))).font(.system(size: 9)).monospacedDigit().foregroundStyle(settings.historySecondary) } }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(settings.historySecondary.opacity(0.16))
                if let cost = value.as(Double.self) { AxisValueLabel { Text(settings.currencyCompact(cost)).font(.system(size: 9)).foregroundStyle(settings.historySecondary) } }
            }
        }
        .chartOverlay { proxy in UsagePlotOverlay(proxy: proxy, points: points, selected: $selected, accent: accent, onSelect: onSelect) }
        .frame(height: 90).transaction { $0.animation = nil }
        .onChange(of: domain) { _, _ in selected = nil }
    }
}

struct WeekUsageDetail: View {
    let week: TrendPoint
    let accent: Color
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(HistoryText.title(week)).font(.caption).monospacedDigit()
                Spacer()
                Button(action: dismiss) { Label(L10n.text("返回"), systemImage: "arrow.uturn.backward") }.controlSize(.small)
            }
            if let interval = week.interval {
                let plan = BucketPlan(start: interval.start, end: interval.end, cal: .current, unit: .day)
                let days = plan.emptyPoints().map { point in
                    var day = point
                    day.totals = week.daily[day.date] ?? UsageTally()
                    return day
                }
                DailyCostPlot(points: days, accent: accent)
            }
        }
    }
}
