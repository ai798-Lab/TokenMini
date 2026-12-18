import SwiftUI
import AppKit

/// 波普嬉皮 · Pop Art（1968 博物馆级丝网印刷 / Risograph 迷幻波普版画美学）。
/// 严守 4 专色油墨纪律：典藏棉纸米白 + 孔版靛黑 + 朱红橘 + 群青蓝 + 暖赭金，
/// 彻底拒绝廉价彩虹撞色与卡通贴纸，追求 Milton Glaser × Andy Warhol 画廊版画级审美。
enum PopArt {
    static let paper      = Color(red: 244/255, green: 237/255, blue: 224/255) // #F4EDE0 典藏丝网棉纸
    static let cardWhite  = Color(red: 251/255, green: 247/255, blue: 238/255) // #FBF7EE 版画浅卡面
    static let ink        = Color(red: 23/255,  green: 20/255,  blue: 31/255)  // #17141F 孔版深靛黑油墨
    static let muted      = Color(red: 96/255,  green: 88/255,  blue: 98/255)  // #605862 次级印墨灰
    static let vermilion  = Color(red: 230/255, green: 69/255,  blue: 34/255)  // #E64522 朱红橘（主强调墨）
    static let cobalt     = Color(red: 35/255,  green: 71/255,  blue: 214/255) // #2347D6 群青蓝（副强调墨）
    static let ochre      = Color(red: 229/255, green: 178/255, blue: 38/255)  // #E5B226 暖赭金（高光墨）
    static let ruleLine   = Color(red: 23/255,  green: 20/255,  blue: 31/255).opacity(0.18)

    // 兼容别名：保证所有引用都严守同一套 4 专色丝网印刷色板
    static let magenta    = vermilion
    static let yellow     = ochre
    static let turquoise  = cobalt
    static let tangerine  = vermilion

    static let contentInset: CGFloat = 13
    static let radius: CGFloat = 10

    static let series: [Color] = [
        vermilion,
        cobalt,
        ochre,
        ink,
        Color(red: 178/255, green: 52/255, blue: 42/255),
        Color(red: 66/255,  green: 102/255, blue: 186/255),
    ]
}

@MainActor
private enum PopArtArtwork {
    static let hero: NSImage? = {
        if let url = Bundle.main.url(forResource: "PopArtHero", withExtension: "jpg"),
           let img = NSImage(contentsOf: url) {
            return img
        }
        let devPath = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Resources/PopArt/PopArtHero.jpg")
        return NSImage(contentsOf: devPath)
    }()
}

// MARK: - 丝网版画纸底与微错版印刷卡片

struct PopArtBackdrop: View {
    var body: some View {
        ZStack {
            PopArt.paper
            // 极细腻 Risograph 纸面网纹（低不透明度，只增纸张呼吸感，绝不喧宾夺主）
            Canvas { ctx, size in
                let step: CGFloat = 16
                var row = 0
                var y: CGFloat = 8
                while y < size.height {
                    var x: CGFloat = row.isMultiple(of: 2) ? 8 : 16
                    while x < size.width {
                        ctx.fill(
                            Path(ellipseIn: CGRect(x: x - 0.7, y: y - 0.7, width: 1.4, height: 1.4)),
                            with: .color(PopArt.ink.opacity(0.045))
                        )
                        x += step
                    }
                    y += step
                    row += 1
                }
            }
            .allowsHitTesting(false)
        }
    }
}

/// 丝网版画卡片：1.5px 靛黑印版细边 + 克制的 2px 双色错版轻阴影（高级而不笨重）。
struct PopArtPosterSurface: ViewModifier {
    var fill: Color = PopArt.cardWhite
    var radius: CGFloat = PopArt.radius
    var accentShadow: Color = PopArt.ink.opacity(0.14)

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(fill, in: shape)
            .overlay(shape.strokeBorder(PopArt.ink.opacity(0.85), lineWidth: 1.35))
            .background(
                shape.fill(accentShadow)
                    .offset(x: 2.5, y: 2.5)
            )
    }
}

