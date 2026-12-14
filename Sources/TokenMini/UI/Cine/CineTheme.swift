import SwiftUI
import AppKit

/// Cine (胶片 · 35mm 光学):
/// Inspired by Kodak Vision3 500T film stock and ARRI / Leica cinema camera monitors.
/// Warm darkroom charcoal (#121110), tactile micro-grain, 35mm sprocket perforations,
/// precision viewfinder crop marks, tungsten amber (#F2A65A) + cinema teal (#5EB5C4) + REC crimson (#E5484D),
/// and high-contrast silver-white tabular readouts (#F3EFE6, >14:1 contrast).
enum Cine {
    static let bg = Color(red: 18/255, green: 17/255, blue: 16/255)             // 暗房片基炭黑
    static let headerBg = Color(red: 23/255, green: 21/255, blue: 19/255)       // 机顶监视器黑
    static let surface = Color(red: 28/255, green: 26/255, blue: 24/255)        // 胶片暗盒卡面
    static let surfaceHi = Color(red: 36/255, green: 33/255, blue: 30/255)      // 悬停金属面
    static let well = Color(red: 13/255, green: 12/255, blue: 11/255)           // 齿孔 / 凹槽深底
    static let silver = Color(red: 243/255, green: 239/255, blue: 230/255)      // 银盐高光白
    static let secondary = Color(red: 166/255, green: 158/255, blue: 147/255)   // 胶片中灰
    static let muted = Color(red: 122/255, green: 115/255, blue: 106/255)       // 边码淡灰
    static let line = Color(red: 54/255, green: 49/255, blue: 44/255)           // 阳极金属细边
    static let lineSoft = Color(red: 42/255, green: 38/255, blue: 34/255)       // 内部分隔线

    static let amber = Color(red: 242/255, green: 166/255, blue: 90/255)        // 钨丝 3200K 琥珀
    static let amberSoft = Color(red: 242/255, green: 166/255, blue: 90/255).opacity(0.14)
    static let teal = Color(red: 94/255, green: 181/255, blue: 196/255)         // 电影青 5600K
    static let tealSoft = Color(red: 94/255, green: 181/255, blue: 196/255).opacity(0.14)
    static let recRed = Color(red: 229/255, green: 72/255, blue: 77/255)        // REC 指示红
    static let recRedSoft = Color(red: 229/255, green: 72/255, blue: 77/255).opacity(0.14)

    static let contentInset: CGFloat = 14
    static let cardRadius: CGFloat = 6
    static let controlRadius: CGFloat = 5

    /// 经典电影 Teal & Orange + 胶片 LUT 8 色数据色板
    static let series: [Color] = [
        Color(red: 242/255, green: 166/255, blue: 90/255),   // 钨丝琥珀
        Color(red: 94/255, green: 181/255, blue: 196/255),   // 电影青
        Color(red: 243/255, green: 239/255, blue: 230/255),  // 银盐白
        Color(red: 229/255, green: 72/255, blue: 77/255),    // 柯达红
        Color(red: 226/255, green: 196/255, blue: 112/255),  // 卤素金
        Color(red: 118/255, green: 152/255, blue: 214/255),  // 宽银幕蓝
        Color(red: 196/255, green: 132/255, blue: 168/255),  // 暗房品红
        Color(red: 142/255, green: 182/255, blue: 134/255),  // 胶片橄榄
    ]

