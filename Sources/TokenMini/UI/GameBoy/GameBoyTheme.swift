import SwiftUI
import AppKit

/// 掌机点阵 · Game Boy（1989 DMG-01 / Game Boy Pocket 4 阶像素反光液晶风格）。
/// 坚持整数像素网格、硬投影、零圆角胶囊、16×16 手绘点阵图标与 RPG 血条隐喻。
enum GameBoy {
    // 经典 DMG-01 4 阶液晶橄榄绿 + 掌机灰壳 + 镜头灰框 + 红电源灯
    static let lcdLightest = Color(red: 202/255, green: 220/255, blue: 159/255) // #CADC9F 主屏亮底
    static let lcdLight    = Color(red: 179/255, green: 201/255, blue: 126/255) // #B3C97E 卡片次底
    static let lcdMid      = Color(red: 139/255, green: 172/255, blue: 15/255)  // #8BAC0F 中间绿
    static let lcdDark     = Color(red: 48/255,  green: 98/255,  blue: 48/255)  // #306230 深绿次字/硬阴影
    static let lcdInk      = Color(red: 15/255,  green: 56/255,  blue: 15/255)  // #0F380F 像素墨绿主字

    static let shellGray   = Color(red: 214/255, green: 212/255, blue: 202/255) // #D6D4CA 经典浅灰机身
    static let bezelSlate  = Color(red: 90/255,  green: 93/255,  blue: 106/255) // #5A5D6A 屏幕边框
    static let batteryRed  = Color(red: 220/255, green: 42/255,  blue: 48/255)  // #DC2A30 电源红灯
    static let magentaBand = Color(red: 138/255, green: 34/255,  blue: 92/255)  // #8A225C 机身紫红条纹
    static let navyBand    = Color(red: 46/255,  green: 56/255,  blue: 128/255) // #2E3880 机身深蓝条纹

    static let contentInset: CGFloat = 12

    static let series: [Color] = [
        lcdInk,
        lcdDark,
        Color(red: 72/255,  green: 126/255, blue: 32/255),
        Color(red: 102/255, green: 148/255, blue: 26/255),
        Color(red: 32/255,  green: 76/255,  blue: 40/255),
        Color(red: 120/255, green: 158/255, blue: 42/255),
    ]

    static func pixelFont(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

// MARK: - 像素背景与硬边框容器

/// 液晶微点阵底纹（2px 网格 + 4 阶液晶渐变），不抢文字阅读。
struct GameBoyBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [GameBoy.lcdLightest, Color(red: 192/255, green: 212/255, blue: 146/255)],
                startPoint: .top,
                endPoint: .bottom
            )
            Canvas { ctx, size in
                let step: CGFloat = 4
                var y: CGFloat = 0
                while y < size.height {
                    var x: CGFloat = 0
                    while x < size.width {
                        ctx.fill(
                            Path(CGRect(x: x, y: y, width: 1, height: 1)),
                            with: .color(GameBoy.lcdDark.opacity(0.08))
                        )
                        x += step
                    }
                    y += step
                }
            }
            .allowsHitTesting(false)
        }
    }
}

/// 8-bit 硬边框卡片：2px 像素墨绿边框 + 2px 偏移硬阴影，零模糊、零圆角。
struct GameBoyPixelSurface: ViewModifier {
    var fill: Color = GameBoy.lcdLight.opacity(0.72)
    var border: Color = GameBoy.lcdInk
    var shadowOffset: CGFloat = 2

    func body(content: Content) -> some View {
        content
            .background(fill)
            .overlay(Rectangle().strokeBorder(border, lineWidth: 2))
            .background(
                Rectangle()
                    .fill(GameBoy.lcdDark.opacity(0.45))
                    .offset(x: shadowOffset, y: shadowOffset)
            )
    }
}