struct PopArtButtonStyle: ButtonStyle {
    var fill: Color = PopArt.vermilion
    var foreground: Color = PopArt.cardWhite
    var size: CGFloat = 11.5

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        configuration.label
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 12)
            .padding(.vertical, 6.5)
            .background(fill, in: shape)
            .overlay(shape.strokeBorder(PopArt.ink, lineWidth: 1.4))
            .background(
                shape.fill(PopArt.ink.opacity(configuration.isPressed ? 0 : 0.85))
                    .offset(x: 2, y: 2)
            )
            .offset(x: configuration.isPressed ? 1.5 : 0, y: configuration.isPressed ? 1.5 : 0)
    }
}

// MARK: - 博物馆丝网印刷 / Op-Art 几何图标套件

/// 顶栏 Op-Art 旭日拱门版画圆徽（零卡通花朵，纯 60s 构成主义波普几何）。
struct PopArtHeaderMark: View {
    var size: CGFloat = 26

    var body: some View {
        let shape = Circle()
        ZStack {
            shape.fill(PopArt.paper)
            Canvas { ctx, sz in
                let w = sz.width
                let h = sz.height
                let cx = w / 2
                // 群青同心外拱
                var arch1 = Path()
                arch1.addArc(center: CGPoint(x: cx, y: h * 0.70), radius: w * 0.36, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                ctx.stroke(arch1, with: .color(PopArt.cobalt), style: StrokeStyle(lineWidth: 2.6, lineCap: .butt))

                // 暖赭金中拱
                var arch2 = Path()
                arch2.addArc(center: CGPoint(x: cx, y: h * 0.70), radius: w * 0.24, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                ctx.stroke(arch2, with: .color(PopArt.ochre), style: StrokeStyle(lineWidth: 2.4, lineCap: .butt))

                // 朱红日核
                let sr = w * 0.14
                ctx.fill(Path(ellipseIn: CGRect(x: cx - sr, y: h * 0.70 - sr, width: sr * 2, height: sr * 2)), with: .color(PopArt.vermilion))

                // 地平线细印线
                var horizon = Path()
                horizon.move(to: CGPoint(x: w * 0.14, y: h * 0.70))
                horizon.addLine(to: CGPoint(x: w * 0.86, y: h * 0.70))
                ctx.stroke(horizon, with: .color(PopArt.ink), lineWidth: 1.4)
            }
            shape.strokeBorder(PopArt.ink, lineWidth: 1.5)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 波普丝网版画专属「消耗排行」旭日阶梯奖台徽章。
struct PopArtRankingEmblem: View {
    var size: CGFloat = 34

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        ZStack {
            shape.fill(PopArt.ink)
            Canvas { ctx, sz in
                let cx = sz.width / 2
                let baseY = sz.height * 0.78
                // 顶部暖赭金半日弧
                var sun = Path()
                sun.addArc(center: CGPoint(x: cx, y: sz.height * 0.36), radius: sz.width * 0.24, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                sun.closeSubpath()
                ctx.fill(sun, with: .color(PopArt.ochre))

                // 三色丝网阶梯柱（群青 / 朱红 / 棉纸白）
                let bw = sz.width * 0.17
                let gap = sz.width * 0.06
                let sx = cx - (bw * 3 + gap * 2) / 2
                let bars: [(CGFloat, Color)] = [
                    (sz.height * 0.28, PopArt.cobalt),
                    (sz.height * 0.44, PopArt.vermilion),
                    (sz.height * 0.21, PopArt.paper),
                ]
                for (idx, item) in bars.enumerated() {
                    let rect = CGRect(x: sx + CGFloat(idx) * (bw + gap), y: baseY - item.0, width: bw, height: item.0)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(item.1))
                }
            }
            shape.strokeBorder(PopArt.ink, lineWidth: 1.4)
        }
        .frame(width: size, height: size)
        .background(shape.fill(PopArt.vermilion.opacity(0.45)).offset(x: 2, y: 2))
        .accessibilityHidden(true)
    }
}

/// Op-Art 同心谐振环（系统健康状态图标）。
struct PopArtOpticalGlyph: View {
    var size: CGFloat = 18
    var accent: Color = PopArt.cobalt

    var body: some View {
        Canvas { ctx, sz in
            let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
            let r1 = sz.width * 0.42
            let r2 = sz.width * 0.24
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r1, y: c.y - r1, width: r1 * 2, height: r1 * 2)), with: .color(PopArt.ink), lineWidth: 1.5)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r2, y: c.y - r2, width: r2 * 2, height: r2 * 2)), with: .color(accent))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 丝网错版双色圆标（工具额度卡用）。
struct PopArtToolGlyph: View {
    let tool: ToolKind
    var size: CGFloat = 17

