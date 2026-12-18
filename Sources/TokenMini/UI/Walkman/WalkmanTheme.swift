import SwiftUI
import AppKit

/// 透明随身听 · Walkman（90 年代透明烟熏聚碳酸酯外壳 × 裸露 PCB 电路板、排线、螺丝与机械磁带仓）。
/// 核心质感：每个模块都是半透明注塑亚克力壳体，直接透出底层主板走线、排线、焊点与金属螺丝。
enum Walkman {
    static let bg          = Color(red: 14/255,  green: 16/255,  blue: 20/255)  // #0E1014 内部深炭主板底
    static let shell       = Color(red: 28/255,  green: 33/255,  blue: 41/255)  // #1C2129 烟熏透明外壳
    static let panel       = Color(red: 36/255,  green: 42/255,  blue: 52/255)  // #242A34 亚克力高亮面
    static let orange      = Color(red: 255/255, green: 96/255,  blue: 36/255)  // #FF6024 索尼随身听橙
    static let orangeSoft  = Color(red: 255/255, green: 158/255, blue: 92/255)  // #FF9E5C 暖琥珀指示光
    static let tealLCD     = Color(red: 78/255,  green: 214/255, blue: 196/255) // #4ED6C4 复古荧光液晶青
    static let copper      = Color(red: 204/255, green: 138/255, blue: 82/255)  // #CC8A52 铜箔走线与排线
    static let pcbGold     = Color(red: 214/255, green: 176/255, blue: 102/255) // #D6B066 沉金焊盘
    static let chrome      = Color(red: 238/255, green: 242/255, blue: 248/255) // #EEF2F8 拉丝金属白
    static let secondary   = Color(red: 162/255, green: 172/255, blue: 186/255) // #A2ACBA 丝印浅灰
    static let line        = Color.white.opacity(0.20)

    static let contentInset: CGFloat = 13
    static let radius: CGFloat = 13

    static let series: [Color] = [
        orange,
        tealLCD,
        pcbGold,
        Color(red: 156/255, green: 170/255, blue: 192/255),
        Color(red: 244/255, green: 122/255, blue: 112/255),
        copper,
    ]
}

@MainActor
private enum WalkmanArtwork {
    static let deck: NSImage? = {
        if let url = Bundle.main.url(forResource: "WalkmanDeck", withExtension: "jpg"),
           let img = NSImage(contentsOf: url) {
            return img
        }
        let devPath = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Resources/Walkman/WalkmanDeck.jpg")
        return NSImage(contentsOf: devPath)
    }()
}

// MARK: - 裸露内部主板、橙色扁平排线与 SMD 元器件底板（透过每个透明模块可见）