struct GameBoyButtonStyle: ButtonStyle {
    var prominent = false
    var size: CGFloat = 11

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(GameBoy.pixelFont(size, .bold))
            .foregroundStyle(prominent ? GameBoy.lcdLightest : GameBoy.lcdInk)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(prominent ? GameBoy.lcdInk : GameBoy.lcdLightest)
            .overlay(Rectangle().strokeBorder(GameBoy.lcdInk, lineWidth: 2))
            .background(
                Rectangle()
                    .fill(GameBoy.lcdDark.opacity(configuration.isPressed ? 0.0 : 0.45))
                    .offset(x: 2, y: 2)
            )
            .offset(x: configuration.isPressed ? 1.5 : 0, y: configuration.isPressed ? 1.5 : 0)
    }
}

// MARK: - 16×16 手绘点阵图标套件

private func drawPixelGrid(
    ctx: inout GraphicsContext,
    size: CGSize,
    rows: [String],
    palette: [Character: Color]
) {
    guard let cols = rows.first?.count, cols > 0, !rows.isEmpty else { return }
    let px = min(size.width / CGFloat(cols), size.height / CGFloat(rows.count))
    let ox = (size.width - px * CGFloat(cols)) / 2
    let oy = (size.height - px * CGFloat(rows.count)) / 2
    for (r, row) in rows.enumerated() {
        for (c, ch) in row.enumerated() {
            guard let color = palette[ch] else { continue }
            let rect = CGRect(
                x: ox + CGFloat(c) * px,
                y: oy + CGFloat(r) * px,
                width: ceil(px),
                height: ceil(px)
            )
            ctx.fill(Path(rect), with: .color(color))
        }
    }
}

/// 顶栏 12×12 掌机图标（带机身、小液晶屏和十字键）。
struct GameBoyHeaderMark: View {
    var size: CGFloat = 24

    var body: some View {
        Canvas { ctx, sz in
            let grid = [
                ".##########.",
                "#GGGGGGGGGG#",
                "#G########G#",
                "#G#LLLLLL#G#",
                "#G#LDDDDL#G#",
                "#G#LLLLLL#G#",
                "#G########G#",
                "#GG#GGGGGGG#",
                "#G###GGG#GG#",
                "#GG#GGG#GGG#",
                "#GGGGGGGGGG#",
                ".#########..",
            ]
            drawPixelGrid(ctx: &ctx, size: sz, rows: grid, palette: [
                "#": GameBoy.lcdInk,
                "G": GameBoy.shellGray,
                "L": GameBoy.lcdLightest,
                "D": GameBoy.lcdDark,
            ])
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 8-bit 专属「消耗排行」16×16 像素奖杯徽章。
struct GameBoyRankingEmblem: View {
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            Rectangle().fill(GameBoy.lcdLightest)
            Canvas { ctx, sz in
                let grid = [
                    "................",
                    "....########....",
                    "..##LLLLLLLL##..",
                    "..#L#LLLLLL#L#..",
                    "..#L#LDDDDL#L#..",
                    "..##LLLLLLLL##..",
                    "....#LLLLLL#....",
                    ".....##LL##.....",
                    ".......##.......",
                    "......####......",
                    "....########....",
                    "...#DDDDDDDD#...",
                    "...##########...",
                    "................",
                ]
                drawPixelGrid(ctx: &ctx, size: sz, rows: grid, palette: [
                    "#": GameBoy.lcdInk,
                    "L": GameBoy.lcdMid,
                    "D": GameBoy.lcdDark,
                ])
            }
            .padding(2)
            Rectangle().strokeBorder(GameBoy.lcdInk, lineWidth: 2)
        }
        .frame(width: size, height: size)
        .background(Rectangle().fill(GameBoy.lcdDark.opacity(0.45)).offset(x: 2, y: 2))
        .accessibilityHidden(true)
    }
}

/// 8-bit 像素生命心形图标（系统健康度用）。
struct GameBoyHeartGlyph: View {
    var size: CGFloat = 14
    var fill: Color = GameBoy.lcdInk

