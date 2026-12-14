import SwiftUI
import AppKit

/// Paper (纸墨 · 极简阅读):
/// Warm archival paper canvas (#F7F6F2), crisp white cards (#FFFFFF),
/// high-contrast charcoal ink (#18181B, >15:1 contrast), botanical teal accent (#0F766E),
/// generous spacing and tabular digits designed for effortless all-day readability.
enum Paper {
    static let bg = Color(red: 247/255, green: 246/255, blue: 242/255)
    static let surface = Color.white
    static let surfaceMuted = Color(red: 239/255, green: 236/255, blue: 229/255)
    static let surfaceHover = Color(red: 251/255, green: 250/255, blue: 247/255)
    static let ink = Color(red: 24/255, green: 24/255, blue: 27/255)
    static let secondary = Color(red: 82/255, green: 82/255, blue: 91/255)
    static let muted = Color(red: 113/255, green: 113/255, blue: 122/255)
    static let line = Color(red: 229/255, green: 225/255, blue: 216/255)
    static let lineSubtle = Color(red: 237/255, green: 234/255, blue: 227/255)

    static let accent = Color(red: 15/255, green: 118/255, blue: 110/255)       // Deep editorial teal
    static let accentSoft = Color(red: 15/255, green: 118/255, blue: 110/255).opacity(0.10)
    static let good = Color(red: 5/255, green: 150/255, blue: 105/255)
    static let warn = Color(red: 217/255, green: 119/255, blue: 6/255)
    static let danger = Color(red: 220/255, green: 38/255, blue: 38/255)
    static let memberBg = Color(red: 254/255, green: 243/255, blue: 199/255)
    static let memberInk = Color(red: 146/255, green: 64/255, blue: 14/255)

    static let contentInset: CGFloat = 14
    static let cardRadius: CGFloat = 11
    static let controlRadius: CGFloat = 7

    static let series: [Color] = [
        Color(red: 15/255, green: 118/255, blue: 110/255),   // Teal
        Color(red: 37/255, green: 99/255, blue: 235/255),    // Cobalt
        Color(red: 217/255, green: 119/255, blue: 6/255),    // Amber
        Color(red: 124/255, green: 58/255, blue: 237/255),   // Violet
        Color(red: 5/255, green: 150/255, blue: 105/255),    // Emerald
        Color(red: 219/255, green: 39/255, blue: 119/255),   // Rose
        Color(red: 2/255, green: 132/255, blue: 199/255),    // Sky
        Color(red: 234/255, green: 88/255, blue: 12/255),    // Terracotta
    ]

    static func quotaColor(_ usedRatio: Double) -> Color {
        if usedRatio >= 0.85 { return danger }
        if usedRatio >= 0.65 { return warn }
        return accent
    }

    static func healthColor(_ level: ComputerHealth.Level) -> Color {
        switch level {
        case .good: return good
        case .warn: return warn
        case .critical: return danger
        }
    }
}

struct PaperSurface: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hover = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Paper.cardRadius, style: .continuous)
        content
            .background(hover ? Paper.surfaceHover : Paper.surface, in: shape)
            .overlay {
                shape.strokeBorder(hover ? Paper.accent.opacity(0.28) : Paper.line, lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .shadow(color: Color.black.opacity(hover ? 0.06 : 0.03), radius: hover ? 8 : 4, y: 1.5)
            .onHover { hover = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hover)
    }
}

struct PaperButtonStyle: ButtonStyle {
    var prominent = false
    var size: CGFloat = 11.5

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Paper.controlRadius, style: .continuous)
        configuration.label
            .font(.system(size: size, weight: prominent ? .semibold : .medium))
            .foregroundStyle(prominent ? Color.white : Paper.ink)
            .padding(.horizontal, 11)
            .frame(minHeight: 28)
            .background(prominent ? Paper.ink : Paper.surface, in: shape)
            .overlay {
                if !prominent {
                    shape.strokeBorder(Paper.line, lineWidth: 1)
                }
            }
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

/// Editorial light popover view designed for maximum clarity and relaxed all-day reading.
struct PaperPopoverView: View {
    @EnvironmentObject private var system: SystemMonitor
    @EnvironmentObject private var usage: UsageStore
    @EnvironmentObject private var quota: QuotaStore
    @EnvironmentObject private var leaderboard: LeaderboardStore
    @ObservedObject private var settings = DisplaySettings.shared
    @State private var page: Page = .overview

