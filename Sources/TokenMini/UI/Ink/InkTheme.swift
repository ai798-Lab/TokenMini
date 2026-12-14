import SwiftUI
import AppKit

/// Ink (墨迹 · 宣纸朱印):
/// Warm archival rice-paper canvas (#EFE9DC), layered light-paper cards (#F8F4EA),
/// deep Hui-ink serif numerals (#1C1917, >13:1 contrast), vermilion seal accents (#B83B28),
/// and pine-soot teal data scales (#2F5D50). Calm, editorial, unmistakably distinct,
/// treating every token as a stroke of thought left on paper.
enum Ink {
    static let bg = Color(red: 239/255, green: 233/255, blue: 220/255)          // 古宣纸底
    static let headerBg = Color(red: 245/255, green: 240/255, blue: 228/255)    // 页眉浅宣
    static let surface = Color(red: 248/255, green: 244/255, blue: 234/255)     // 卡片宣面
    static let surfaceHi = Color(red: 252/255, green: 249/255, blue: 242/255)   // 悬停提亮
    static let well = Color(red: 229/255, green: 221/255, blue: 208/255)        // 凹槽 / 轨道
    static let ink = Color(red: 28/255, green: 25/255, blue: 23/255)            // 浓徽墨
    static let secondary = Color(red: 92/255, green: 85/255, blue: 76/255)      // 烟墨次字
    static let muted = Color(red: 125/255, green: 116/255, blue: 104/255)       // 淡墨注脚
    static let line = Color(red: 215/255, green: 206/255, blue: 191/255)        // 书页栏线
    static let lineSoft = Color(red: 228/255, green: 221/255, blue: 208/255)    // 细分隔线

    static let cinnabar = Color(red: 184/255, green: 59/255, blue: 40/255)      // 朱砂印泥
    static let cinnabarSoft = Color(red: 184/255, green: 59/255, blue: 40/255).opacity(0.10)
    static let pine = Color(red: 47/255, green: 93/255, blue: 80/255)           // 松烟黛青
    static let pineSoft = Color(red: 47/255, green: 93/255, blue: 80/255).opacity(0.11)
    static let ochre = Color(red: 180/255, green: 83/255, blue: 9/255)          // 赭石暖金
    static let ochreSoft = Color(red: 180/255, green: 83/255, blue: 9/255).opacity(0.12)

    static let contentInset: CGFloat = 14
    static let cardRadius: CGFloat = 8
    static let controlRadius: CGFloat = 6

    /// 中国传统矿物颜料色板：松烟青、朱砂、靛墨、赭石、茶褐、花青、绛紫、竹青
    static let series: [Color] = [
        Color(red: 47/255, green: 93/255, blue: 80/255),    // 松烟青
        Color(red: 184/255, green: 59/255, blue: 40/255),   // 朱砂
        Color(red: 55/255, green: 65/255, blue: 81/255),    // 靛墨
        Color(red: 180/255, green: 83/255, blue: 9/255),    // 赭石
        Color(red: 30/255, green: 78/255, blue: 104/255),   // 花青
        Color(red: 109/255, green: 76/255, blue: 65/255),   // 茶褐
        Color(red: 124/255, green: 82/255, blue: 112/255),  // 绛紫
        Color(red: 92/255, green: 107/255, blue: 60/255),   // 竹青
    ]

    static func serifNum(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    static func quotaColor(_ usedRatio: Double) -> Color {
        if usedRatio >= 0.85 { return cinnabar }
        if usedRatio >= 0.65 { return ochre }
        return pine
    }

    static func healthColor(_ level: ComputerHealth.Level) -> Color {
        switch level {
        case .good: return pine
        case .warn: return ochre
        case .critical: return cinnabar
        }
    }

    /// 随今日消耗与时段自然流转的极短哲思签
    static func epigram(todayTokens: Int, now: Date) -> String {
        let hour = Calendar.current.component(.hour, from: now)
        if todayTokens >= 100_000_000 {
            return L10n.text("亿言成川，静观其流")
        }
        if todayTokens >= 30_000_000 {
            return L10n.text("思如泉涌，今日墨浓")
        }
        if hour >= 22 || hour < 5 {
            return L10n.text("夜深灯明，与机对谈")
        }
        if todayTokens == 0 {
            return L10n.text("素纸未落，万象待启")
        }
        if hour < 10 {
            return L10n.text("晨起研墨，思路初开")
        }
        return L10n.text("落笔有声，字字皆刻")
    }
}

/// 精致朱砂小印章（用于页眉、排行入口等核心锚点）
struct InkSeal: View {
    let character: String
    var size: CGFloat = 20