    var body: some View {
        Canvas { ctx, sz in
            let grid = [
                ".##.##.",
                "#######",
                "#######",
                ".#####.",
                "..###..",
                "...#...",
            ]
            drawPixelGrid(ctx: &ctx, size: sz, rows: grid, palette: ["#": fill])
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 8-bit 工具像素图标（闪电 / 像素星）。
struct GameBoyToolGlyph: View {
    let tool: ToolKind
    var size: CGFloat = 14

    var body: some View {
        Canvas { ctx, sz in
            let grid: [String] = tool == .claude ? [
                "...#...",
                "...#...",
                ".#####.",
                "#######",
                ".#####.",
                "...#...",
                "...#...",
            ] : [
                "....##.",
                "...##..",
                "..##...",
                ".#####.",
                "...##..",
                "..##...",
                ".##....",
            ]
            drawPixelGrid(ctx: &ctx, size: sz, rows: grid, palette: ["#": GameBoy.lcdInk])
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 8-bit 像素十字方向键图标（中控台按钮用）。
struct GameBoyPortalGlyph: View {
    var size: CGFloat = 15

    var body: some View {
        Canvas { ctx, sz in
            let grid = [
                "...###...",
                "...#.#...",
                "...#.#...",
                "####.####",
                "#.......#",
                "####.####",
                "...#.#...",
                "...#.#...",
                "...###...",
            ]
            drawPixelGrid(ctx: &ctx, size: sz, rows: grid, palette: [
                "#": GameBoy.lcdLightest,
                ".": GameBoy.lcdMid,
            ])
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 8-bit 像素滑块图标（外观设置按钮用）。
struct GameBoySlidersGlyph: View {
    var size: CGFloat = 12

    var body: some View {
        Canvas { ctx, sz in
            let grid = [
                ".....##..",
                "#########",
                ".....##..",
                ".........",
                "..##.....",
                "#########",
                "..##.....",
            ]
            drawPixelGrid(ctx: &ctx, size: sz, rows: grid, palette: ["#": GameBoy.lcdInk])
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 8-bit 像素右箭头 `▶`。
struct GameBoyArrowGlyph: View {
    var size: CGFloat = 10
    var color: Color = GameBoy.lcdInk

    var body: some View {
        Canvas { ctx, sz in
            let grid = [
                "#....",
                "##...",
                "###..",
                "####.",
                "###..",
                "##...",
                "#....",
            ]
            drawPixelGrid(ctx: &ctx, size: sz, rows: grid, palette: ["#": color])
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 8-bit 像素电池/卡带精灵（Hero 主卡右侧点阵插画）。
private struct GameBoyCartridgeSprite: View {
    var size: CGFloat = 52

    var body: some View {
        Canvas { ctx, sz in
            let grid = [
                "..############..",
                ".#GGGGGGGGGGGG#.",
                ".#G##########G#.",
                ".#GGGGGGGGGGGG#.",
                ".#G##########G#.",
                ".#G#LLLLLLLL#G#.",
                ".#G#L##LL##L#G#.",
                ".#G#L##LL##L#G#.",
                ".#G#LLLLLLLL#G#.",
                ".#G#L#LLLL#L#G#.",
                ".#G#LL####LL#G#.",
                ".#G#LLLLLLLL#G#.",
                ".#G##########G#.",
                ".#GGGG#GG#GGGG#.",
                ".#GGGGGGGGGGGG#.",
                "..############..",
            ]
            drawPixelGrid(ctx: &ctx, size: sz, rows: grid, palette: [
                "#": GameBoy.lcdInk,
                "G": GameBoy.lcdDark,
                "L": GameBoy.lcdLightest,
            ])
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - 掌机浮窗主视图

struct GameBoyPopoverView: View {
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
        VStack(spacing: 0) {
            handheldShellHeader
            lensBezelStrip
            ZStack {
                GameBoyBackdrop()
                VStack(spacing: 0) {
                    pixelTabs
                        .padding(.horizontal, GameBoy.contentInset)
                        .padding(.top, 10)
                        .padding(.bottom, 8)
                    UpdateNoticeView()
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 10) {
                            switch page {
                            case .overview:
                                GameBoySimpleHomeView()
                                rankingEntryCard
                            case .system:
                                ClassicSystemPanelView()
                                    .padding(.vertical, 6)
                                    .modifier(GameBoyPixelSurface())
                            case .ai:
                                ClassicAIPanelView()
                                    .padding(.vertical, 6)
                                    .modifier(GameBoyPixelSurface())
                            case .skills:
                                ClassicSkillsPanelView()
                                    .padding(.vertical, 6)
                                    .modifier(GameBoyPixelSurface())
                            }
                        }
                        .padding(.horizontal, GameBoy.contentInset)
                        .padding(.bottom, 16)
                        .frame(maxWidth: .infinity)
                    }
                    footer
                }
            }
        }
        .frame(width: 360, height: 642)
        .foregroundStyle(GameBoy.lcdInk)
        .preferredColorScheme(.light)
        .tint(GameBoy.lcdDark)
    }

    private var handheldShellHeader: some View {
        HStack(spacing: 8) {
            GameBoyHeaderMark(size: 22)
            Text("TOKENMINI")
                .font(GameBoy.pixelFont(14, .black))
                .tracking(1.2)
                .foregroundStyle(GameBoy.lcdInk)
            Text("8-BIT")
                .font(GameBoy.pixelFont(9, .bold))
                .foregroundStyle(GameBoy.lcdLightest)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(GameBoy.lcdInk)
            Spacer(minLength: 0)
            Button { showAppearance.toggle() } label: {
                HStack(spacing: 5) {
                    GameBoySlidersGlyph(size: 11)
                    Text(L10n.text("外观"))
                }
            }
            .buttonStyle(GameBoyButtonStyle(prominent: false, size: 10.5))
            .popover(isPresented: $showAppearance, arrowEdge: .bottom) {
                AppearanceSettingsPanel().environmentObject(quota)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(GameBoy.shellGray)
    }

    /// 掌机屏幕顶部的经典灰框 + 红色 BATTERY 指示灯 + 双色条纹。
    private var lensBezelStrip: some View {
        HStack(spacing: 7) {
            HStack(spacing: 4) {
                Rectangle()
                    .fill(GameBoy.batteryRed)
                    .frame(width: 6, height: 6)
                    .shadow(color: GameBoy.batteryRed.opacity(0.8), radius: 2)
                Text("BATTERY")
                    .font(GameBoy.pixelFont(7.5, .bold))
                    .foregroundStyle(Color.white.opacity(0.88))
            }
            VStack(spacing: 2) {
                Rectangle().fill(GameBoy.magentaBand).frame(height: 1.5)
                Rectangle().fill(GameBoy.navyBand).frame(height: 1.5)
            }
            Text("DOT MATRIX")
                .font(GameBoy.pixelFont(7.5, .bold))
                .foregroundStyle(Color.white.opacity(0.82))
                .fixedSize()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(GameBoy.bezelSlate)
        .overlay(alignment: .bottom) {
            Rectangle().fill(GameBoy.lcdInk).frame(height: 2)
        }
    }

    private var pixelTabs: some View {
        HStack(spacing: 4) {
            ForEach(Page.allCases, id: \.self) { tab in
                let active = page == tab
                Button { page = tab } label: {
                    HStack(spacing: 3) {
                        if active {
                            GameBoyArrowGlyph(size: 7, color: GameBoy.lcdLightest)
                        }
                        Text(L10n.lookup(tab.rawValue))
                            .font(GameBoy.pixelFont(10.5, .bold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(active ? GameBoy.lcdLightest : GameBoy.lcdInk)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(active ? GameBoy.lcdInk : GameBoy.lcdLightest)
                    .overlay(Rectangle().strokeBorder(GameBoy.lcdInk, lineWidth: 2))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var rankingEntryCard: some View {
        Button {
            AppWindowRouter.open("leaderboard")
        } label: {
            HStack(spacing: 10) {
                GameBoyRankingEmblem(size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(leaderboard.isJoined && leaderboard.profile != nil
                         ? L10n.text("消耗排行 · ") + (leaderboard.profile?.nickname ?? "")
                         : L10n.text("消耗排行"))
                        .font(GameBoy.pixelFont(11.5, .bold))
                        .foregroundStyle(GameBoy.lcdInk)
                        .lineLimit(1)
                    Text(leaderboard.compactStandingSummary)
                        .font(GameBoy.pixelFont(10, .medium))
                        .foregroundStyle(GameBoy.lcdDark)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    Text(L10n.text("进入"))
                    GameBoyArrowGlyph(size: 8, color: GameBoy.lcdInk)
                }
                .font(GameBoy.pixelFont(10.5, .bold))
                .foregroundStyle(GameBoy.lcdInk)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .modifier(GameBoyPixelSurface(fill: GameBoy.lcdLightest))
        }
        .buttonStyle(.plain)
    }

    private var footer: some View {
        VStack(spacing: 8) {
            Button {
                AppWindowRouter.open("dashboard")
            } label: {
                HStack(spacing: 8) {
                    GameBoyPortalGlyph(size: 14)
                    Text(L10n.text("打开完整的中控台"))
                        .font(GameBoy.pixelFont(11.5, .bold))
                    Spacer()
                    GameBoyArrowGlyph(size: 9, color: GameBoy.lcdLightest)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(GameBoyButtonStyle(prominent: true, size: 11.5))

            HStack {
                Text(usage.scanning
                     ? L10n.text("正在更新本地数据…")
                     : usage.lastScan.map { L10n.text("更新于 \($0.formatted(date: .omitted, time: .shortened))") }
                       ?? L10n.text("等待本地数据"))
                Spacer()
                Button(L10n.text("退出")) { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
            }
            .font(GameBoy.pixelFont(9.5, .medium))
            .foregroundStyle(GameBoy.lcdDark)
        }
        .padding(.horizontal, GameBoy.contentInset)
        .padding(.vertical, 10)
        .background(GameBoy.lcdLight)
        .overlay(alignment: .top) {
            Rectangle().fill(GameBoy.lcdInk).frame(height: 2)
        }
    }
}

// MARK: - 掌机总览内容

private struct GameBoySimpleHomeView: View {
    @EnvironmentObject private var usage: UsageStore
    @EnvironmentObject private var quota: QuotaStore
    @EnvironmentObject private var system: SystemMonitor
    @ObservedObject private var settings = DisplaySettings.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { ctx in
            let now = ctx.date
            VStack(spacing: 10) {
                scoreHeroCard
                spendCard
                if !quota.quotas.isEmpty {
                    VStack(spacing: 8) {
                        ForEach(quota.quotas) { q in
                            quotaCard(q, now: now)
                        }
                    }
                }
                CompactUsageHistoryView(accent: GameBoy.lcdInk)
                    .padding(10)
                    .modifier(GameBoyPixelSurface(fill: GameBoy.lcdLightest.opacity(0.88)))
                healthCard
            }
        }
    }

    private var scoreHeroCard: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("SCORE")
                        .font(GameBoy.pixelFont(9, .black))
                        .foregroundStyle(GameBoy.lcdLightest)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(GameBoy.lcdInk)
                    Text(L10n.text("今日 Token"))
                        .font(GameBoy.pixelFont(10.5, .bold))
                        .foregroundStyle(GameBoy.lcdDark)
                }
                Text(usage.lastScan == nil ? "—" : settings.tokens(usage.today.totalTokens))
                    .font(GameBoy.pixelFont(30, .black))
                    .foregroundStyle(GameBoy.lcdInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                Text(L10n.text("输入、输出与缓存的合计"))
                    .font(GameBoy.pixelFont(9.5, .medium))
                    .foregroundStyle(GameBoy.lcdDark)
            }
            Spacer(minLength: 4)
            GameBoyCartridgeSprite(size: 50)
        }
        .padding(12)
        .modifier(GameBoyPixelSurface(fill: GameBoy.lcdLightest))
    }

    private var spendCard: some View {
        HStack(spacing: 0) {
            spendCell(L10n.text("24 小时花费"), settings.currencyStr(usage.last24Hours.totalCostUSD))
            Rectangle().fill(GameBoy.lcdInk).frame(width: 2, height: 30)
            spendCell(L10n.text("本月花费"), settings.currencyStr(usage.thisMonth.totalCostUSD))
        }
        .padding(.vertical, 9)
        .modifier(GameBoyPixelSurface(fill: GameBoy.lcdLight.opacity(0.85)))
    }

    private func spendCell(_ title: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(GameBoy.pixelFont(9.5, .medium))
                .foregroundStyle(GameBoy.lcdDark)
            Text(value)
                .font(GameBoy.pixelFont(15, .black))
                .foregroundStyle(GameBoy.lcdInk)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
    }

    private func quotaCard(_ item: ToolQuota, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                GameBoyToolGlyph(tool: item.tool, size: 13)
                Text(item.tool.label)
                    .font(GameBoy.pixelFont(11.5, .bold))
                    .foregroundStyle(GameBoy.lcdInk)
                if let plan = item.plan {
                    Text(plan.uppercased())
                        .font(GameBoy.pixelFont(8.5, .bold))
                        .foregroundStyle(GameBoy.lcdLightest)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(GameBoy.lcdDark)
                }
                Spacer()
                Text("HP")
                    .font(GameBoy.pixelFont(9.5, .black))
                    .foregroundStyle(GameBoy.lcdDark)
            }
            ForEach(item.windows) { w in
                let used = min(1, max(0, w.effectiveUsed(now: now) / 100))
                let segments = 12
                let filled = Int((used * Double(segments)).rounded())
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(w.kind.label)
                            .font(GameBoy.pixelFont(10, .medium))
                            .foregroundStyle(GameBoy.lcdDark)
                        Spacer()
                        Text(w.hasReset(now: now)
                             ? L10n.text("满额可用")
                             : L10n.text("已用 \(Int(w.usedPercent))%"))
                            .font(GameBoy.pixelFont(10, .bold))
                            .foregroundStyle(GameBoy.lcdInk)
                    }
                    // 分格 RPG 像素血条
                    HStack(spacing: 2) {
                        ForEach(0..<segments, id: \.self) { idx in
                            Rectangle()
                                .fill(idx < filled ? GameBoy.lcdInk : GameBoy.lcdLightest)
                                .overlay(Rectangle().strokeBorder(GameBoy.lcdInk, lineWidth: 1))
                                .frame(height: 8)
                        }
                    }
                    Text(w.hasReset(now: now)
                         ? L10n.text("已重置 · 随时可用")
                         : L10n.text("还能用 \(QuotaFormat.duration(w.remaining(now: now))) · \(QuotaFormat.resetClock(w.resetsAt)) 重置"))
                        .font(GameBoy.pixelFont(9, .medium))
                        .foregroundStyle(GameBoy.lcdDark)
                }
            }
        }
        .padding(10)
        .modifier(GameBoyPixelSurface(fill: GameBoy.lcdLightest.opacity(0.9)))
    }

    private var healthCard: some View {
        let h = ComputerHealth.evaluate(system)
        return HStack(spacing: 10) {
            GameBoyHeartGlyph(size: 16, fill: h.level == .good ? GameBoy.lcdInk : GameBoy.batteryRed)
            VStack(alignment: .leading, spacing: 2) {
                Text(h.title)
                    .font(GameBoy.pixelFont(11, .bold))
                    .foregroundStyle(GameBoy.lcdInk)
                Text(h.detail)
                    .font(GameBoy.pixelFont(9.5, .medium))
                    .foregroundStyle(GameBoy.lcdDark)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            HStack(spacing: 8) {
                statCol("CPU", "\(Int((system.cpu.totalUsage * 100).rounded()))%")
                statCol("MEM", "\(Int((system.memory.usageRatio * 100).rounded()))%")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .modifier(GameBoyPixelSurface(fill: GameBoy.lcdLight.opacity(0.85)))
    }

    private func statCol(_ k: String, _ v: String) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(k).font(GameBoy.pixelFont(8, .bold)).foregroundStyle(GameBoy.lcdDark)
            Text(v).font(GameBoy.pixelFont(11, .black)).foregroundStyle(GameBoy.lcdInk)
        }
    }
}
