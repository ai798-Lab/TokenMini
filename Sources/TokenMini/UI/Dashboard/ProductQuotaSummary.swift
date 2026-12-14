import SwiftUI

struct ProductQuotaSummary: View {
    let tools: Set<ToolKind>
    let models: Set<String>
    let modelFiltered: Bool
    @EnvironmentObject private var quota: QuotaStore
    @ObservedObject private var settings = DisplaySettings.shared
    @State private var addingConnection = false

    var body: some View {
        let accounts = quota.productQuotaAccounts(tools: tools, models: models)
        let missing = tools.subtracting(accounts.flatMap(\.products)).sorted { $0.label < $1.label }
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(L10n.text("账户额度"), systemImage: "gauge.with.dots.needle.50percent")
                        .font(.headline).foregroundStyle(settings.historyInk)
                    Spacer()
                    Button(L10n.text("连接产品额度")) { addingConnection = true }
                        .buttonStyle(DashboardToolbarButtonStyle())
                }
                if modelFiltered {
                    Text(L10n.text("账户共享额度只列一次。服务商单列的模型额度带有模型名称。"))
                        .font(.caption).foregroundStyle(settings.historySecondary)
                }
                if accounts.isEmpty {
                    Text(L10n.text("尚无额度读数，可在「工具与模型接入」连接账户或本地快照。"))
                        .font(.callout).foregroundStyle(settings.historySecondary)
                } else {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(accounts) { account in
                                ProductQuotaAccountRow(account: account, now: context.date,
                                                       startExpanded: accounts.count == 1 || !tools.isEmpty)
                            }
                        }
                    }
                    if !missing.isEmpty {
                        Text(L10n.text("尚无额度读数") + " · " + missing.map(\.label).joined(separator: "、"))
                            .font(.caption).foregroundStyle(settings.historySecondary)
                    }
                }
            }
        }
        .accessibilityIdentifier("workbench-product-quotas")
        .sheet(isPresented: $addingConnection) {
            ProductQuotaConnectionsView(initialTool: tools.count == 1 ? tools.first : nil)
        }
    }
}

private struct ProductQuotaAccountRow: View {
    let account: ProductQuotaAccount
    let now: Date
    let startExpanded: Bool
    @State private var expanded = false
    @ObservedObject private var settings = DisplaySettings.shared

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 6) {
                if let value = account.snapshot {
                    if value.available == false {
                        Label(L10n.text("账号当前不可用"), systemImage: "exclamationmark.circle").foregroundStyle(.orange)
                    }
                    ForEach(Array(value.meters.enumerated()), id: \.offset) { _, meter in
                        let expired = value.expired(meter, now: now)
                        let cycleReset = (meter.resetsAt.map { $0 <= now } ?? false) || (meter.periodEnd.map { $0 <= now } ?? false)
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(meter.label)
                                if let ids = meter.modelIDs, !ids.isEmpty {
                                    Text(L10n.text("适用模型") + " · " + ids.joined(separator: "、"))
                                        .font(.caption2).foregroundStyle(settings.historySecondary)
                                }
                                if let end = meter.periodEnd {
                                    let range = meter.periodStart.map { stamp($0) + " – " } ?? ""
                                    Text(L10n.text("账期") + " · " + range + stamp(end))
                                        .font(.caption2).foregroundStyle(settings.historySecondary)
                                }
                                if let reset = meter.resetsAt {
                                    Text(L10n.text("重置时间") + " · " + stamp(reset))
                                        .font(.caption2).foregroundStyle(settings.historySecondary)
                                }
                            }
                            Spacer(minLength: 10)
                            if expired {
                                Text(cycleReset ? L10n.text("周期已重置 · 待同步") : L10n.text("快照待刷新"))
                                    .foregroundStyle(settings.historySecondary)
                            } else if let amount = meter.valueText {
                                Text(account.error == nil ? L10n.text("剩余 \(amount)") : L10n.text("上次剩余 \(amount)"))
                                    .fontWeight(.semibold).monospacedDigit().multilineTextAlignment(.trailing)
                            } else {
                                VStack(alignment: .trailing) {
                                    if let total = meter.total {
                                        Text(L10n.text("总额 \(ProductQuotaMeter.number(total)) \(meter.unit)"))
                                    }
                                    Text(L10n.text("当前余量未知")).foregroundStyle(settings.historySecondary)
                                }
                            }
                        }
                        .padding(.vertical, 3)
                        if !expired, account.error == nil, value.available != false, let ratio = meter.ratioLeft {
                            HStack(spacing: 7) {
                                ProgressView(value: min(1, max(0, ratio)))
                                    .progressViewStyle(.linear).tint(ratio <= 0.15 ? .orange : themeAccent())
                                    .accessibilityLabel(L10n.text("剩余额度"))
                                if ratio <= 0.15 {
                                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                                        .accessibilityLabel(L10n.text("余量较低")).help(L10n.text("余量较低"))
                                }
                            }
                        }
                    }
                    Text(L10n.text("同步于 ") + stamp(value.asOf) + " · " + account.source)
                        .foregroundStyle(settings.historySecondary)
                } else {
                    Text(account.source).foregroundStyle(settings.historySecondary)
                    if let date = account.lastSuccess {
                        Text(L10n.text("同步于 ") + stamp(date)).foregroundStyle(settings.historySecondary)
                    }
                }
                if let error = account.error {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                } else if account.snapshot == nil {
                    Text(L10n.text("等待额度回执")).foregroundStyle(settings.historySecondary)
                }
            }
            .font(.caption)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        } label: {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text(account.productLabel + " · " + account.name).font(.callout.weight(.semibold))
                    Spacer(minLength: 10)
                    if !expanded { Text(summary).font(.caption).foregroundStyle(settings.historySecondary) }
                }
                Text(account.productLabel + " · " + account.name).font(.callout.weight(.semibold))
            }
        }
        .tint(themeAccent())
        .onAppear { expanded = startExpanded }
        .onChange(of: startExpanded) { _, value in expanded = value }
    }

    private var summary: String {
        if account.error != nil { return L10n.text("读取异常 · 当前余量未知") }
        return account.compactText(now: now) ?? L10n.text("等待额度回执")
    }

    private func stamp(_ date: Date) -> String { date.formatted(date: .abbreviated, time: .shortened) }
}