    static func mono(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    static func quotaColor(_ usedRatio: Double) -> Color {
        if usedRatio >= 0.85 { return recRed }
        if usedRatio >= 0.65 { return amber }
        return teal
    }

    static func healthColor(_ level: ComputerHealth.Level) -> Color {
        switch level {
        case .good: return teal
        case .warn: return amber
        case .critical: return recRed
        }
    }

    static func timecode(_ date: Date) -> String {
        let cal = Calendar.current
        let c = cal.dateComponents([.hour, .minute, .second], from: date)
        return String(format: "%02d:%02d:%02d:24", c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
    }
}

/// Static deterministic 35mm celluloid micro-grain texture (zero animation cost, never obscures text).
struct CineGrainOverlay: View {
    var opacity: Double = 0.036

    var body: some View {
        Canvas(opaque: false, rendersAsynchronously: true) { ctx, size in
            let cols = Int(size.width / 6)
            let rows = Int(size.height / 6)
            for row in 0..<rows {
                for col in 0..<cols {
                    let h = UInt64(row &* 73856093 ^ col &* 19349663) &* 2654435761
                    let bucket = (h >> 24) & 0xFF
                    if bucket > 210 {
                        let x = CGFloat(col * 6) + CGFloat((h >> 8) & 3)
                        let y = CGFloat(row * 6) + CGFloat((h >> 12) & 3)
                        let bright = bucket > 235
                        let color = bright
                            ? Color.white.opacity(opacity)
                            : Color.black.opacity(opacity * 1.4)
                        ctx.fill(Path(CGRect(x: x, y: y, width: 1.2, height: 1.2)), with: .color(color))
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Iconic 35mm film sprocket strip with Kodak-style tungsten edge markings.
struct CineSprocketBar: View {
    var edgeLabel: String = "KODAK 5219 · 500T · 35MM"

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                ForEach(0..<4, id: \.self) { _ in sprocketHole }
            }
            Spacer(minLength: 8)
            Text(edgeLabel)
                .font(Cine.mono(8.5, .semibold))
                .tracking(1.3)
                .foregroundStyle(Cine.amber.opacity(0.78))
                .lineLimit(1)
            Spacer(minLength: 8)
            HStack(spacing: 8) {
                ForEach(0..<4, id: \.self) { _ in sprocketHole }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 18)
        .background(Cine.well)
    }

    private var sprocketHole: some View {
        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
            .fill(Color.black)
            .frame(width: 9, height: 6)
            .overlay {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .strokeBorder(Cine.line.opacity(0.9), lineWidth: 0.6)
            }
    }
}

/// Delicate Leica / ARRI viewfinder L-corner crop marks.
struct CineCropMarks: Shape {
    var leg: CGFloat = 7
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        var p = Path()
        // Top-left
        p.move(to: CGPoint(x: r.minX, y: r.minY + leg))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + leg, y: r.minY))
        // Top-right
        p.move(to: CGPoint(x: r.maxX - leg, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + leg))
        // Bottom-right
        p.move(to: CGPoint(x: r.maxX, y: r.maxY - leg))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - leg, y: r.maxY))
        // Bottom-left
        p.move(to: CGPoint(x: r.minX + leg, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - leg))
        return p
    }
}

struct CineSurface: ViewModifier {
    var showCropMarks = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hover = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Cine.cardRadius, style: .continuous)
        content
            .background(hover ? Cine.surfaceHi : Cine.surface, in: shape)
            .overlay {
                shape.strokeBorder(hover ? Cine.amber.opacity(0.45) : Cine.line, lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .overlay {
                if showCropMarks {
                    CineCropMarks(leg: 7, inset: 4)
                        .stroke(Cine.amber.opacity(hover ? 0.72 : 0.40), lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }
            .onHover { hover = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hover)
    }
}

struct CineButtonStyle: ButtonStyle {
    var prominent = false
    var size: CGFloat = 11.5

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Cine.controlRadius, style: .continuous)
        configuration.label
            .font(.system(size: size, weight: prominent ? .bold : .medium))
            .foregroundStyle(prominent ? Cine.well : Cine.silver)
            .padding(.horizontal, 11)
            .frame(minHeight: 28)
            .background(prominent ? Cine.amber : Cine.surface, in: shape)
            .overlay {
                shape.strokeBorder(prominent ? Cine.amber : Cine.line, lineWidth: 1)
            }
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

/// 胶片 · 35mm 光学主浮窗：电影暗房片基 + 35mm 齿孔片边 + ARRI/Leica 光学监视器精密读数。
struct CinePopoverView: View {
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
        ZStack {
            Cine.bg
            CineGrainOverlay()

            VStack(spacing: 0) {
                CineSprocketBar()
                Rectangle().fill(Cine.line).frame(height: 1)
                header
                Rectangle().fill(Cine.line).frame(height: 1)
                segmentedTabs
                    .padding(.horizontal, Cine.contentInset)
                    .padding(.top, 10)
                    .padding(.bottom, 8)
                UpdateNoticeView()
                HUDScrollView(accent: Cine.amber) {
                    VStack(spacing: 11) {
                        switch page {
                        case .overview:
                            CineSimpleHomeView()
                            rankingEntryCard
                        case .system:
                            HUDSystemPanelView()
                        case .ai:
                            HUDAIPanelView(showsStandaloneControls: false)
                        case .skills:
                            HUDSkillsPanelView()
                        }
                    }
                    .padding(.horizontal, Cine.contentInset)
                    .padding(.top, 2)
                    .padding(.bottom, 14)
                    .frame(maxWidth: .infinity)
                }
                Rectangle().fill(Cine.line).frame(height: 1)
                footer
            }
        }
        .frame(width: 360, height: 644)
        .foregroundStyle(Cine.silver)
        .preferredColorScheme(.dark)
        .tint(Cine.amber)
    }

    private var header: some View {
        HStack(spacing: 8) {
            BrandLockup()
                .environment(\.layoutDirection, .leftToRight)
                .foregroundStyle(Cine.silver)
            HStack(spacing: 4) {
                Circle()
                    .fill(Cine.recRed)
                    .frame(width: 5.5, height: 5.5)
                    .shadow(color: Cine.recRed.opacity(0.8), radius: 3)
                Text("REC")
                    .font(Cine.mono(8.5, .bold))
                    .foregroundStyle(Cine.recRed)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Cine.recRedSoft, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
            Spacer(minLength: 0)
            DisplaySettingsMenu()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Cine.headerBg)
    }

    private var segmentedTabs: some View {
        HStack(spacing: 3) {
            ForEach(Page.allCases, id: \.self) { item in
                let active = page == item
                Button {
                    withAnimation(.easeOut(duration: 0.14)) { page = item }
                } label: {
                    Text(L10n.lookup(item.rawValue))
                        .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                        .foregroundStyle(active ? Cine.well : Cine.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background {
                            if active {
                                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                    .fill(Cine.amber)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Cine.well, in: RoundedRectangle(cornerRadius: 6.5, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                .strokeBorder(Cine.line, lineWidth: 1)
        )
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
                        accent: Cine.amber,
                        border: Cine.line
                    )
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Cine.well)
                        CineCropMarks(leg: 5, inset: 2)
                            .stroke(Cine.amber.opacity(0.7), lineWidth: 1)
                        Text(L10n.text("榜"))
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(Cine.amber)
                    }
                    .frame(width: 32, height: 32)
                }
                VStack(alignment: .leading, spacing: 2.5) {
                    Text(leaderboard.isJoined && leaderboard.profile != nil
                         ? L10n.text("消耗排行 · ") + (leaderboard.profile?.nickname ?? "")
                         : L10n.text("消耗排行"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Cine.silver)
                        .lineLimit(1)
                    Text(rankingSubtitle)
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(Cine.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                HStack(spacing: 3) {
                    Text(L10n.text("进入"))
                    Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .semibold))
                }
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Cine.amber)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .modifier(CineSurface())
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
                    Image(systemName: "viewfinder")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Cine.amber)
                    Text(L10n.text("打开完整的中控台"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Cine.silver)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Cine.amber)
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 10.5)
                .background(Cine.surface, in: RoundedRectangle(cornerRadius: Cine.controlRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Cine.controlRadius, style: .continuous)
                        .strokeBorder(Cine.amber.opacity(0.45), lineWidth: 1)
                )
            }
            .buttonStyle(PressableButtonStyle())

            HStack {
                Text(usage.scanning
                     ? "SYNCING ROLL…"
                     : usage.lastScan.map { "ROLL · " + $0.formatted(date: .omitted, time: .shortened) }
                       ?? "STANDBY")
                    .font(Cine.mono(9.5, .medium))
                    .foregroundStyle(Cine.muted)
                Spacer()
                Button(L10n.text("退出")) { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Cine.secondary)
            }
        }
        .padding(.horizontal, Cine.contentInset)
        .padding(.vertical, 11)
        .background(Cine.headerBg)
    }
}

/// 胶片监视器总览：光学曝光主窗（取景框 + 实时时间码 + 34pt 高对比数字 + 24H/月账单）→ 测光表额度条 → 暗房趋势/接触印相热力图 → 机身温度脉息。
struct CineSimpleHomeView: View {
    @EnvironmentObject private var system: SystemMonitor
    @EnvironmentObject private var usage: UsageStore
    @EnvironmentObject private var quota: QuotaStore
    @ObservedObject private var settings = DisplaySettings.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { ctx in
            let now = ctx.date
            VStack(alignment: .leading, spacing: 11) {
                exposureHeroCard(now: now)
                if !quota.quotas.isEmpty {
                    VStack(spacing: 9) {
                        ForEach(quota.quotas) { q in
                            CineQuotaCard(quota: q, now: now)
                        }
                    }
                }
                CompactUsageHistoryView(accent: Cine.amber)
                    .padding(13)
                    .modifier(CineSurface())
                healthCard
            }
        }
    }