struct WalkmanBackdrop: View {
    var body: some View {
        ZStack {
            // 深炭黑磨砂 PCB 基板
            LinearGradient(
                colors: [Color(red: 22/255, green: 25/255, blue: 31/255), Walkman.bg, Color(red: 18/255, green: 21/255, blue: 27/255)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // 内部橙色排线、走线矩阵、IC 芯片、SMD 贴片电容与沉金过孔
            Canvas { ctx, size in
                let w = size.width
                let h = size.height

                // 1. 贯穿上下模块的半透明橙铜色扁平排线（Flex Ribbon Cable）
                let ribbonX = w * 0.14
                let ribbonW: CGFloat = 24
                let ribbonRect = CGRect(x: ribbonX, y: 0, width: ribbonW, height: h)
                ctx.fill(Path(ribbonRect), with: .color(Walkman.copper.opacity(0.11)))
                for i in 0..<5 {
                    let lx = ribbonX + 4 + CGFloat(i) * 4
                    var conductor = Path()
                    conductor.move(to: CGPoint(x: lx, y: 0))
                    conductor.addLine(to: CGPoint(x: lx, y: h))
                    ctx.stroke(conductor, with: .color(Walkman.copper.opacity(0.22)), lineWidth: 1.0)
                }

                // 2. 精密 45° PCB 沉金走线网络
                var traces = Path()
                let paths: [[CGPoint]] = [
                    [CGPoint(x: w * 0.34, y: 0), CGPoint(x: w * 0.34, y: h * 0.18), CGPoint(x: w * 0.48, y: h * 0.24), CGPoint(x: w * 0.48, y: h * 0.56), CGPoint(x: w * 0.68, y: h * 0.64), CGPoint(x: w * 0.68, y: h)],
                    [CGPoint(x: w * 0.84, y: 0), CGPoint(x: w * 0.84, y: h * 0.32), CGPoint(x: w * 0.72, y: h * 0.39), CGPoint(x: w * 0.72, y: h * 0.76), CGPoint(x: w * 0.86, y: h * 0.83), CGPoint(x: w * 0.86, y: h)],
                    [CGPoint(x: 0, y: h * 0.42), CGPoint(x: w * 0.28, y: h * 0.42), CGPoint(x: w * 0.36, y: h * 0.48), CGPoint(x: w, y: h * 0.48)],
                    [CGPoint(x: 0, y: h * 0.74), CGPoint(x: w * 0.42, y: h * 0.74), CGPoint(x: w * 0.50, y: h * 0.80), CGPoint(x: w, y: h * 0.80)],
                ]
                for poly in paths {
                    for (i, pt) in poly.enumerated() {
                        if i == 0 { traces.move(to: pt) } else { traces.addLine(to: pt) }
                    }
                }
                ctx.stroke(traces, with: .color(Walkman.pcbGold.opacity(0.18)), lineWidth: 1.1)

                // 3. 主板 IC 封装块与金属引脚
                let chips = [
                    CGRect(x: w * 0.64, y: h * 0.26, width: 34, height: 34),
                    CGRect(x: w * 0.28, y: h * 0.54, width: 42, height: 26),
                    CGRect(x: w * 0.68, y: h * 0.68, width: 30, height: 30),
                ]
                for chip in chips {
                    ctx.fill(Path(roundedRect: chip, cornerRadius: 2), with: .color(Color.black.opacity(0.45)))
                    ctx.stroke(Path(roundedRect: chip, cornerRadius: 2), with: .color(Color.white.opacity(0.14)), lineWidth: 0.9)
                    // 芯片金属针脚
                    let count = 5
                    for i in 0..<count {
                        let px = chip.minX + 5 + CGFloat(i) * ((chip.width - 10) / CGFloat(count - 1))
                        ctx.fill(Path(CGRect(x: px - 1, y: chip.minY - 3, width: 2, height: 3)), with: .color(Walkman.chrome.opacity(0.22)))
                        ctx.fill(Path(CGRect(x: px - 1, y: chip.maxY, width: 2, height: 3)), with: .color(Walkman.chrome.opacity(0.22)))
                    }
                }

                // 4. 沉金过孔圆环与微 SMD 焊盘
                let vias = [
                    CGPoint(x: w * 0.48, y: h * 0.24),
                    CGPoint(x: w * 0.72, y: h * 0.39),
                    CGPoint(x: w * 0.36, y: h * 0.48),
                    CGPoint(x: w * 0.68, y: h * 0.64),
                    CGPoint(x: w * 0.50, y: h * 0.80),
                    CGPoint(x: w * 0.86, y: h * 0.83),
                ]
                for pt in vias {
                    ctx.stroke(Path(ellipseIn: CGRect(x: pt.x - 4.5, y: pt.y - 4.5, width: 9, height: 9)), with: .color(Walkman.pcbGold.opacity(0.32)), lineWidth: 1.4)
                    ctx.fill(Path(ellipseIn: CGRect(x: pt.x - 1.8, y: pt.y - 1.8, width: 3.6, height: 3.6)), with: .color(Color.black.opacity(0.7)))
                }

                // 5. 微妙的丝印元件标号
                let marks: [(String, CGPoint)] = [
                    ("C14", CGPoint(x: w * 0.56, y: h * 0.21)),
                    ("U03", CGPoint(x: w * 0.66, y: h * 0.24)),
                    ("TP-A", CGPoint(x: w * 0.22, y: h * 0.44)),
                    ("R08", CGPoint(x: w * 0.78, y: h * 0.63)),
                ]
                for (txt, pt) in marks {
                    let resolved = ctx.resolve(
                        Text(txt)
                            .font(.system(size: 7.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.18))
                    )
                    ctx.draw(resolved, at: pt, anchor: .topLeading)
                }
            }
            .allowsHitTesting(false)

            // 内部微弱暖琥珀指示光晕 + 透明亚克力表层冷光漫反射
            RadialGradient(
                colors: [Walkman.orange.opacity(0.12), .clear],
                center: UnitPoint(x: 0.82, y: 0.14),
                startRadius: 10,
                endRadius: 210
            )
            .allowsHitTesting(false)
        }
    }
}

/// 真正的透明注塑亚克力模块：双层折射倒角边 + 半透明烟熏冰雾 + 斜向塑料反光 + 隐约透出底层排线/电路 + 四角微螺丝。
struct WalkmanShellSurface: ViewModifier {
    var radius: CGFloat = Walkman.radius
    var showScrews: Bool = true

    func body(content: Content) -> some View {
        let outer = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let inner = RoundedRectangle(cornerRadius: max(4, radius - 3), style: .continuous)
        content
            .background {
                ZStack {
                    // 半透明烟熏水晶亚克力底（故意保持高透光率，让底层 PCB 排线和芯片透出来）
                    outer.fill(.ultraThinMaterial.opacity(0.42))
                    outer.fill(
                        LinearGradient(
                            colors: [
                                Color(red: 220/255, green: 232/255, blue: 248/255).opacity(0.12),
                                Color(red: 18/255,  green: 22/255,  blue: 29/255).opacity(0.46),
                                Color(red: 210/255, green: 224/255, blue: 244/255).opacity(0.06),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    // 亚克力斜向玻璃反光带
                    GeometryReader { geo in
                        Path { p in
                            p.move(to: CGPoint(x: geo.size.width * 0.08, y: 0))
                            p.addLine(to: CGPoint(x: geo.size.width * 0.24, y: 0))
                            p.addLine(to: CGPoint(x: geo.size.width * 0.04, y: geo.size.height))
                            p.addLine(to: CGPoint(x: -geo.size.width * 0.08, y: geo.size.height))
                            p.closeSubpath()
                        }
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.10), Color.white.opacity(0.01)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    }
                    .clipShape(outer)
                    .allowsHitTesting(false)

                    // 注塑壳体 3mm 内壁二次折射边
                    inner
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.75)
                        .padding(3)
                        .allowsHitTesting(false)

                    if showScrews {
                        WalkmanCornerScrews()
                    }
                }
            }
            .overlay(
                outer.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.42),
                            Color.white.opacity(0.14),
                            Color.white.opacity(0.06),
                            Walkman.copper.opacity(0.24),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.05
                )
            )
            .shadow(color: Color.black.opacity(0.32), radius: 8, y: 4)
    }
}

private struct WalkmanCornerScrews: View {
    var body: some View {
        GeometryReader { geo in
            let inset: CGFloat = 8
            let pts = [
                CGPoint(x: inset, y: inset),
                CGPoint(x: geo.size.width - inset, y: inset),
                CGPoint(x: inset, y: geo.size.height - inset),
                CGPoint(x: geo.size.width - inset, y: geo.size.height - inset),
            ]
            Canvas { ctx, _ in
                for pt in pts {
                    let r: CGFloat = 2.6
                    let circle = CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)
                    ctx.fill(Path(ellipseIn: circle), with: .color(Color.white.opacity(0.22)))
                    ctx.stroke(Path(ellipseIn: circle), with: .color(Color.black.opacity(0.55)), lineWidth: 0.7)
                    var cross = Path()
                    cross.move(to: CGPoint(x: pt.x - 1.4, y: pt.y))
                    cross.addLine(to: CGPoint(x: pt.x + 1.4, y: pt.y))
                    cross.move(to: CGPoint(x: pt.x, y: pt.y - 1.4))
                    cross.addLine(to: CGPoint(x: pt.x, y: pt.y + 1.4))
                    ctx.stroke(cross, with: .color(Color.black.opacity(0.65)), lineWidth: 0.7)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

struct WalkmanButtonStyle: ButtonStyle {
    var prominent = false
    var size: CGFloat = 11.5

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        configuration.label
            .font(.system(size: size, weight: .semibold, design: .monospaced))
            .foregroundStyle(prominent ? Color.black : Walkman.chrome)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background {
                if prominent {
                    shape.fill(
                        LinearGradient(
                            colors: [Walkman.orangeSoft, Walkman.orange],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                } else {
                    shape.fill(.ultraThinMaterial.opacity(0.55))
                        .overlay(shape.fill(Color.white.opacity(configuration.isPressed ? 0.16 : 0.08)))
                }
            }
            .overlay(
                shape.strokeBorder(
                    prominent ? Color.white.opacity(0.45) : Color.white.opacity(0.26),
                    lineWidth: 0.9
                )
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

// MARK: - 透明随身听专属硬件图标套件

struct WalkmanHeaderMark: View {
    var size: CGFloat = 25

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        ZStack {
            shape.fill(.ultraThinMaterial.opacity(0.6))
            shape.fill(Color.white.opacity(0.08))
            Canvas { ctx, sz in
                let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
                let outer = sz.width * 0.34
                let inner = sz.width * 0.14
                ctx.stroke(
                    Path(ellipseIn: CGRect(x: c.x - outer, y: c.y - outer, width: outer * 2, height: outer * 2)),
                    with: .color(Walkman.chrome.opacity(0.92)),
                    lineWidth: 1.4
                )
                ctx.fill(
                    Path(ellipseIn: CGRect(x: c.x - inner, y: c.y - inner, width: inner * 2, height: inner * 2)),
                    with: .color(Walkman.orange)
                )
                for i in 0..<6 {
                    let a = Double(i) * 60.0 * .pi / 180.0
                    var spoke = Path()
                    spoke.move(to: CGPoint(x: c.x + cos(a) * (inner + 1), y: c.y + sin(a) * (inner + 1)))
                    spoke.addLine(to: CGPoint(x: c.x + cos(a) * (outer - 1.2), y: c.y + sin(a) * (outer - 1.2)))
                    ctx.stroke(spoke, with: .color(Walkman.chrome.opacity(0.85)), lineWidth: 1.1)
                }
            }
            shape.strokeBorder(Color.white.opacity(0.38), lineWidth: 1)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 透明随身听专属「消耗排行」透明壳 VU 电平柱徽章。
struct WalkmanRankingEmblem: View {
    var size: CGFloat = 34

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        ZStack {
            shape.fill(.ultraThinMaterial.opacity(0.55))
            shape.fill(Color.black.opacity(0.35))
            Canvas { ctx, sz in
                let barW = sz.width * 0.14
                let gap = sz.width * 0.08
                let totalW = barW * 3 + gap * 2
                let sx = (sz.width - totalW) / 2
                let baseY = sz.height * 0.78
                let segH: CGFloat = 2.6
                let segGap: CGFloat = 1.6
                let counts = [3, 5, 2]

                for (col, litCount) in counts.enumerated() {
                    let x = sx + CGFloat(col) * (barW + gap)
                    for row in 0..<5 {
                        let y = baseY - CGFloat(row + 1) * (segH + segGap)
                        let rect = CGRect(x: x, y: y, width: barW, height: segH)
                        let lit = row < litCount
                        let color: Color = !lit
                            ? Color.white.opacity(0.12)
                            : (row >= 4 ? Walkman.orange : (row >= 3 ? Walkman.orangeSoft : Walkman.tealLCD))
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 0.8), with: .color(color))
                    }
                }
            }
            shape.strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(0.42), Walkman.orange.opacity(0.55)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1
            )
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct WalkmanPortalGlyph: View {
    var size: CGFloat = 14

    var body: some View {
        Canvas { ctx, sz in
            var play = Path()
            play.move(to: CGPoint(x: sz.width * 0.22, y: sz.height * 0.18))
            play.addLine(to: CGPoint(x: sz.width * 0.80, y: sz.height * 0.50))
            play.addLine(to: CGPoint(x: sz.width * 0.22, y: sz.height * 0.82))
            play.closeSubpath()
            ctx.fill(play, with: .color(.black))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct WalkmanSlidersGlyph: View {
    var size: CGFloat = 13

    var body: some View {
        Canvas { ctx, sz in
            let w = sz.width
            let y1 = sz.height * 0.28
            let y2 = sz.height * 0.72
            var rail1 = Path()
            rail1.move(to: CGPoint(x: 1, y: y1)); rail1.addLine(to: CGPoint(x: w - 1, y: y1))
            var rail2 = Path()
            rail2.move(to: CGPoint(x: 1, y: y2)); rail2.addLine(to: CGPoint(x: w - 1, y: y2))
            ctx.stroke(rail1, with: .color(Walkman.secondary), lineWidth: 1.4)
            ctx.stroke(rail2, with: .color(Walkman.secondary), lineWidth: 1.4)

            ctx.fill(Path(roundedRect: CGRect(x: w * 0.56, y: y1 - 2.6, width: 3.6, height: 5.2), cornerRadius: 1), with: .color(Walkman.orange))
            ctx.fill(Path(roundedRect: CGRect(x: w * 0.24, y: y2 - 2.6, width: 3.6, height: 5.2), cornerRadius: 1), with: .color(Walkman.chrome))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct WalkmanArrowGlyph: View {
    var size: CGFloat = 11
    var color: Color = Walkman.orange

    var body: some View {
        Canvas { ctx, sz in
            let m = sz.width * 0.20
            var p = Path()
            p.move(to: CGPoint(x: m, y: sz.height - m))
            p.addLine(to: CGPoint(x: sz.width - m, y: m))
            p.move(to: CGPoint(x: sz.width * 0.40, y: m))
            p.addLine(to: CGPoint(x: sz.width - m, y: m))
            p.addLine(to: CGPoint(x: sz.width - m, y: sz.height * 0.60))
            ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 1.45, lineCap: .square, lineJoin: .miter))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct WalkmanToolGlyph: View {
    let tool: ToolKind
    var size: CGFloat = 16

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.08))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.9))
            Canvas { ctx, sz in
                let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
                let r = sz.width * 0.25
                if tool == .claude {
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(Walkman.orange))
                } else {
                    ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(Walkman.tealLCD), lineWidth: 1.5)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - 实拍微距透明磁带机仓 Hero 主卡

private struct WalkmanCassetteHero: View {
    let tokenText: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        ZStack(alignment: .leading) {
            // 透明聚碳酸酯磁带机微距实拍艺术图
            if let img = WalkmanArtwork.deck {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 136)
                    .clipped()
                    .overlay(
                        LinearGradient(
                            colors: [
                                Color(red: 12/255, green: 14/255, blue: 18/255).opacity(0.92),
                                Color(red: 12/255, green: 14/255, blue: 18/255).opacity(0.55),
                                Color.clear,
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
            } else {
                WalkmanBackdrop()
                    .frame(height: 136)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Text("SIDE A")
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Walkman.orange, in: RoundedRectangle(cornerRadius: 3))
                    Text("CLEAR EDITION")
                        .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Walkman.chrome.opacity(0.75))
                }
                Spacer(minLength: 0)
                Text(L10n.text("今日 Token"))
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(Walkman.secondary)
                Text(tokenText)
                    .font(.system(size: 29, weight: .bold, design: .monospaced))
                    .foregroundStyle(Walkman.chrome)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .shadow(color: .black.opacity(0.6), radius: 6, y: 1)
                Text(L10n.text("输入、输出与缓存的合计"))
                    .font(.system(size: 9.5))
                    .foregroundStyle(Walkman.secondary)
            }
            .padding(14)
        }
        .frame(height: 136)
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(0.48), Color.white.opacity(0.14), Walkman.copper.opacity(0.32)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.1
            )
        )
        .shadow(color: .black.opacity(0.42), radius: 10, y: 4)
    }
}

// MARK: - 透明随身听浮窗主视图

struct WalkmanPopoverView: View {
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
            WalkmanBackdrop()
            VStack(spacing: 0) {
                header
                deckTabs
                    .padding(.horizontal, Walkman.contentInset)
                    .padding(.top, 9)
                    .padding(.bottom, 8)
                UpdateNoticeView()
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 11) {
                        switch page {
                        case .overview:
                            WalkmanSimpleHomeView()
                            rankingEntryCard
                        case .system:
                            ClassicSystemPanelView()
                                .padding(.vertical, 6)
                                .modifier(WalkmanShellSurface())
                        case .ai:
                            ClassicAIPanelView()
                                .padding(.vertical, 6)
                                .modifier(WalkmanShellSurface())
                        case .skills:
                            ClassicSkillsPanelView()
                                .padding(.vertical, 6)
                                .modifier(WalkmanShellSurface())
                        }
                    }
                    .padding(.horizontal, Walkman.contentInset)
                    .padding(.bottom, 16)
                    .frame(maxWidth: .infinity)
                }
                footer
            }
        }
        .frame(width: 360, height: 642)
        .foregroundStyle(Walkman.chrome)
        .preferredColorScheme(.dark)
        .tint(Walkman.orange)
    }

    private var header: some View {
        HStack(spacing: 9) {
            WalkmanHeaderMark(size: 25)
            VStack(alignment: .leading, spacing: 0) {
                Text("TOKENMINI")
                    .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                    .tracking(1.4)
                    .foregroundStyle(Walkman.chrome)
                Text("CLEAR SHELL · TAPE DECK")
                    .font(.system(size: 7.5, weight: .semibold, design: .monospaced))
                    .tracking(1.0)
                    .foregroundStyle(Walkman.orangeSoft)
            }
            Spacer(minLength: 0)
            Button { showAppearance.toggle() } label: {
                HStack(spacing: 5) {
                    WalkmanSlidersGlyph(size: 12)
                    Text(L10n.text("外观"))
                }
            }
            .buttonStyle(WalkmanButtonStyle(prominent: false, size: 10.5))
            .popover(isPresented: $showAppearance, arrowEdge: .bottom) {
                AppearanceSettingsPanel().environmentObject(quota)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial.opacity(0.45))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.20)).frame(height: 1)
        }
    }

    private var deckTabs: some View {
        HStack(spacing: 4) {
            ForEach(Page.allCases, id: \.self) { tab in
                let active = page == tab
                Button { page = tab } label: {
                    Text(L10n.lookup(tab.rawValue))
                        .font(.system(size: 11, weight: active ? .bold : .medium, design: .monospaced))
                        .foregroundStyle(active ? .black : Walkman.chrome.opacity(0.75))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            active
                                ? AnyShapeStyle(LinearGradient(colors: [Walkman.orangeSoft, Walkman.orange], startPoint: .top, endPoint: .bottom))
                                : AnyShapeStyle(Color.clear),
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(.ultraThinMaterial.opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.24), lineWidth: 1))
    }

    private var rankingEntryCard: some View {
        Button {
            AppWindowRouter.open("leaderboard")
        } label: {
            HStack(spacing: 11) {
                WalkmanRankingEmblem(size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(leaderboard.isJoined && leaderboard.profile != nil
                         ? L10n.text("消耗排行 · ") + (leaderboard.profile?.nickname ?? "")
                         : L10n.text("消耗排行"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Walkman.chrome)
                        .lineLimit(1)
                    Text(leaderboard.compactStandingSummary)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(Walkman.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                HStack(spacing: 3) {
                    Text(L10n.text("进入"))
                    WalkmanArrowGlyph(size: 10, color: Walkman.orange)
                }
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Walkman.orange)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .modifier(WalkmanShellSurface())
        }
        .buttonStyle(PressableButtonStyle())
    }

    private var footer: some View {
        VStack(spacing: 8) {
            Button {
                AppWindowRouter.open("dashboard")
            } label: {
                HStack(spacing: 8) {
                    WalkmanPortalGlyph(size: 13)
                    Text(L10n.text("打开完整的中控台"))
                    Spacer()
                    WalkmanArrowGlyph(size: 11, color: .black)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(WalkmanButtonStyle(prominent: true, size: 12))

            HStack {
                Text(usage.scanning
                     ? L10n.text("正在更新本地数据…")
                     : usage.lastScan.map { L10n.text("更新于 \($0.formatted(date: .omitted, time: .shortened))") }
                       ?? L10n.text("等待本地数据"))
                Spacer()
                Button(L10n.text("退出")) { NSApp.terminate(nil) }.buttonStyle(.plain)
            }
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(Walkman.secondary)
        }
        .padding(.horizontal, Walkman.contentInset)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial.opacity(0.5))
        .overlay(alignment: .top) {
            Rectangle().fill(Color.white.opacity(0.20)).frame(height: 1)
        }
    }
}

private struct WalkmanSimpleHomeView: View {
    @EnvironmentObject private var usage: UsageStore
    @EnvironmentObject private var quota: QuotaStore
    @EnvironmentObject private var system: SystemMonitor
    @ObservedObject private var settings = DisplaySettings.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { ctx in
            let now = ctx.date
            VStack(spacing: 11) {
                WalkmanCassetteHero(
                    tokenText: usage.lastScan == nil ? "—" : settings.tokens(usage.today.totalTokens)
                )
                spendRow
                if !quota.quotas.isEmpty {
                    VStack(spacing: 9) {
                        ForEach(quota.quotas) { q in quotaCard(q, now: now) }
                    }
                }
                CompactUsageHistoryView(accent: Walkman.orange)
                    .padding(11)
                    .modifier(WalkmanShellSurface())
                healthCard
            }
        }
    }

    private var spendRow: some View {
        HStack(spacing: 0) {
            spendCell(L10n.text("24 小时花费"), settings.currencyStr(usage.last24Hours.totalCostUSD))
            Rectangle().fill(Color.white.opacity(0.18)).frame(width: 1, height: 28)
            spendCell(L10n.text("本月花费"), settings.currencyStr(usage.thisMonth.totalCostUSD))
        }
        .padding(.vertical, 10)
        .modifier(WalkmanShellSurface())
    }

    private func spendCell(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 9.5, design: .monospaced)).foregroundStyle(Walkman.secondary)
            Text(value).font(.system(size: 16, weight: .bold, design: .monospaced)).foregroundStyle(Walkman.chrome)
        }
        .frame(maxWidth: .infinity)
    }

    private func quotaCard(_ item: ToolQuota, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                WalkmanToolGlyph(tool: item.tool, size: 17)
                Text(item.tool.label).font(.system(size: 12, weight: .semibold)).foregroundStyle(Walkman.chrome)
                if let plan = item.plan {
                    Text(plan.uppercased())
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(Walkman.orangeSoft)
                        .padding(.horizontal, 5).padding(.vertical, 1.5)
                        .background(Walkman.orange.opacity(0.16), in: RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Walkman.orange.opacity(0.35), lineWidth: 0.7))
                }
                Spacer()
                Text("TAPE")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(Walkman.secondary)
            }
            ForEach(item.windows) { w in
                let used = min(1, max(0, w.effectiveUsed(now: now) / 100))
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(w.kind.label).font(.system(size: 10.5)).foregroundStyle(Walkman.secondary)
                        Spacer()
                        Text(w.hasReset(now: now) ? L10n.text("满额可用") : L10n.text("已用 \(Int(w.usedPercent))%"))
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(used >= 0.85 ? Walkman.orange : Walkman.tealLCD)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.black.opacity(0.45))
                                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.white.opacity(0.20), lineWidth: 0.8))
                            RoundedRectangle(cornerRadius: 3)
                                .fill(LinearGradient(colors: [Walkman.tealLCD, Walkman.orange], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(4, geo.size.width * used))
                            HStack {
                                ForEach(0..<9, id: \.self) { _ in
                                    Spacer()
                                    Rectangle().fill(Color.white.opacity(0.25)).frame(width: 1, height: 4)
                                }
                                Spacer()
                            }
                        }
                    }
                    .frame(height: 8)
                    Text(w.hasReset(now: now)
                         ? L10n.text("已重置 · 随时可用")
                         : L10n.text("还能用 \(QuotaFormat.duration(w.remaining(now: now))) · \(QuotaFormat.resetClock(w.resetsAt)) 重置"))
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(Walkman.secondary)
                }
            }
        }
        .padding(11)
        .modifier(WalkmanShellSurface())
    }

    private var healthCard: some View {
        let h = ComputerHealth.evaluate(system)
        return HStack(spacing: 10) {
            Circle()
                .fill(h.level == .good ? Walkman.tealLCD : Walkman.orange)
                .frame(width: 8, height: 8)
                .shadow(color: (h.level == .good ? Walkman.tealLCD : Walkman.orange).opacity(0.85), radius: 3)
            VStack(alignment: .leading, spacing: 2) {
                Text(h.title).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Walkman.chrome)
                Text(h.detail).font(.system(size: 10)).foregroundStyle(Walkman.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            HStack(spacing: 9) {
                stat("CPU", "\(Int((system.cpu.totalUsage * 100).rounded()))%")
                stat("MEM", "\(Int((system.memory.usageRatio * 100).rounded()))%")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .modifier(WalkmanShellSurface())
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(label).font(.system(size: 8.5, weight: .bold, design: .monospaced)).foregroundStyle(Walkman.secondary)
            Text(value).font(.system(size: 11.5, weight: .bold, design: .monospaced)).foregroundStyle(Walkman.chrome)
        }
    }
}
