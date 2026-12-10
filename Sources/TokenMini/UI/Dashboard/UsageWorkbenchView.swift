import SwiftUI

enum WorkbenchAxis: String { case product, model }

struct UsageWorkbenchView: View {
    @EnvironmentObject private var usage: UsageStore
    @EnvironmentObject private var quota: QuotaStore
    @ObservedObject private var settings = DisplaySettings.shared
    @ObservedObject private var pins = ProductPins.shared
    @State private var axis = WorkbenchAxis.product
    @State private var showDirectory = false
    @State private var editingProduct: ToolKind?
    @State private var expanded = false

    private var breakdown: WorkbenchBreakdown { usage.dashboard.workbench }
    private var hasModelOrProject: Bool { !usage.filter.models.isEmpty || !usage.filter.projects.isEmpty || usage.filter.session != nil }
    private var quotaModels: [String: Set<ToolKind>] {
        guard usage.filter.projects.isEmpty, usage.filter.session == nil else { return [:] }
        return quota.modelQuotaProducts(tools: usage.filter.tools)
    }
    private var quotaNeedsUsage: Bool { hasModelOrProject || (axis == .model && usage.filter.tools.isEmpty) }
    private var quotaScope: Set<ToolKind> {
        if quotaNeedsUsage {
            var tools = Set(breakdown.products.keys)
            for (model, products) in quotaModels where usage.filter.models.isEmpty || usage.filter.models.contains(model) {
                tools.formUnion(products)
            }
            return tools
        }
        return usage.filter.tools
    }
    private var products: [ToolKind] {
        var candidates = Set(breakdown.products.keys)
        if !usage.filter.tools.isEmpty {
            candidates = usage.filter.tools
        } else if !usage.filter.models.isEmpty {
            candidates.formUnion(quotaScope)
        } else if !hasModelOrProject {
            candidates.formUnion(usage.sourceStatuses.filter { $0.count > 0 }.map(\.tool))
            candidates.formUnion(quota.connectedProductTools)
            candidates.formUnion(pins.tools)
        }
        return candidates.sorted {
            let left = breakdown.products[$0]?.tokens ?? 0, right = breakdown.products[$1]?.tokens ?? 0
            return left == right ? $0.label.localizedStandardCompare($1.label) == .orderedAscending : left > right
        }
    }
    private var models: [String] {
        let connected = usage.filter.models.isEmpty ? Set(quotaModels.keys) : usage.filter.models
        return Set(breakdown.models.keys).union(connected).sorted {
            let left = breakdown.models[$0]?.tokens ?? 0, right = breakdown.models[$1]?.tokens ?? 0
            return left == right ? $0 < $1 : left > right
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                Text(L10n.text("用量工作台")).font(.system(size: 25, weight: .bold)).foregroundStyle(settings.historyInk)
                Spacer()
                Button { showDirectory = true } label: {
                    Label(L10n.text("全部产品"), systemImage: "square.grid.2x2")
                }.buttonStyle(DashboardToolbarButtonStyle())
            }
            OverviewCards()
            HStack {
                ThemedSegmented(items: [(.product, L10n.text("按产品")), (.model, L10n.text("按模型"))],
                                selection: $axis, size: 12, level: .primary).fixedSize()
                if usage.filter.tools.count == 1, let tool = usage.filter.tools.first {
                    Button {
                        editingProduct = tool
                    } label: {
                        Label(tool.product.access.label, systemImage: "link")
                    }.buttonStyle(DashboardToolbarButtonStyle())
                }
                Spacer()
                if let scan = usage.lastScan {
                    Text(L10n.text("更新于 ") + HistoryText.stamp(scan, .time))
                        .font(.caption).foregroundStyle(settings.historySecondary)
                }
            }
            if usage.isReaggregating {
                ProgressView(L10n.text("正在按所选条件计算…")).frame(maxWidth: .infinity, minHeight: 88)
            } else {
                rows
                if !quotaNeedsUsage || !quotaScope.isEmpty {
                    ProductQuotaSummary(tools: quotaScope, models: usage.filter.models,
                                        modelFiltered: axis == .model || !usage.filter.models.isEmpty)
                } else {
                    Text(L10n.text("当前筛选没有可关联的产品额度")).font(.caption).foregroundStyle(settings.historySecondary)
                }
                WorkbenchTrend(axis: axis)
            }
        }
        .sheet(isPresented: $showDirectory) {
            ProductDirectoryView { product in
                axis = .product
                usage.filter = UsageFilter(time: usage.filter.time, tools: [product])
                showDirectory = false
            }
        }
        .sheet(item: $editingProduct) { tool in UsageSourcesView(initialTool: tool) }
        .onChange(of: axis) { _, _ in expanded = false }
        .onChange(of: usage.filter) { _, _ in expanded = false }
    }

    @ViewBuilder private var rows: some View {
        let count = axis == .product ? products.count : models.count
        if count == 0 {
            GlassCard {
                Text(axis == .product ? L10n.text("当前范围内没有产品用量，可从全部产品添加。") : L10n.text("当前范围内没有模型用量记录"))
                    .font(.callout).foregroundStyle(settings.historySecondary)
            }
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 215), spacing: 10)], alignment: .leading, spacing: 10) {
                if axis == .product {
                    ForEach(products.prefix(expanded ? count : 6), id: \.self) { tool in
                        let amount = breakdown.products[tool]
                        let hasSource = usage.sourceStatuses.contains { $0.tool == tool && $0.count > 0 }
                        let nativeQuota = quota.compactQuotaText(for: tool, now: Date(), models: usage.filter.models)
                        workbenchCard(name: tool.label, key: tool.rawValue, icon: "app", amount: amount,
                                      selected: usage.filter.tools.contains(tool),
                                      note: nativeQuota ?? L10n.text("额度未提供"),
                                      noData: hasSource ? L10n.text("本期无记录") : L10n.text("尚无已接入的用量")) {
                            if usage.filter.tools == [tool] { usage.filter.tools = [] }
                            else { usage.filter.tools = [tool]; axis = .model }
                        }
                    }
                } else {
                    ForEach(models.prefix(expanded ? count : 6), id: \.self) { model in
                        let tools = Set(breakdown.pairs.keys.filter { $0.model == model }.map(\.product))
                            .union(quotaModels[model] ?? []).map(\.label).sorted()
                        workbenchCard(name: Self.modelName(model), key: model, icon: "cpu", amount: breakdown.models[model],
                                      selected: usage.filter.models.contains(model), note: tools.joined(separator: " · "),
                                      noData: L10n.text("本期无记录")) {
                            if usage.filter.models == [model] { usage.filter.models = [] }
                            else { usage.filter.models = [model]; axis = .product }
                        }
                    }
                }
            }
            if count > 6 {
                Button(expanded ? L10n.text("收起") : L10n.text("显示全部 \(count) 项")) { expanded.toggle() }
                    .buttonStyle(.link)
            }
        }
    }

    private func workbenchCard(name: String, key: String, icon: String, amount: WorkbenchAmount?,
                               selected: Bool, note: String, noData: String, action: @escaping () -> Void) -> some View {
        let accent = SeriesColor.color(for: key)
        return Button(action: action) {
            GlassCard(padding: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 7) {
                        Image(systemName: icon).foregroundStyle(accent)
                        Text(name).font(.headline).lineLimit(2).foregroundStyle(settings.historyInk)
                        Spacer(minLength: 0)
                        Image(systemName: selected ? "checkmark.circle.fill" : "chevron.right")
                            .font(.caption).foregroundStyle(selected ? accent : settings.historySecondary)
                    }
                    if let amount {
                        Text(amount.tokenRecords > 0 ? settings.tokens(amount.tokens) + " Token" : L10n.text("Token 未提供"))
                            .font(.system(size: 21, weight: .semibold)).monospacedDigit().foregroundStyle(settings.historyInk)
                            .lineLimit(1).minimumScaleFactor(0.65)
                            .help(L10n.text("\(amount.tokenRecords.formatted()) / \(amount.records.formatted()) 条记录提供 Token"))
                        Text(L10n.text("\(amount.records.formatted()) 条用量记录") + " · " + costLabel(amount))
                            .font(.caption).foregroundStyle(settings.historySecondary).lineLimit(2)
                    } else {
                        Text(noData).font(.callout).foregroundStyle(settings.historySecondary)
                    }
                    if !note.isEmpty {
                        Text(note).font(.caption).foregroundStyle(settings.historySecondary)
                            .lineLimit(2).help(note)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 89, alignment: .topLeading)
            }
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("workbench-" + axis.rawValue + "-" + key)
    }

    private func costLabel(_ amount: WorkbenchAmount) -> String {
        var parts: [String] = []
        if amount.billedRecords > 0 { parts.append(L10n.text("实付 \(settings.currencyStr(amount.billedUSD))")) }
        if amount.reportedRecords > 0 { parts.append(L10n.text("来源报告 \(settings.currencyStr(amount.reportedUSD))")) }
        if amount.estimatedRecords > 0 { parts.append(L10n.text("估算 \(settings.currencyStr(amount.estimatedUSD))")) }
        if amount.unpriced > 0 { parts.append(L10n.text("费用待定")) }
        return parts.joined(separator: " · ")
    }

    static func modelName(_ value: String) -> String { value == "unknown" ? L10n.text("未披露模型") : value }
}