    private func exposureHeroCard(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("EXP ·")
                        .font(Cine.mono(10, .bold))
                        .foregroundStyle(Cine.amber)
                    Text(L10n.text("今日 Token"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Cine.secondary)
                    Spacer()
                    Text("TC " + Cine.timecode(now))
                        .font(Cine.mono(9.5, .medium))
                        .foregroundStyle(Cine.muted)
                }

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(usage.lastScan == nil ? "—" : settings.tokens(usage.today.totalTokens))
                        .font(.system(size: 34, weight: .bold))
                        .monospacedDigit()
                        .tracking(-0.8)
                        .foregroundStyle(Cine.silver)
                        .contentTransition(.numericText())
                    Spacer()
                    Text("ISO 500T")
                        .font(Cine.mono(9.5, .semibold))
                        .foregroundStyle(Cine.teal)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Cine.tealSoft, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                }

                Text(L10n.text("输入 · 输出 · 缓存 · 雕刻时光的算力底片"))
                    .font(.system(size: 10))
                    .foregroundStyle(Cine.muted)
            }

            Rectangle().fill(Cine.lineSoft).frame(height: 1)

            HStack(spacing: 0) {
                meterCell(
                    code: "24H",
                    title: L10n.text("24 小时估算"),
                    value: settings.currencyStr(usage.last24Hours.totalCostUSD),
                    highlight: true
                )
                Rectangle().fill(Cine.lineSoft).frame(width: 1, height: 32)
                meterCell(
                    code: "MTH",
                    title: L10n.text("本月累计"),
                    value: settings.currencyStr(usage.thisMonth.totalCostUSD),
                    highlight: false
                )
            }
        }
        .padding(14)
        .modifier(CineSurface(showCropMarks: true))
    }

    private func meterCell(code: String, title: String, value: String, highlight: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2.5) {
            HStack(spacing: 4) {
                Text(code)
                    .font(Cine.mono(8.5, .bold))
                    .foregroundStyle(highlight ? Cine.amber : Cine.teal)
                Text(title)
                    .font(.system(size: 10))
                    .foregroundStyle(Cine.muted)
            }
            Text(value)
                .font(.system(size: 16.5, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(highlight ? Cine.amber : Cine.silver)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
    }

    private var healthCard: some View {
        let h = ComputerHealth.evaluate(system)
        let dotColor = Cine.healthColor(h.level)
        return HStack(spacing: 10) {
            Circle()
                .fill(dotColor)
                .frame(width: 7, height: 7)
                .shadow(color: dotColor.opacity(0.65), radius: 3)
            VStack(alignment: .leading, spacing: 1.5) {
                Text(h.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Cine.silver)
                Text(h.detail)
                    .font(.system(size: 10))
                    .foregroundStyle(Cine.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            HStack(spacing: 12) {
                miniLoad("CPU", Int((system.cpu.totalUsage * 100).rounded()))
                miniLoad("MEM", Int((system.memory.usageRatio * 100).rounded()))
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .modifier(CineSurface())
    }

    private func miniLoad(_ label: String, _ pct: Int) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(label).font(Cine.mono(8.5, .semibold)).foregroundStyle(Cine.muted)
            Text("\(pct)%")
                .font(Cine.mono(12, .bold))
                .foregroundStyle(Cine.silver)
        }
    }
}

/// 光学测光表风格额度卡：带 25/50/75 刻度标尺与高光指针。
private struct CineQuotaCard: View {
    let quota: ToolQuota
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: quota.tool == .claude ? "sparkle" : "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Cine.amber)
                Text(quota.tool.label)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Cine.silver)
                if let plan = quota.plan, !plan.isEmpty {
                    Text(plan.uppercased())
                        .font(Cine.mono(8.5, .bold))
                        .foregroundStyle(Cine.teal)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Cine.tealSoft, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                }
                Spacer()
                Text("METER")
                    .font(Cine.mono(8.5, .semibold))
                    .foregroundStyle(Cine.muted)
            }

            VStack(alignment: .leading, spacing: 9) {
                ForEach(quota.windows) { w in
                    CineQuotaRow(window: w, now: now)
                }
            }
        }
        .padding(13)
        .modifier(CineSurface())
    }
}

