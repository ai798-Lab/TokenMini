import Charts
import SwiftUI

struct WorkbenchTrend: View {
    let axis: WorkbenchAxis
    @EnvironmentObject private var usage: UsageStore
    @ObservedObject private var settings = DisplaySettings.shared
    @State private var showCost = false
    @State private var selection: String?

    private struct Bar: Identifiable {
        let bucket: String
        let series: String
        let value: Double
        var id: String { bucket + "\u{1f}" + series }
    }

    private struct Plot {
        var bars: [Bar] = []
        var series: [String] = []
        var labels: [String: String] = [:]
    }

    private func makePlot(_ points: [TrendPoint]) -> Plot {
        let totals = usage.dashboard.workbench
        let ranked: [(id: String, label: String, value: Double)]
        if axis == .product {
            ranked = totals.products.map { ($0.key.rawValue, $0.key.label, showCost ? $0.value.costUSD : Double($0.value.tokens)) }
        } else {
            ranked = totals.models.map { ($0.key, UsageWorkbenchView.modelName($0.key), showCost ? $0.value.costUSD : Double($0.value.tokens)) }
        }
        let leaders = ranked.sorted { $0.value == $1.value ? $0.id < $1.id : $0.value > $1.value }.prefix(5)
        var plot = Plot()
        plot.series = leaders.map(\.id)
        plot.labels = Dictionary(uniqueKeysWithValues: leaders.map { ($0.id, $0.label) })
        let remainder = "\u{0}other"
        if ranked.count > leaders.count {
            plot.series.append(remainder)
            plot.labels[remainder] = L10n.text("其余")
        }
        let main = Set(leaders.map(\.id))
        for point in points {
            let values: [(String, UsageTally)] = axis == .product
                ? point.productUsage.map { ($0.key.rawValue, $0.value) }
                : point.modelUsage.map { ($0.key, $0.value) }
            var sums: [String: Double] = [:]
            for (id, amount) in values {
                let value = showCost ? amount.costUSD * currencyScale : Double(amount.tokens)
                sums[main.contains(id) ? id : remainder, default: 0] += value
            }
            for id in plot.series {
                if let value = sums[id], value > 0 {
                    plot.bars.append(Bar(bucket: point.label, series: id, value: value))
                }
            }
        }
        return plot
    }

    var body: some View {
        let points = usage.dashboard.trend
        let plot = makePlot(points)
        let zeros = points.filter {
            let value = $0.totals
            return showCost ? value.records > value.unpriced && value.costUSD == 0 : value.tokenRecords > 0 && value.tokens == 0
        }
        let axisLayout = TrendAxisLayout(points: points, hourly: points.first?.unit == .hour)
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: axis == .product ? L10n.text("产品消耗趋势") : L10n.text("模型消耗趋势"),
                              icon: "chart.bar.xaxis", trailing: AnyView(
                                ThemedSegmented(items: [(false, "Token"), (true, L10n.text("费用"))], selection: $showCost)))
                if plot.bars.isEmpty && zeros.isEmpty {
                    Text(showCost && usage.dashboard.workbench.total.unpriced > 0
                         ? L10n.text("当前范围没有可绘制的已知费用")
                         : L10n.text("当前范围没有可绘制的消耗"))
                        .font(.caption).foregroundStyle(settings.historySecondary).frame(maxWidth: .infinity, minHeight: 65)
                } else {
                    GeometryReader { proxy in
                        Chart {
                            ForEach(plot.bars) { bar in
                                BarMark(x: .value(L10n.text("时间"), bar.bucket),
                                        y: .value(showCost ? L10n.text("费用") : "Token", bar.value), width: .ratio(0.72))
                                    .foregroundStyle(SeriesColor.color(for: bar.series))
                                    .accessibilityLabel(bar.bucket + " · " + (plot.labels[bar.series] ?? bar.series))
                                    .accessibilityValue(formatted(bar.value))
                            }
                            ForEach(zeros) { point in
                                PointMark(x: .value(L10n.text("时间"), point.label), y: .value(showCost ? L10n.text("费用") : "Token", 0))
                                    .symbolSize(24).foregroundStyle(settings.historySecondary)
                                    .accessibilityLabel(point.label).accessibilityValue(formatted(0))
                            }
                        }
                        .chartXScale(domain: points.map(\.label))
                        .chartXAxis {
                            AxisMarks(values: axisLayout.ticks(plotWidth: Double(proxy.size.width))) { value in
                                if let label = value.as(String.self) {
                                    AxisValueLabel { Text(axisLayout.shortLabel(for: label)).font(.caption2) }
                                }
                            }
                        }
                        .chartYAxis {
                            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                                AxisGridLine()
                                AxisValueLabel {
                                    if let number = value.as(Double.self) { Text(formatted(number)).font(.caption2) }
                                }
                            }
                        }
                        .chartXSelection(value: $selection)
                        .transaction { $0.animation = nil }
                    }.frame(height: 140)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) { legend(plot) }
                        FilterChipsLayout { legend(plot) }
                    }
                    if let selected = points.first(where: { $0.label == selection }) {
                        Text(selected.label + " · " + (showCost ? HistoryText.cost(selected.totals, settings) : HistoryText.exactTokens(selected.totals)))
                            .font(.caption).foregroundStyle(settings.historyInk)
                    }
                }
                if showCost {
                    Text(L10n.text("仅汇总有金额的记录，含实付、来源报告和估算。"))
                        .font(.caption).foregroundStyle(settings.historySecondary)
                }
            }
        }
        .onChange(of: usage.filter) { _, _ in selection = nil }
        .onChange(of: axis) { _, _ in selection = nil }
    }

    @ViewBuilder private func legend(_ plot: Plot) -> some View {
        ForEach(plot.series, id: \.self) { key in
            HStack(spacing: 4) {
                Circle().fill(SeriesColor.color(for: key)).frame(width: 7, height: 7)
                Text(plot.labels[key] ?? key).lineLimit(1)
            }.font(.caption2).foregroundStyle(settings.historySecondary)
        }
    }

    private func formatted(_ value: Double) -> String {
        showCost ? settings.currencyCompact(value / currencyScale) : settings.tokens(Int(min(max(0, value), Double(Int.max).nextDown)))
    }

    private var currencyScale: Double { settings.currency == .cny ? max(0.000001, settings.usdToCny) : 1 }
}
