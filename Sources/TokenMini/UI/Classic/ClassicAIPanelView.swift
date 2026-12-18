import SwiftUI
import Charts

/// 经典主题·AI 用量页签:24 小时花费 / 本月与预估 / 7 天趋势 / 按模型明细 + 打开监控台
struct ClassicAIPanelView: View {
    @EnvironmentObject var usage: UsageStore
    @ObservedObject private var settings = DisplaySettings.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headline
            statsRow
            trendChart
            modelBreakdown
            openDashboardButton
            Text(L10n.text("数据来自 Claude Code 与 Codex CLI 本地会话记录,费用按官方 API 定价估算"))
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var openDashboardButton: some View {
        Button {
            AppWindowRouter.open("dashboard")
        } label: {
            Label(L10n.text("打开监控台"), systemImage: "chart.bar.doc.horizontal")
                .frame(maxWidth: .infinity)
        }
        .controlSize(.large)
        .buttonStyle(.borderedProminent)
    }

    // MARK: 24 小时

    private var headline: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(L10n.text("24 小时花费"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                settingsMenu
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(settings.currencyStr(usage.last24Hours.totalCostUSD))
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                    .animation(.spring(duration: 0.4), value: usage.last24Hours.totalCostUSD)
                Text(L10n.text("\(settings.tokens(usage.last24Hours.totalTokens)) tokens · \(usage.last24Hours.eventCount) 次调用"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // 计量单位 / 货币 设置(齿轮菜单)
    private var settingsMenu: some View {
        Menu {
            Picker(L10n.text("Token 单位"), selection: $settings.tokenUnit) {
                ForEach(TokenUnitMode.allCases) { Text($0.label).tag($0) }
            }
            Picker(L10n.text("货币"), selection: $settings.currency) {
                ForEach(CurrencyMode.allCases) { Text($0.label).tag($0) }
            }
            if settings.currency == .cny {
                Divider()
                Text(L10n.text("汇率 1 USD = \(String(format: "%.2f", settings.usdToCny)) CNY"))
                Button(L10n.text("汇率 7.0")) { settings.usdToCny = 7.0 }
                Button(L10n.text("汇率 7.2")) { settings.usdToCny = 7.2 }
                Button(L10n.text("汇率 7.4")) { settings.usdToCny = 7.4 }
            }
        } label: {
            Image(systemName: "slider.horizontal.3").font(.caption)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .foregroundStyle(.secondary)
    }

    private var statsRow: some View {
        HStack(spacing: 0) {
            stat(L10n.text("近 1 小时"), settings.currencyStr(usage.burnRatePerHourUSD))
            Divider().frame(height: 24)
            stat(L10n.text("本月已用"), settings.currencyStr(usage.thisMonth.totalCostUSD))
            Divider().frame(height: 24)
            stat(L10n.text("整月预估"), settings.currencyStr(usage.monthProjectionUSD))
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.system(.callout, design: AppLanguage.monospacedDesign).weight(.semibold))
        }
        .frame(maxWidth: .infinity)
    }

    private var trendChart: some View {
        CompactUsageHistoryView(accent: chartAccent)
    }

    private var chartAccent: Color {
        switch settings.theme {
        case .gameboy: return GameBoy.lcdInk
        case .walkman: return Walkman.orange
        case .popart: return PopArt.vermilion
        case .klein: return Klein.ice
        case .prism: return Prism.mint
        case .hud: return HUD.cyan
        case .led: return LED.amber
        case .classic: return .blue
        }
    }

    // MARK: 按模型

    @ViewBuilder
    private var modelBreakdown: some View {
        let models = usage.thisMonth.topModels.prefix(5)
        if !models.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                Text(L10n.text("本月按模型"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                ForEach(Array(models), id: \.key) { name, m in
                    HStack {
                        Text(shortModel(name)).font(.caption).lineLimit(1)
                        Spacer()
                        Text(settings.tokens(m.inputTokens + m.outputTokens
                            + m.cacheCreationTokens + m.cacheReadTokens))
                            .font(.system(.caption2, design: AppLanguage.monospacedDesign))
                            .foregroundStyle(.tertiary)
                            .frame(width: 64, alignment: .trailing)
                        Text(settings.currencyStr(m.costUSD))
                            .font(.system(.caption, design: AppLanguage.monospacedDesign))
                            .foregroundStyle(.secondary)
                            .frame(width: 72, alignment: .trailing)
                    }
                }
            }
        }
    }
}