private struct CineQuotaRow: View {
    let window: QuotaWindow
    let now: Date

    private var ratio: Double {
        window.hasReset(now: now) ? 0 : min(1, max(0, window.effectiveUsed(now: now) / 100))
    }

    private var fillColor: Color {
        window.hasReset(now: now) ? Cine.teal : Cine.quotaColor(ratio)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(window.kind.label)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Cine.secondary)
                Spacer()
                Text(window.hasReset(now: now)
                     ? L10n.text("满额可用")
                     : L10n.text("已用 \(Int(window.usedPercent.rounded()))%"))
                    .font(Cine.mono(11, .bold))
                    .foregroundStyle(fillColor)
            }

            GeometryReader { geo in
                let fillWidth = max(ratio > 0 ? 5 : 0, geo.size.width * ratio)
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(Cine.well)
                        .overlay(
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .strokeBorder(Cine.line, lineWidth: 0.75)
                        )
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .fill(fillColor)
                        .frame(width: fillWidth)
                    // 光学测光表 25% / 50% / 75% 刻度线
                    HStack(spacing: 0) {
                        Spacer()
                        Rectangle().fill(Cine.bg.opacity(0.65)).frame(width: 1)
                        Spacer()
                        Rectangle().fill(Cine.bg.opacity(0.65)).frame(width: 1)
                        Spacer()
                        Rectangle().fill(Cine.bg.opacity(0.65)).frame(width: 1)
                        Spacer()
                    }
                    if fillWidth > 4 {
                        Rectangle()
                            .fill(Cine.silver)
                            .frame(width: 1.5, height: 8)
                            .offset(x: max(0, fillWidth - 1.5))
                    }
                }
            }
            .frame(height: 7)

            HStack(spacing: 4) {
                Image(systemName: "clock")
                    .font(.system(size: 9))
                    .foregroundStyle(Cine.muted)
                Text(window.hasReset(now: now)
                     ? L10n.text("已重置，随时可用")
                     : L10n.text("还能用 \(QuotaFormat.duration(window.remaining(now: now))) · \(QuotaFormat.resetClock(window.resetsAt)) 重置"))
                    .font(.system(size: 10))
                    .monospacedDigit()
                    .foregroundStyle(Cine.muted)
            }
        }
    }
}