    var body: some View {
        let radius = max(3, size * 0.18)
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Ink.cinnabar)
            RoundedRectangle(cornerRadius: max(2, radius - 1.5), style: .continuous)
                .strokeBorder(Ink.surface.opacity(0.42), lineWidth: 0.75)
                .padding(2)
            Text(character)
                .font(.system(size: size * 0.54, weight: .bold, design: .serif))
                .foregroundStyle(Ink.surface)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct InkSurface: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hover = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Ink.cardRadius, style: .continuous)
        content
            .background(hover ? Ink.surfaceHi : Ink.surface, in: shape)
            .overlay {
                shape.strokeBorder(hover ? Ink.pine.opacity(0.45) : Ink.line, lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .shadow(color: Ink.ink.opacity(hover ? 0.06 : 0.025), radius: hover ? 7 : 3, y: 1.5)
            .onHover { hover = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: hover)
    }
}

struct InkButtonStyle: ButtonStyle {
    var prominent = false
    var size: CGFloat = 11.5

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Ink.controlRadius, style: .continuous)
        configuration.label
            .font(.system(size: size, weight: prominent ? .semibold : .medium))
            .foregroundStyle(prominent ? Ink.surface : Ink.ink)
            .padding(.horizontal, 11)
            .frame(minHeight: 28)
            .background(prominent ? Ink.ink : Ink.surface, in: shape)
            .overlay {
                if !prominent {
                    shape.strokeBorder(Ink.line, lineWidth: 1)
                }
            }
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

/// 墨迹 · 宣纸朱印主浮窗：温润古宣、徽墨衬线大数、朱砂印记与极简书页秩序。
struct InkPopoverView: View {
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
            ZStack(alignment: .leading) {
                Rectangle().fill(Ink.line).frame(height: 1)
                Rectangle().fill(Ink.cinnabar).frame(width: 56, height: 1.5)
            }
            segmentedTabs
                .padding(.horizontal, Ink.contentInset)
                .padding(.top, 10)
                .padding(.bottom, 8)
            UpdateNoticeView()
            ScrollView(.vertical, showsIndicators: true) {
                VStack(spacing: 11) {
                    switch page {
                    case .overview:
                        InkSimpleHomeView()
                        rankingEntryCard
                    case .system:
                        ClassicSystemPanelView()
                    case .ai:
                        ClassicAIPanelView()
                    case .skills:
                        ClassicSkillsPanelView()
                    }
                }
                .padding(.horizontal, Ink.contentInset)
                .padding(.top, 2)
                .padding(.bottom, 14)
                .frame(maxWidth: .infinity)
            }
            Rectangle().fill(Ink.line).frame(height: 1)
            footer
        }
        .frame(width: 360, height: 636)
        .background(Ink.bg)
        .foregroundStyle(Ink.ink)
        .preferredColorScheme(.light)
        .tint(Ink.pine)
    }

    private var header: some View {
        HStack(spacing: 8) {
            BrandLockup()
                .environment(\.layoutDirection, .leftToRight)
                .foregroundStyle(Ink.ink)
            InkSeal(character: L10n.text("墨"), size: 18)
            Spacer(minLength: 0)
            DisplaySettingsMenu()
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 10)
        .background(Ink.headerBg)
    }

    private var segmentedTabs: some View {
        HStack(spacing: 3) {
            ForEach(Page.allCases, id: \.self) { item in
                let active = page == item
                Button {
                    withAnimation(.easeOut(duration: 0.16)) { page = item }
                } label: {
                    VStack(spacing: 2) {
                        Text(L10n.lookup(item.rawValue))
                            .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? Ink.ink : Ink.secondary)
                        Capsule()
                            .fill(active ? Ink.cinnabar : Color.clear)
                            .frame(width: 14, height: 2)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .background {
                        if active {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Ink.surface)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(Ink.line.opacity(0.8), lineWidth: 0.75)
                                )
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Ink.well, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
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
                        accent: Ink.cinnabar,
                        border: Ink.line
                    )
                } else {
                    InkSeal(character: L10n.text("榜"), size: 32)
                }
                VStack(alignment: .leading, spacing: 2.5) {
                    Text(leaderboard.isJoined && leaderboard.profile != nil
                         ? L10n.text("消耗排行 · ") + (leaderboard.profile?.nickname ?? "")
                         : L10n.text("消耗排行"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Ink.ink)
                        .lineLimit(1)
                    Text(rankingSubtitle)
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(Ink.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                HStack(spacing: 3) {
                    Text(L10n.text("进入"))
                    Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .semibold))
                }
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Ink.cinnabar)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .modifier(InkSurface())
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
                    Circle().fill(Ink.cinnabar).frame(width: 6, height: 6)
                    Text(L10n.text("打开完整的中控台"))
                        .font(.system(size: 12.5, weight: .semibold))
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Ink.surface.opacity(0.82))
                }
                .foregroundStyle(Ink.surface)
                .padding(.horizontal, 14)
                .padding(.vertical, 10.5)
                .background(Ink.ink, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(PressableButtonStyle())

            HStack {
                Text(usage.scanning
                     ? L10n.text("正在研墨更新…")
                     : usage.lastScan.map { L10n.text("记于 \($0.formatted(date: .omitted, time: .shortened))") }
                       ?? L10n.text("静候本地数据"))
                    .foregroundStyle(Ink.muted)
                Spacer()
                Button(L10n.text("退出")) { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .foregroundStyle(Ink.secondary)
            }
            .font(.system(size: 10.5))
        }
        .padding(.horizontal, Ink.contentInset)
        .padding(.vertical, 11)
        .background(Ink.headerBg)
    }
}

