import SwiftUI

struct TokenActivityView: View {
    let history: UsageHistory
    let range: UsageFilter.TimeRange
    let accent: Color
    var compact = false

    @State private var scale = ActivityScale.daily
    @State private var day: Date?
    @State private var selected: Int?
    @State private var grid = ActivityCalendar()
    @State private var width: CGFloat = 310
    @FocusState private var gridFocused: Bool
    @ObservedObject private var settings = DisplaySettings.shared

    private var calendarRange: UsageFilter.TimeRange {
        switch range {
        case .last90Days, .lastHalfYear, .lastYear: return range
        default: return compact ? .lastHalfYear : .lastYear
        }
    }
    private struct Selection: Equatable {
        let revision: UUID
        let range: UsageFilter.TimeRange
        let scale: ActivityScale
        let day: Date?
    }

    private var selectedCell: ActivityCalendar.Cell? {
        guard let selected, grid.cells.indices.contains(selected) else { return nil }
        return grid.cells[selected]
    }
    private var pitch: CGFloat {
        min(compact ? 15 : 21, width / CGFloat(max(1, grid.columns)))
    }
    private var gap: CGFloat { min(3, max(1, pitch * 0.19)) }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 9) {
            ViewThatFits(in: .horizontal) {
                HStack { title.fixedSize(); Spacer(minLength: 8); modes.fixedSize() }
                VStack(alignment: .leading, spacing: 5) { title; modes }
            }
            if grid.columns > 0 {
                HStack {
                    if scale == .intraday, let window = grid.window {
                        Button { shiftDay(-1) } label: { Image(systemName: "chevron.left") }
                            .accessibilityLabel(L10n.text("前一天"))
                            .disabled(!canShiftDay(-1))
                        Text(HistoryText.stamp(window.start, .date)).monospacedDigit()
                        Button { shiftDay(1) } label: { Image(systemName: "chevron.right") }
                            .accessibilityLabel(L10n.text("后一天"))
                            .disabled(!canShiftDay(1))
                        Spacer()
                        Text(L10n.text("每格 15 分钟"))
                    } else {
                        Text(calendarRange.label + " · " + (scale == .weekly ? L10n.text("每格一周") : L10n.text("每格一天")))
                        Spacer()
                        legend
                    }
                }.font(.caption2).foregroundStyle(settings.historySecondary).buttonStyle(.plain)

                matrix
                detail
                    .frame(maxWidth: .infinity, minHeight: compact ? 26 : 17, alignment: .topLeading)
            } else {
                ProgressView(L10n.text("正在扫描本地会话…")).controlSize(.small)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { if $0 > 0 { width = $0 } }
        .onChange(of: Selection(revision: history.id, range: calendarRange, scale: scale, day: day), initial: true) { old, new in
            grid = ActivityCalendar(history: history, range: calendarRange, scale: scale, day: day)
            if old.range != new.range || old.scale != new.scale || old.day != new.day { selected = nil }
        }
    }

    private var title: some View {
        Text(L10n.text("Token 活动")).font(compact ? .system(size: 12, weight: .semibold) : .headline).foregroundStyle(settings.historyInk)
    }

    private var modes: some View {
        HStack(spacing: 2) {
            ForEach(ActivityScale.allCases) { mode in
                Button {
                    if mode == .intraday { day = nil }
                    scale = mode
                } label: {
                    Text(mode.label).font(.system(size: compact ? 11 : 12, weight: .medium)).fixedSize()
                        .padding(.horizontal, compact ? 6 : 9).padding(.vertical, 4)
                        .background(scale == mode ? accent.opacity(0.19) : .clear, in: Capsule())
                }.buttonStyle(.plain)
                .foregroundStyle(scale == mode ? accent : settings.historySecondary)
                .accessibilityAddTraits(scale == mode ? .isSelected : [])
            }
        }
    }

    private var legend: some View {
        HStack(spacing: 3) {
            Text(L10n.text("少"))
            ForEach(0...4, id: \.self) { level in
                RoundedRectangle(cornerRadius: 1.5).fill(tint(level)).frame(width: 7, height: 7)
            }
            Text(L10n.text("多"))
        }.accessibilityHidden(true)
    }

    private func tint(_ level: Int) -> Color {
        if settings.isGameBoy {
            switch level {
            case 0: return GameBoy.lcdLight.opacity(0.65)
            case 1: return GameBoy.lcdMid.opacity(0.55)
            case 2: return GameBoy.lcdMid
            case 3: return GameBoy.lcdDark
            default: return GameBoy.lcdInk
            }
        }
        if level == 0 { return settings.historySecondary.opacity(0.18) }
        return accent.opacity([0, 0.34, 0.53, 0.75, 1][level])
    }

    private var matrix: some View {
        VStack(alignment: .leading, spacing: 3) {
            Canvas { context, _ in
                for (i, entry) in grid.cells.enumerated() {
                    guard let cell = entry else { continue }
                    let rect = CGRect(x: CGFloat(i / grid.rows) * pitch, y: CGFloat(i % grid.rows) * pitch,
                                      width: pitch - gap, height: pitch - gap)
                    let path = Path(roundedRect: rect.insetBy(dx: 0.4, dy: 0.4), cornerRadius: settings.isGameBoy ? 0 : min(2.4, pitch / 5))
                    if cell.future {
                        context.stroke(path, with: .color(settings.historySecondary.opacity(0.40)), lineWidth: 0.7)
                    } else {
                        context.fill(path, with: .color(tint(grid.level(cell.tally))))
                    }
                    if i == selected { context.stroke(path, with: .color(settings.historyInk), lineWidth: 1.6) }
                }
            }
            .frame(height: CGFloat(grid.rows) * pitch)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let location): selected = index(at: location)
                case .ended: if !gridFocused { selected = nil }
                }
            }
            .onDisappear {
                gridFocused = false
                selected = nil
            }
            .onTapGesture { point in
                selected = index(at: point)
                gridFocused = true
                activateSelection()
            }
            .focusable().focused($gridFocused)
            .focusEffectDisabled()
            .onMoveCommand { direction in
                switch direction {
                case .left: move(-grid.rows)
                case .right: move(grid.rows)
                case .up: move(-1)
                case .down: move(1)
                default: break
                }
            }
            .onKeyPress(.return) { activateSelection(); return .handled }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L10n.text("Token 活动") + " · " + scale.label)
            .accessibilityValue(selectedCell.map(cellText) ?? L10n.text("按方向键查看方格"))
            .accessibilityAdjustableAction { move($0 == .increment ? 1 : -1) }
            .accessibilityAction { activateSelection() }
            .accessibilityIdentifier("tokenActivityGrid")
            Canvas { context, size in
                var rightEdge: CGFloat = -4
                for tick in grid.ticks {
                    let x = CGFloat(tick.column) * pitch
                    let label = scale == .intraday ? HistoryText.stamp(tick.date, .time)
                        : tick.date.formatted(.dateTime.month(.abbreviated).locale(AppLanguage.current.locale))
                    let text = context.resolve(Text(label).font(.system(size: compact ? 9 : 10)).foregroundStyle(settings.historySecondary))
                    let w = text.measure(in: size).width
                    guard x >= rightEdge + 3, x + w <= size.width + 1 else { continue }
                    context.draw(text, at: CGPoint(x: x, y: 0), anchor: .topLeading)
                    rightEdge = x + w
                }
            }.frame(height: compact ? 12 : 14).accessibilityHidden(true)
        }.environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder private var detail: some View {
        if let cell = selectedCell {
            ViewThatFits(in: .horizontal) {
                Text(cellText(cell)).fixedSize()
                VStack(alignment: .leading, spacing: 2) {
                    Text(cellPeriod(cell)).foregroundStyle(settings.historySecondary)
                    Text(cellAmount(cell)).fixedSize(horizontal: false, vertical: true)
                }
            }.font(.caption2).monospacedDigit().foregroundStyle(settings.historyInk)
        } else {
            Text(scale == .intraday ? L10n.text("移动指针查看具体时段")
                 : (scale == .weekly ? L10n.text("移动指针查看该周用量")
                    : (scale == .cumulative ? L10n.text("从范围起点累计，点按日期查看当天") : L10n.text("移到方格查看用量，点按日期查看时段"))))
                .font(.caption2).foregroundStyle(settings.historySecondary)
        }
    }

    private func cellPeriod(_ cell: ActivityCalendar.Cell) -> String {
        switch scale {
        case .intraday: return HistoryText.hourRange(cell.interval)
        case .weekly:
            return HistoryText.stamp(cell.interval.start, .date) + " – " + HistoryText.stamp(max(cell.interval.start, cell.interval.end.addingTimeInterval(-0.001)), .date)
        default: return HistoryText.stamp(cell.interval.start, .date)
        }
    }

    private func cellAmount(_ cell: ActivityCalendar.Cell) -> String {
        if cell.future { return L10n.text("尚未到达") }
        let prefix = scale == .cumulative ? L10n.text("累计") + " " : ""
        let tokens = cell.tally.records > 0 ? prefix + HistoryText.exactTokens(cell.tally) + " · " : ""
        return tokens + HistoryText.cost(cell.tally, settings)
    }

    private func cellText(_ cell: ActivityCalendar.Cell) -> String {
        cellPeriod(cell) + " · " + cellAmount(cell)
    }

    private func index(at p: CGPoint) -> Int? {
        guard pitch > 0, p.x >= 0, p.y >= 0 else { return nil }
        let column = Int(p.x / pitch), row = Int(p.y / pitch)
        guard row < grid.rows, column < grid.columns else { return nil }
        let i = column * grid.rows + row
        return grid.cells[i] == nil ? nil : i
    }

    private func activateSelection() {
        guard scale == .daily || scale == .cumulative, let cell = selectedCell else { return }
        day = cell.interval.start
        scale = .intraday
    }

    private func move(_ delta: Int) {
        guard !grid.cells.isEmpty else { return }
        let first = grid.cells.firstIndex { $0 != nil } ?? 0
        let last = grid.cells.lastIndex { $0 != nil } ?? first
        let i = min(last, max(first, (selected ?? (delta < 0 ? last + 1 : first - 1)) + delta))
        if grid.cells[i] != nil { selected = i }
    }

    private func canShiftDay(_ offset: Int) -> Bool {
        guard let now = history.scannedAt, let current = grid.window?.start,
              let next = Calendar.current.date(byAdding: .day, value: offset, to: current) else { return false }
        let start = UsageAggregator.timeBounds(.lastYear, now: now, cal: .current).0
        return next >= start && next <= now
    }

    private func shiftDay(_ offset: Int) {
        if canShiftDay(offset), let current = grid.window?.start { day = Calendar.current.date(byAdding: .day, value: offset, to: current) }
    }
}