    var body: some View {
        ZStack {
            Circle()
                .fill(tool == .claude ? PopArt.vermilion : PopArt.cobalt)
                .offset(x: 1.5, y: 1.5)
            Circle()
                .fill(PopArt.paper)
                .overlay(Circle().strokeBorder(PopArt.ink, lineWidth: 1.4))
            Circle()
                .fill(tool == .claude ? PopArt.ochre : PopArt.cobalt)
                .frame(width: size * 0.38, height: size * 0.38)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct PopArtSlidersGlyph: View {
    var size: CGFloat = 13

    var body: some View {
        Canvas { ctx, sz in
            let w = sz.width
            let y1 = sz.height * 0.30
            let y2 = sz.height * 0.70
            var l1 = Path(); l1.move(to: CGPoint(x: 1, y: y1)); l1.addLine(to: CGPoint(x: w - 1, y: y1))
            var l2 = Path(); l2.move(to: CGPoint(x: 1, y: y2)); l2.addLine(to: CGPoint(x: w - 1, y: y2))
            ctx.stroke(l1, with: .color(PopArt.ink), lineWidth: 1.5)
            ctx.stroke(l2, with: .color(PopArt.ink), lineWidth: 1.5)
            let c1 = CGRect(x: w * 0.58 - 2.3, y: y1 - 2.3, width: 4.6, height: 4.6)
            let c2 = CGRect(x: w * 0.30 - 2.3, y: y2 - 2.3, width: 4.6, height: 4.6)
            ctx.fill(Path(ellipseIn: c1), with: .color(PopArt.vermilion))
            ctx.stroke(Path(ellipseIn: c1), with: .color(PopArt.ink), lineWidth: 1.1)
            ctx.fill(Path(ellipseIn: c2), with: .color(PopArt.cobalt))
            ctx.stroke(Path(ellipseIn: c2), with: .color(PopArt.ink), lineWidth: 1.1)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct PopArtArrowGlyph: View {
    var size: CGFloat = 11
    var color: Color = PopArt.ink

    var body: some View {
        Canvas { ctx, sz in
            let m = sz.width * 0.20
            var p = Path()
            p.move(to: CGPoint(x: m, y: sz.height - m))
            p.addLine(to: CGPoint(x: sz.width - m, y: m))
            p.move(to: CGPoint(x: sz.width * 0.38, y: m))
            p.addLine(to: CGPoint(x: sz.width - m, y: m))
            p.addLine(to: CGPoint(x: sz.width - m, y: sz.height * 0.62))
            ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct PopArtPortalGlyph: View {
    var size: CGFloat = 14

    var body: some View {
        Canvas { ctx, sz in
            let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
            let r = sz.width * 0.38
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(PopArt.cardWhite), lineWidth: 1.4)
            let r2 = sz.width * 0.15
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r2, y: c.y - r2, width: r2 * 2, height: r2 * 2)), with: .color(PopArt.ochre))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - 1968 丝网版画艺术 Hero 主卡

private struct PopArtSilkscreenHero: View {
    let tokenText: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        ZStack(alignment: .leading) {
            if let img = PopArtArtwork.hero {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 132)
                    .clipped()
                    .overlay(
                        LinearGradient(
                            colors: [
                                PopArt.paper.opacity(0.90),
                                PopArt.paper.opacity(0.45),
                                .clear,
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
            } else {
                PopArt.cardWhite.frame(height: 132)
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Circle().fill(PopArt.vermilion).frame(width: 6, height: 6)
                    Text("EDITION ’68")
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .tracking(1.3)
                        .foregroundStyle(PopArt.muted)
                }
                Spacer(minLength: 0)
                Text(L10n.text("今日 Token"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(PopArt.muted)
                Text(tokenText)
                    .font(.system(size: 32, weight: .black, design: .serif))
                    .monospacedDigit()
                    .foregroundStyle(PopArt.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                Text(L10n.text("输入、输出与缓存的合计"))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(PopArt.muted)
            }
            .padding(14)
        }
        .frame(height: 132)
        .clipShape(shape)
        .overlay(shape.strokeBorder(PopArt.ink, lineWidth: 1.5))
        .background(
            shape.fill(PopArt.vermilion.opacity(0.28))
                .offset(x: 3, y: 3)
        )
    }
}

// MARK: - 波普嬉皮浮窗主视图

struct PopArtPopoverView: View {
    @EnvironmentObject private var usage: UsageStore
    @EnvironmentObject private var quota: QuotaStore
    @EnvironmentObject private var system: SystemMonitor
    @EnvironmentObject private var leaderboard: LeaderboardStore
    @ObservedObject private var settings = DisplaySettings.shared
    @State private var page: Page = .overview
    @State private var showAppearance = false

    enum Page: String, CaseIterable {
        case overview = "总览"
        case system = "系统"
        case ai = "AI 用量"
        case skills = "Skills"
    }

    var body: some View {
        ZStack {
            PopArtBackdrop()
            VStack(spacing: 0) {
                header
                popTabs
                    .padding(.horizontal, PopArt.contentInset)
                    .padding(.top, 10)
                    .padding(.bottom, 8)
                UpdateNoticeView()
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 11) {
                        switch page {
                        case .overview:
                            PopArtSimpleHomeView()
                            rankingEntryCard
                        case .system:
                            ClassicSystemPanelView()
                                .padding(.vertical, 6)
                                .modifier(PopArtPosterSurface())
                        case .ai:
                            ClassicAIPanelView()
                                .padding(.vertical, 6)
                                .modifier(PopArtPosterSurface())
                        case .skills:
                            ClassicSkillsPanelView()
                                .padding(.vertical, 6)
                                .modifier(PopArtPosterSurface())
                        }
                    }
                    .padding(.horizontal, PopArt.contentInset)
                    .padding(.bottom, 16)
                    .frame(maxWidth: .infinity)
                }
                footer
            }
        }
        .frame(width: 360, height: 642)
        .foregroundStyle(PopArt.ink)
        .preferredColorScheme(.light)
        .tint(PopArt.vermilion)
    }

    private var header: some View {
        HStack(spacing: 9) {
            PopArtHeaderMark(size: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text("TokenMini")
                    .font(.system(size: 16, weight: .black, design: .serif))
                    .foregroundStyle(PopArt.ink)
                Text("SILKSCREEN EDITION")
                    .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(PopArt.vermilion)
            }
            Spacer(minLength: 0)
            Button { showAppearance.toggle() } label: {
                HStack(spacing: 5) {
                    PopArtSlidersGlyph(size: 12)
                    Text(L10n.text("外观"))
                }
            }
            .buttonStyle(PopArtButtonStyle(fill: PopArt.cardWhite, foreground: PopArt.ink, size: 10.5))
            .popover(isPresented: $showAppearance, arrowEdge: .bottom) {
                AppearanceSettingsPanel().environmentObject(quota)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(PopArt.paper)
        .overlay(alignment: .bottom) {
            Rectangle().fill(PopArt.ink).frame(height: 1.5)
        }
    }

    private var popTabs: some View {
        HStack(spacing: 4) {
            ForEach(Page.allCases, id: \.self) { tab in
                let active = page == tab
                Button { page = tab } label: {
                    Text(L10n.lookup(tab.rawValue))
                        .font(.system(size: 11, weight: active ? .bold : .medium))
                        .foregroundStyle(active ? PopArt.cardWhite : PopArt.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            active ? PopArt.ink : Color.clear,
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(PopArt.cardWhite, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(PopArt.ink, lineWidth: 1.4))
    }

    private var rankingEntryCard: some View {
        Button {
            AppWindowRouter.open("leaderboard")
        } label: {
            HStack(spacing: 11) {
                PopArtRankingEmblem(size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(leaderboard.isJoined && leaderboard.profile != nil
                         ? L10n.text("消耗排行 · ") + (leaderboard.profile?.nickname ?? "")
                         : L10n.text("消耗排行"))
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(PopArt.ink)
                        .lineLimit(1)
                    Text(leaderboard.compactStandingSummary)
                        .font(.system(size: 10.5))
                        .monospacedDigit()
                        .foregroundStyle(PopArt.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                HStack(spacing: 3) {
                    Text(L10n.text("进入"))
                    PopArtArrowGlyph(size: 10, color: PopArt.vermilion)
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(PopArt.vermilion)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .modifier(PopArtPosterSurface(fill: PopArt.cardWhite))
        }
        .buttonStyle(.plain)
    }

    private var footer: some View {
        VStack(spacing: 8) {
            Button {
                AppWindowRouter.open("dashboard")
            } label: {
                HStack(spacing: 8) {
                    PopArtPortalGlyph(size: 14)
                    Text(L10n.text("打开完整的中控台"))
                    Spacer()
                    PopArtArrowGlyph(size: 11, color: PopArt.cardWhite)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(PopArtButtonStyle(fill: PopArt.ink, foreground: PopArt.cardWhite, size: 11.5))

            HStack {
                Text(usage.scanning
                     ? L10n.text("正在更新本地数据…")
                     : usage.lastScan.map { L10n.text("更新于 \($0.formatted(date: .omitted, time: .shortened))") }
                       ?? L10n.text("等待本地数据"))
                Spacer()
                Button(L10n.text("退出")) { NSApp.terminate(nil) }.buttonStyle(.plain)
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(PopArt.muted)
        }
        .padding(.horizontal, PopArt.contentInset)
        .padding(.vertical, 10)
        .background(PopArt.paper)
        .overlay(alignment: .top) {
            Rectangle().fill(PopArt.ink).frame(height: 1.5)
        }
    }
}

private struct PopArtSimpleHomeView: View {
    @EnvironmentObject private var usage: UsageStore
    @EnvironmentObject private var quota: QuotaStore
    @EnvironmentObject private var system: SystemMonitor
    @ObservedObject private var settings = DisplaySettings.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { ctx in
            let now = ctx.date
            VStack(spacing: 11) {
                PopArtSilkscreenHero(
                    tokenText: usage.lastScan == nil ? "—" : settings.tokens(usage.today.totalTokens)
                )
                spendRow
                if !quota.quotas.isEmpty {
                    VStack(spacing: 9) {
                        ForEach(quota.quotas) { q in quotaCard(q, now: now) }
                    }
                }
                CompactUsageHistoryView(accent: PopArt.vermilion)
                    .padding(11)
                    .modifier(PopArtPosterSurface(fill: PopArt.cardWhite))
                healthCard
            }
        }
    }

    private var spendRow: some View {
        HStack(spacing: 0) {
            spendCell(L10n.text("24 小时花费"), settings.currencyStr(usage.last24Hours.totalCostUSD), dot: PopArt.cobalt)
            Rectangle().fill(PopArt.ink.opacity(0.22)).frame(width: 1, height: 30)
            spendCell(L10n.text("本月花费"), settings.currencyStr(usage.thisMonth.totalCostUSD), dot: PopArt.vermilion)
        }
        .padding(.vertical, 10)
        .modifier(PopArtPosterSurface(fill: PopArt.cardWhite))
    }

    private func spendCell(_ title: String, _ value: String, dot: Color) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 4) {
                Circle().fill(dot).frame(width: 5.5, height: 5.5)
                Text(title).font(.system(size: 10, weight: .semibold)).foregroundStyle(PopArt.muted)
            }
            Text(value)
                .font(.system(size: 17, weight: .black, design: .serif))
                .monospacedDigit()
                .foregroundStyle(PopArt.ink)
        }
        .frame(maxWidth: .infinity)
    }

    private func quotaCard(_ item: ToolQuota, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                PopArtToolGlyph(tool: item.tool, size: 17)
                Text(item.tool.label)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(PopArt.ink)
                if let plan = item.plan {
                    Text(plan.uppercased())
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(PopArt.cobalt)
                        .padding(.horizontal, 6).padding(.vertical, 1.5)
                        .background(PopArt.cobalt.opacity(0.10), in: RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(PopArt.cobalt.opacity(0.45), lineWidth: 0.9))
                }
                Spacer()
            }
            ForEach(item.windows) { w in
                let used = min(1, max(0, w.effectiveUsed(now: now) / 100))
                let barFill: Color = used >= 0.85 ? PopArt.vermilion : (used >= 0.6 ? PopArt.ochre : PopArt.cobalt)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(w.kind.label).font(.system(size: 10.5, weight: .medium)).foregroundStyle(PopArt.muted)
                        Spacer()
                        Text(w.hasReset(now: now) ? L10n.text("满额可用") : L10n.text("已用 \(Int(w.usedPercent))%"))
                            .font(.system(size: 10.5, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(used >= 0.85 ? PopArt.vermilion : PopArt.ink)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3).fill(PopArt.paper)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(barFill)
                                .frame(width: max(6, geo.size.width * used))
                            RoundedRectangle(cornerRadius: 3).strokeBorder(PopArt.ink, lineWidth: 1.3)
                        }
                    }
                    .frame(height: 8)
                    Text(w.hasReset(now: now)
                         ? L10n.text("已重置 · 随时可用")
                         : L10n.text("还能用 \(QuotaFormat.duration(w.remaining(now: now))) · \(QuotaFormat.resetClock(w.resetsAt)) 重置"))
                        .font(.system(size: 9.5))
                        .foregroundStyle(PopArt.muted)
                }
            }
        }
        .padding(11)
        .modifier(PopArtPosterSurface(fill: PopArt.cardWhite))
    }

    private var healthCard: some View {
        let h = ComputerHealth.evaluate(system)
        return HStack(spacing: 10) {
            PopArtOpticalGlyph(size: 18, accent: h.level == .good ? PopArt.cobalt : PopArt.vermilion)
            VStack(alignment: .leading, spacing: 2) {
                Text(h.title).font(.system(size: 12, weight: .bold)).foregroundStyle(PopArt.ink)
                Text(h.detail).font(.system(size: 10)).foregroundStyle(PopArt.muted).lineLimit(1)
            }
            Spacer(minLength: 4)
            HStack(spacing: 10) {
                stat("CPU", "\(Int((system.cpu.totalUsage * 100).rounded()))%")
                stat("MEM", "\(Int((system.memory.usageRatio * 100).rounded()))%")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .modifier(PopArtPosterSurface(fill: PopArt.cardWhite))
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(label).font(.system(size: 8.5, weight: .bold, design: .monospaced)).foregroundStyle(PopArt.muted)
            Text(value)
                .font(.system(size: 12, weight: .black, design: .serif))
                .monospacedDigit()
                .foregroundStyle(PopArt.ink)
        }
    }
}