/// 墨迹总览：今日落墨主卷（徽墨衬线大数 + 哲思签 + 24h/本月账簿）→ 额度刻度 → 墨韵趋势与热力图 → 机器脉息。
struct InkSimpleHomeView: View {
    @EnvironmentObject private var system: SystemMonitor
    @EnvironmentObject private var usage: UsageStore
    @EnvironmentObject private var quota: QuotaStore
    @ObservedObject private var settings = DisplaySettings.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { ctx in
            let now = ctx.date
            VStack(alignment: .leading, spacing: 11) {
                heroCard(now: now)
                if !quota.quotas.isEmpty {
                    VStack(spacing: 9) {
                        ForEach(quota.quotas) { q in
                            InkQuotaCard(quota: q, now: now)
                        }
                    }
                }
                CompactUsageHistoryView(accent: Ink.pine)
                    .padding(13)
                    .modifier(InkSurface())
                healthCard
            }
        }
    }

    private func heroCard(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Circle().fill(Ink.cinnabar).frame(width: 5.5, height: 5.5)
                    Text(L10n.text("今日落墨 · Token"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Ink.secondary)
                    Spacer()
                    Text(Ink.epigram(todayTokens: usage.today.totalTokens, now: now))
                        .font(.system(size: 10.5, weight: .medium, design: .serif))
                        .foregroundStyle(Ink.muted)
                        .lineLimit(1)
                }

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(usage.lastScan == nil ? "—" : settings.tokens(usage.today.totalTokens))
                        .font(Ink.serifNum(34, .bold))
                        .monospacedDigit()
                        .tracking(-0.6)
                        .foregroundStyle(Ink.ink)
                        .contentTransition(.numericText())
                    Spacer()
                    Text(L10n.text("输入 · 输出 · 缓存"))
                        .font(.system(size: 10))
                        .foregroundStyle(Ink.muted)
                }
            }

            Rectangle().fill(Ink.lineSoft).frame(height: 1)

            HStack(spacing: 0) {
                spendLedgerCell(
                    title: L10n.text("24 小时估算"),
                    value: settings.currencyStr(usage.last24Hours.totalCostUSD)
                )
                Rectangle().fill(Ink.lineSoft).frame(width: 1, height: 30)
                spendLedgerCell(
                    title: L10n.text("本月累计"),
                    value: settings.currencyStr(usage.thisMonth.totalCostUSD)
                )
            }
        }
        .padding(14)
        .overlay(alignment: .topLeading) {
            Rectangle()
                .fill(Ink.cinnabar)
                .frame(width: 34, height: 2)
                .padding(.leading, 14)
        }
        .modifier(InkSurface())
    }

    private func spendLedgerCell(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Ink.muted)
            Text(value)
                .font(Ink.serifNum(17, .semibold))
                .monospacedDigit()
                .foregroundStyle(Ink.ink)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
    }

    private var healthCard: some View {
        let h = ComputerHealth.evaluate(system)
        let dotColor = Ink.healthColor(h.level)
        return HStack(spacing: 10) {
            Circle()
                .fill(dotColor)
                .frame(width: 7.5, height: 7.5)
            VStack(alignment: .leading, spacing: 1.5) {
                Text(h.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Ink.ink)
                Text(h.detail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Ink.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            HStack(spacing: 12) {
                miniLoad("CPU", Int((system.cpu.totalUsage * 100).rounded()))
                miniLoad(L10n.text("内存"), Int((system.memory.usageRatio * 100).rounded()))
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .modifier(InkSurface())
    }

    private func miniLoad(_ label: String, _ pct: Int) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(label).font(.system(size: 9.5)).foregroundStyle(Ink.muted)
            Text("\(pct)%")
                .font(Ink.serifNum(13, .semibold))
                .monospacedDigit()
                .foregroundStyle(Ink.ink)
        }
    }
}

private struct InkQuotaCard: View {
    let quota: ToolQuota
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: quota.tool == .claude ? "sparkle" : "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Ink.pine)
                Text(quota.tool.label)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Ink.ink)
                if let plan = quota.plan, !plan.isEmpty {
                    Text(plan.uppercased())
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Ink.pine)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Ink.pineSoft, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                Spacer()
                if !quota.authoritative {
                    Text(L10n.text("估算"))
                        .font(.system(size: 10))
                        .foregroundStyle(Ink.muted)
                }
            }

            VStack(alignment: .leading, spacing: 9) {
                ForEach(quota.windows) { w in
                    InkQuotaRow(window: w, now: now)
                }
            }
        }
        .padding(13)
        .modifier(InkSurface())
    }
}

