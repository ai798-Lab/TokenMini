import SwiftUI
import Charts

/// AI 用量页签(弹窗一瞥):24 小时花费 / 本月与预估 / 7 天趋势 / 按模型明细 + 打开监控台
struct HUDAIPanelView: View {
    /// The Prism shell already owns appearance settings and dashboard navigation.
    var showsStandaloneControls = true
    @EnvironmentObject var usage: UsageStore
    @ObservedObject private var settings = DisplaySettings.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            headline
            trendChart
            modelBreakdown
            if showsStandaloneControls { openDashboardButton }
            Text(L10n.text("数据来自 Claude Code 与 Codex CLI 本地会话记录,费用按官方 API 定价估算"))
                .font(.system(size: 8.5))
                .foregroundStyle(HUD.faint)
        }
        .padding(.horizontal, settings.isPrism ? Prism.contentInset : 12)
        .padding(.vertical, 6)
    }

    private var openDashboardButton: some View {
        Button {
            AppWindowRouter.open("dashboard")
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "chart.bar.doc.horizontal").font(.system(size: 10))
                Text(L10n.text("打开监控台"))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 3)
        }
        .buttonStyle(HUDButtonStyle(filled: true, size: 11))
    }

    // MARK: 24 小时(大读数 + 三格跑道)

    private var headline: some View {
        HUDPanel(padding: 10) {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: L10n.text("24 小时花费"),
                                 trailing: showsStandaloneControls ? AnyView(settingsMenu) : nil)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(settings.currencyStr(usage.last24Hours.totalCostUSD))
                        .font(HUD.mono(26, .bold))
                        .foregroundStyle(HUD.cyan)
                        .shadow(color: HUD.cyan.opacity(0.35), radius: 8)
                        .contentTransition(.numericText())
                        .animation(.spring(duration: 0.4), value: usage.last24Hours.totalCostUSD)
                    Text(L10n.text("\(settings.tokens(usage.last24Hours.totalTokens)) tok · \(usage.last24Hours.eventCount) 次"))
                        .font(HUD.mono(8))
                        .foregroundStyle(HUD.dim)
                }
                Divider()
                HStack(spacing: 0) {
                    stat(L10n.text("近 1 小时"), settings.currencyStr(usage.burnRatePerHourUSD))
                    Rectangle().fill(HUD.gridline).frame(width: 1, height: 24)
                    stat(L10n.text("本月已用"), settings.currencyStr(usage.thisMonth.totalCostUSD))
                    Rectangle().fill(HUD.gridline).frame(width: 1, height: 24)
                    stat(L10n.text("整月预估"), settings.currencyStr(usage.monthProjectionUSD))
                }
            }
        }
    }

    // 计量单位 / 货币 设置(齿轮菜单)
    @ViewBuilder private var settingsMenu: some View {
        if settings.isPrism { DisplaySettingsMenu() } else { nativeSettingsMenu }
    }

    private var nativeSettingsMenu: some View {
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
        .foregroundStyle(HUD.dim)
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 3) {
                Text(title).font(.system(size: 8)).foregroundStyle(HUD.dim)
            }
            Text(value).font(HUD.mono(12, .semibold)).foregroundStyle(HUD.text)
        }
        .frame(maxWidth: .infinity)
    }

    private var trendChart: some View {
        HUDPanel(padding: 10, accent: HUD.violet) { CompactUsageHistoryView(accent: HUD.cyan) }
    }

    // MARK: 按模型

    @ViewBuilder
    private var modelBreakdown: some View {
        let models = usage.thisMonth.topModels.prefix(5)
        if !models.isEmpty {
            HUDPanel(padding: 10, accent: HUD.mint) {
                VStack(alignment: .leading, spacing: 4) {
                    SectionHeader(title: L10n.text("本月按模型"))
                    ForEach(Array(models), id: \.key) { name, m in
                        HStack {
                            Rectangle().fill(SeriesColor.color(for: name))
                                .frame(width: 5, height: 5)
                            Text(shortModel(name))
                                .font(.system(size: 10)).foregroundStyle(HUD.text).lineLimit(1)
                            Spacer()
                            Text(settings.tokens(m.inputTokens + m.outputTokens
                                + m.cacheCreationTokens + m.cacheReadTokens))
                                .font(HUD.mono(8))
                                .foregroundStyle(HUD.faint)
                                .frame(width: 64, alignment: .trailing)
                            Text(settings.currencyStr(m.costUSD))
                                .font(HUD.mono(9, .medium))
                                .foregroundStyle(HUD.dim)
                                .frame(width: 72, alignment: .trailing)
                        }
                        .padding(.vertical, 1)
                        .hudRowHover()
                    }
                }
            }
        }
    }

    // MARK: 工具

    private func shortModel(_ name: String) -> String {
        name.replacingOccurrences(of: "claude-", with: "")
            .replacingOccurrences(of: "-20[0-9]{6}$", with: "", options: .regularExpression)
    }
}