    enum Page: String, CaseIterable {
        case overview = "总览"
        case system = "系统"
        case ai = "AI 用量"
        case skills = "Skills"
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Paper.line).frame(height: 1)
            segmentedTabs
                .padding(.horizontal, Paper.contentInset)
                .padding(.top, 10)
                .padding(.bottom, 8)
            UpdateNoticeView()
            ScrollView(.vertical, showsIndicators: true) {
                VStack(spacing: 11) {
                    switch page {
                    case .overview:
                        PaperSimpleHomeView()
                        rankingEntryCard
                    case .system:
                        ClassicSystemPanelView()
                    case .ai:
                        ClassicAIPanelView()
                    case .skills:
                        ClassicSkillsPanelView()
                    }
                }
                .padding(.horizontal, Paper.contentInset)
                .padding(.top, 2)
                .padding(.bottom, 14)
                .frame(maxWidth: .infinity)
            }
            Rectangle().fill(Paper.line).frame(height: 1)
            footer
        }
        .frame(width: 360, height: 630)
        .background(Paper.bg)
        .foregroundStyle(Paper.ink)
        .preferredColorScheme(.light)
        .tint(Paper.accent)
    }

    private var header: some View {
        HStack(spacing: 8) {
            BrandLockup()
                .environment(\.layoutDirection, .leftToRight)
                .foregroundStyle(Paper.ink)
            Spacer(minLength: 0)
            DisplaySettingsMenu()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Paper.surface)
    }

    private var segmentedTabs: some View {
        HStack(spacing: 3) {
            ForEach(Page.allCases, id: \.self) { item in
                let active = page == item
                Button {
                    withAnimation(.easeOut(duration: 0.16)) { page = item }
                } label: {
                    Text(L10n.lookup(item.rawValue))
                        .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                        .foregroundStyle(active ? Paper.ink : Paper.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background {
                            if active {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Paper.surface)
                                    .shadow(color: Color.black.opacity(0.07), radius: 2.5, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Paper.surfaceMuted, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var rankingEntryCard: some View {
        Button {
            AppWindowRouter.open("leaderboard")
        } label: {
            HStack(spacing: 11) {
                if leaderboard.isJoined, let profile = leaderboard.profile {
                    ZopcAvatarView(
                        avatarRef: profile.avatarRef,
                        avatarUrl: profile.avatarUrl,
                        fallbackText: profile.nickname,
                        isMember: profile.isMember,
                        masked: false,
                        size: 32,
                        accent: Paper.accent,
                        border: Paper.line
                    )
                } else {
                    ZStack {
                        Circle().fill(Paper.accentSoft)
                        Circle().strokeBorder(Paper.accent.opacity(0.35), lineWidth: 1)
                        Text(L10n.text("榜"))
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(Paper.accent)
                    }
                    .frame(width: 32, height: 32)
                }
                VStack(alignment: .leading, spacing: 2.5) {
                    Text(leaderboard.isJoined && leaderboard.profile != nil
                         ? L10n.text("消耗排行 · ") + (leaderboard.profile?.nickname ?? "")
                         : L10n.text("消耗排行"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Paper.ink)
                        .lineLimit(1)
                    Text(rankingSubtitle)
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(Paper.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                HStack(spacing: 3) {
                    Text(L10n.text("进入"))
                    Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .semibold))
                }
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Paper.accent)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .modifier(PaperSurface())
        }
        .buttonStyle(PressableButtonStyle())
    }

    private var rankingSubtitle: String {
        if leaderboard.isJoined, let me = leaderboard.me {
            let tRank = me.tokens.rank.map { String(format: "#%02d", $0) } ?? "--"
            let cRank = me.cost.rank.map { String(format: "#%02d", $0) } ?? "--"
            return L10n.text("本周 Token \(tRank) · 消费 \(cRank)")
        }
        return L10n.text("查看你的 Token 消耗排在第几")
    }

    private var footer: some View {
        VStack(spacing: 9) {
            Button {
                AppWindowRouter.open("dashboard")
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "chart.xyaxis.line")
                        .font(.system(size: 12, weight: .semibold))
                    Text(L10n.text("打开完整的中控台"))
                        .font(.system(size: 12.5, weight: .semibold))
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(Color.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 10.5)
                .background(Paper.ink, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(PressableButtonStyle())

            HStack {
                Text(usage.scanning
                     ? L10n.text("正在更新本地数据…")
                     : usage.lastScan.map { L10n.text("更新于 \($0.formatted(date: .omitted, time: .shortened))") }
                       ?? L10n.text("等待本地数据"))
                    .foregroundStyle(Paper.muted)
                Spacer()
                Button(L10n.text("退出")) { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .foregroundStyle(Paper.secondary)
            }
            .font(.system(size: 10.5))
        }
        .padding(.horizontal, Paper.contentInset)
        .padding(.vertical, 11)
        .background(Paper.bg)
    }
}

/// High-readability overview body for Paper theme:
/// 1. Calm editorial Hero Card (Today's Tokens + 24h & Month spend strip)
/// 2. Immediate Codex + Claude Code 5h / Weekly quota progress cards
/// 3. Clean 7-day trend & 6-month activity card
/// 4. Compact 1-line system health pill
struct PaperSimpleHomeView: View {
    @EnvironmentObject private var system: SystemMonitor
    @EnvironmentObject private var usage: UsageStore
    @EnvironmentObject private var quota: QuotaStore
    @ObservedObject private var settings = DisplaySettings.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { ctx in
            let now = ctx.date
            VStack(alignment: .leading, spacing: 11) {
                heroCard
                if !quota.quotas.isEmpty {
                    VStack(spacing: 9) {
                        ForEach(quota.quotas) { q in
                            PaperQuotaCard(quota: q, now: now)
                        }
                    }
                }
                CompactUsageHistoryView(accent: Paper.accent)
                    .padding(13)
                    .modifier(PaperSurface())
                healthCard
            }
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(L10n.text("今日 Token"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Paper.secondary)
                    Spacer()
                    Text(L10n.text("输入 · 输出 · 缓存"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(Paper.muted)
                }
                Text(usage.lastScan == nil ? "—" : settings.tokens(usage.today.totalTokens))
                    .font(.system(size: 32, weight: .bold))
                    .monospacedDigit()
                    .tracking(-0.8)
                    .foregroundStyle(Paper.ink)
                    .contentTransition(.numericText())
            }

            Rectangle().fill(Paper.lineSubtle).frame(height: 1)

            HStack(spacing: 0) {
                spendMetric(
                    title: L10n.text("24 小时估算"),
                    value: settings.currencyStr(usage.last24Hours.totalCostUSD)
                )
                Rectangle().fill(Paper.lineSubtle).frame(width: 1, height: 30)
                spendMetric(
                    title: L10n.text("本月累计"),
                    value: settings.currencyStr(usage.thisMonth.totalCostUSD)
                )
            }
        }
        .padding(14)
        .modifier(PaperSurface())
    }

    private func spendMetric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Paper.muted)
            Text(value)
                .font(.system(size: 16, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Paper.ink)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }

    private var healthCard: some View {
        let h = ComputerHealth.evaluate(system)
        let dotColor = Paper.healthColor(h.level)
        return HStack(spacing: 10) {
            Circle()
                .fill(dotColor)
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 1.5) {
                Text(h.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Paper.ink)
                Text(h.detail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Paper.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            HStack(spacing: 10) {
                miniLoad("CPU", Int((system.cpu.totalUsage * 100).rounded()))
                miniLoad(L10n.text("内存"), Int((system.memory.usageRatio * 100).rounded()))
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .modifier(PaperSurface())
    }

    private func miniLoad(_ label: String, _ pct: Int) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(label).font(.system(size: 9.5)).foregroundStyle(Paper.muted)
            Text("\(pct)%")
                .font(.system(size: 12.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Paper.ink)
        }
    }
}

private struct PaperQuotaCard: View {
    let quota: ToolQuota
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: quota.tool == .claude ? "sparkle" : "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Paper.accent)
                Text(quota.tool.label)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Paper.ink)
                if let plan = quota.plan, !plan.isEmpty {
                    Text(plan.uppercased())
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Paper.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Paper.accentSoft, in: Capsule())
                }
                Spacer()
                if !quota.authoritative {
                    Text(L10n.text("估算"))
                        .font(.system(size: 10))
                        .foregroundStyle(Paper.muted)
                }
            }

            VStack(alignment: .leading, spacing: 9) {
                ForEach(quota.windows) { w in
                    PaperQuotaRow(window: w, now: now)
                }
            }
        }
        .padding(13)
        .modifier(PaperSurface())
    }
}

private struct PaperQuotaRow: View {
    let window: QuotaWindow
    let now: Date

    private var ratio: Double {
        window.hasReset(now: now) ? 0 : min(1, max(0, window.effectiveUsed(now: now) / 100))
    }

    private var fillColor: Color {
        window.hasReset(now: now) ? Paper.good : Paper.quotaColor(ratio)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(window.kind.label)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Paper.secondary)
                Spacer()
                Text(window.hasReset(now: now)
                     ? L10n.text("满额可用")
                     : L10n.text("已用 \(Int(window.usedPercent.rounded()))%"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(fillColor)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Paper.surfaceMuted)
                    Capsule()
                        .fill(fillColor)
                        .frame(width: max(ratio > 0 ? 4 : 0, geo.size.width * ratio))
                }
            }
            .frame(height: 6)

            HStack(spacing: 4) {
                Image(systemName: "clock")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Paper.muted)
                Text(window.hasReset(now: now)
                     ? L10n.text("已重置，随时可用")
                     : L10n.text("还能用 \(QuotaFormat.duration(window.remaining(now: now))) · \(QuotaFormat.resetClock(window.resetsAt)) 重置"))
                    .font(.system(size: 10.5))
                    .monospacedDigit()
                    .foregroundStyle(Paper.muted)
            }
        }
    }
}