private struct InkQuotaRow: View {
    let window: QuotaWindow
    let now: Date

    private var ratio: Double {
        window.hasReset(now: now) ? 0 : min(1, max(0, window.effectiveUsed(now: now) / 100))
    }

    private var fillColor: Color {
        window.hasReset(now: now) ? Ink.pine : Ink.quotaColor(ratio)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(window.kind.label)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Ink.secondary)
                Spacer()
                Text(window.hasReset(now: now)
                     ? L10n.text("满额可用")
                     : L10n.text("已用 \(Int(window.usedPercent.rounded()))%"))
                    .font(Ink.serifNum(12, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(fillColor)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Ink.well)
                    Capsule()
                        .fill(fillColor)
                        .frame(width: max(ratio > 0 ? 5 : 0, geo.size.width * ratio))
                }
            }
            .frame(height: 6)

            HStack(spacing: 4) {
                Image(systemName: "clock")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Ink.muted)
                Text(window.hasReset(now: now)
                     ? L10n.text("已重置，随时可用")
                     : L10n.text("还能用 \(QuotaFormat.duration(window.remaining(now: now))) · \(QuotaFormat.resetClock(window.resetsAt)) 重置"))
                    .font(.system(size: 10.5))
                    .monospacedDigit()
                    .foregroundStyle(Ink.muted)
            }
        }
    }
}
