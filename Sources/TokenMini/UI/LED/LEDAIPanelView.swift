import SwiftUI
import Charts

/// LED 主题·AI 用量页签:24 小时花费 / 本月与预估 / 7 天趋势 / 按模型明细 + 打开监控台
/// 整页统一琥珀色 —— 按 LED 配色规则,金钱/token/用量归琥珀,红只留给系统负载。
struct LEDAIPanelView: View {
    @EnvironmentObject var usage: UsageStore
    @ObservedObject private var settings = DisplaySettings.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            headline
            trendChart
            modelBreakdown
            openDashboardButton
            Text(L10n.text("数据来自 Claude Code 与 Codex CLI 本地会话记录,费用按官方 API 定价估算"))
                .font(.system(size: 8))
                .foregroundStyle(LED.faint)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    // MARK: 24 小时花费大屏(本页主角:全 app 最大的读数)

    private var headline: some View {
        LEDPanel(tint: LED.amber, padding: 14) {
            VStack(spacing: 9) {
                VStack(spacing: 3) {
                    Text(L10n.text("24 小时花费"))
                        .font(LED.display(10, .semibold))
                        .foregroundStyle(LED.dim)
                }
                SevenSegmentText(text: settings.currencyStr(usage.last24Hours.totalCostUSD),
                                 height: 40, color: LED.amber)
                Text(L10n.text("\(settings.tokens(usage.last24Hours.totalTokens)) tok · \(usage.last24Hours.eventCount) 次"))
                    .font(LED.mono(8))
                    .foregroundStyle(LED.dim)
                Divider()
                HStack(spacing: 0) {
                    stat(L10n.text("近 1 小时"), settings.currencyStr(usage.burnRatePerHourUSD))
                    divider
                    stat(L10n.text("本月已用"), settings.currencyStr(usage.thisMonth.totalCostUSD))
                    divider
                    stat(L10n.text("整月预估"), settings.currencyStr(usage.monthProjectionUSD))
                }
            }
            .frame(maxWidth: .infinity)
            // 设置菜单浮在屏角,不参与居中排版(否则大读数会被挤偏)
            .overlay(alignment: .topTrailing) { settingsMenu }
        }
    }

    private var divider: some View {
        Rectangle().fill(LED.amber.opacity(0.18)).frame(width: 1, height: 30)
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
        .foregroundStyle(LED.dim)
    }

    /// 跑道格:英文代号 + 中文小字 + 七段读数
    private func stat(_ cn: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(cn)
                .font(LED.display(8, .medium))
                .foregroundStyle(LED.faint)
            SevenSegmentText(text: value, height: 16, color: LED.amber)
        }
        .frame(maxWidth: .infinity)
    }

    private var trendChart: some View {
        LEDPanel(tint: LED.amber) { CompactUsageHistoryView(accent: LED.amber) }
    }

    // MARK: 按模型

    @ViewBuilder
    private var modelBreakdown: some View {
        let models = usage.thisMonth.topModels.prefix(5)
        if !models.isEmpty {
            LEDPanel(tint: LED.amber) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(L10n.text("本月按模型"))
                            .font(LED.display(9, .medium))
                            .foregroundStyle(LED.faint)
                    }
                    ForEach(Array(models), id: \.key) { name, m in
                        HStack(spacing: 6) {
                            // 系列色只用于区分模型,与琥珀主调无关,故保留发光圆点而非改色
                            let c = SeriesColor.color(for: name)
                            Circle().fill(c)
                                .frame(width: 5, height: 5)
                                .shadow(color: c.opacity(0.8), radius: 3)
                            Text(shortModel(name))
                                .font(LED.mono(9, .medium))
                                .foregroundStyle(LED.text)
                                .lineLimit(1)
                            Spacer()
                            Text(settings.tokens(m.inputTokens + m.outputTokens
                                + m.cacheCreationTokens + m.cacheReadTokens))
                                .font(LED.mono(8))
                                .foregroundStyle(LED.faint)
                                .frame(width: 64, alignment: .trailing)
                            Text(settings.currencyStr(m.costUSD))
                                .font(LED.mono(9, .semibold))
                                .foregroundStyle(LED.amber)
                                .frame(width: 72, alignment: .trailing)
                        }
                        .padding(.vertical, 1)
                        .ledRowHover()
                    }
                }
            }
        }
    }

    // MARK: CTA

    private var openDashboardButton: some View {
        Button {
            AppWindowRouter.open("dashboard")
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "chart.bar.doc.horizontal").font(.system(size: 11, weight: .bold))
                Text(L10n.text("打开监控台"))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
        .buttonStyle(LEDGhostButtonStyle(size: 13, prominent: true))
    }
}
