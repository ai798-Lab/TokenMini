import SwiftUI

/// Bespoke, theme-matched vector emblem for the Leaderboard ("消耗排行") entry across all five themes.
/// Each skin uses its own custom Canvas geometry so every theme has a distinct, cohesive icon design.
struct ThemeRankingIcon: View {
    let theme: AppTheme
    var size: CGFloat = 32

    var body: some View {
        switch theme {
        case .klein:
            kleinEmblem
        case .gameboy:
            GameBoyRankingEmblem(size: size)
        case .walkman:
            WalkmanRankingEmblem(size: size)
        case .popart:
            PopArtRankingEmblem(size: size)
        case .prism:
            prismEmblem
        case .hud:
            hudEmblem
        case .led:
            ledEmblem
        case .classic:
            classicEmblem
        }
    }

    /// Klein (克莱因 · 极光玻璃): Frosted cobalt glass squircle with continuous Möbius infinity
    /// ribbon, crystalline zenith star, and specular rim.
    private var kleinEmblem: some View {
        KleinRankingEmblem(size: size)
    }

    /// Prism (Prism 光核): Precision dark chassis with 3-bar ascending telemetry podium echoing
    /// TokenMini's 3-bar BrandMark, luminous mint #1 pillar, and apex signal dot.
    private var prismEmblem: some View {
        let shape = RoundedRectangle(cornerRadius: Prism.controlRadius + 1, style: .continuous)
        return ZStack {
            shape.fill(
                LinearGradient(
                    colors: [Prism.panelHi, Prism.panel],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            Canvas { ctx, sz in
                let barW = sz.width * 0.145
                let gap = sz.width * 0.085
                let totalW = barW * 3 + gap * 2
                let startX = (sz.width - totalW) / 2
                let baseY = sz.height * 0.78

                // Subtle telemetry baseline
                var baseLine = Path()
                baseLine.move(to: CGPoint(x: startX - 2, y: baseY + 1.5))
                baseLine.addLine(to: CGPoint(x: startX + totalW + 2, y: baseY + 1.5))
                ctx.stroke(baseLine, with: .color(Prism.mint.opacity(0.28)), lineWidth: 1)

                let heights: [(CGFloat, Color)] = [
                    (sz.height * 0.28, Prism.silver.opacity(0.68)),  // #2
                    (sz.height * 0.46, Prism.mint),                  // #1 peak
                    (sz.height * 0.20, Prism.silver.opacity(0.45)),  // #3
                ]
                for (i, item) in heights.enumerated() {
                    let x = startX + CGFloat(i) * (barW + gap)
                    let rect = CGRect(x: x, y: baseY - item.0, width: barW, height: item.0)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(item.1))
                }
                // Signal peak dot above #1 bar
                let dotR: CGFloat = max(1.6, sz.width * 0.056)
                let midX = startX + barW + gap + barW / 2
                let dotRect = CGRect(
                    x: midX - dotR,
                    y: baseY - heights[1].0 - dotR * 2 - 2.2,
                    width: dotR * 2,
                    height: dotR * 2
                )
                ctx.fill(Path(ellipseIn: dotRect), with: .color(Prism.mint))
            }
            shape.strokeBorder(Prism.mint.opacity(0.48), lineWidth: 1)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// HUD (HUD 科幻): Corner-cut tactical FUI frame with cyan bracket reticles, ascending
    /// telemetry bars, and a luminous apex crosshair node.
    private var hudEmblem: some View {
        ZStack {
            CutCorner(cut: 6).fill(HUD.cyan.opacity(0.10))
            Canvas { ctx, sz in
                let w = sz.width
                let h = sz.height
                let pad = w * 0.16

                // Tactical horizontal gridline
                var grid = Path()
                grid.move(to: CGPoint(x: pad, y: h * 0.76))
                grid.addLine(to: CGPoint(x: w - pad, y: h * 0.76))
                ctx.stroke(grid, with: .color(HUD.cyan.opacity(0.35)), lineWidth: 0.9)

                // Stepped telemetry bars (#2, #1, #3)
                let barW = w * 0.13
                let gap = w * 0.08
                let totalW = barW * 3 + gap * 2
                let startX = (w - totalW) / 2
                let baseY = h * 0.75
                let bars: [(CGFloat, Color)] = [
                    (h * 0.26, HUD.cyan.opacity(0.55)),
                    (h * 0.44, HUD.cyan),
                    (h * 0.18, HUD.cyan.opacity(0.42)),
                ]
                for (i, bar) in bars.enumerated() {
                    let x = startX + CGFloat(i) * (barW + gap)
                    let rect = CGRect(x: x, y: baseY - bar.0, width: barW, height: bar.0)
                    ctx.fill(Path(rect), with: .color(bar.1))
                }

                // Target diamond above #1 bar
                let cx = w / 2
                let cy = baseY - bars[1].0 - h * 0.10
                let r = w * 0.065
                var diamond = Path()
                diamond.move(to: CGPoint(x: cx, y: cy - r))
                diamond.addLine(to: CGPoint(x: cx + r, y: cy))
                diamond.addLine(to: CGPoint(x: cx, y: cy + r))
                diamond.addLine(to: CGPoint(x: cx - r, y: cy))
                diamond.closeSubpath()
                ctx.fill(diamond, with: .color(HUD.green))
            }
            CutCorner(cut: 6).stroke(HUD.cyan.opacity(0.52), lineWidth: 1)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// LED (LED 仪表): Deep-black instrument bezel with a 5×5 amber dot-matrix display
    /// illuminating a glowing podium & crown pattern.
    private var ledEmblem: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return ZStack {
            shape.fill(Color.black.opacity(0.9))
            Canvas { ctx, sz in
                // 5x5 dot-matrix pattern: glowing amber crown/podium
                let pattern: [[Int]] = [
                    [0, 0, 1, 0, 0],
                    [0, 0, 1, 0, 0],
                    [1, 0, 1, 0, 0],
                    [1, 0, 1, 0, 1],
                    [1, 1, 1, 1, 1],
                ]
                let rows = 5
                let cols = 5
                let inset = sz.width * 0.17
                let usableW = sz.width - inset * 2
                let usableH = sz.height - inset * 2
                let stepX = usableW / CGFloat(cols - 1)
                let stepY = usableH / CGFloat(rows - 1)
                let dotD = max(2.2, sz.width * 0.095)

                for r in 0..<rows {
                    for c in 0..<cols {
                        let x = inset + CGFloat(c) * stepX - dotD / 2
                        let y = inset + CGFloat(r) * stepY - dotD / 2
                        let rect = CGRect(x: x, y: y, width: dotD, height: dotD)
                        let lit = pattern[r][c] == 1
                        let color: Color = lit
                            ? (r == 0 ? LED.green : LED.amber)
                            : LED.amber.opacity(0.14)
                        ctx.fill(Path(ellipseIn: rect), with: .color(color))
                    }
                }
            }
            .shadow(color: LED.amber.opacity(0.45), radius: 2.5)
            shape.strokeBorder(LED.amber.opacity(0.42), lineWidth: 1)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// Classic (经典): Native macOS squircle medallion with soft accent-tinted gradient,
    /// stepped 3-column podium bars, and a crisp apex star crest.
    private var classicEmblem: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        return ZStack {
            shape.fill(
                LinearGradient(
                    colors: [Color.accentColor.opacity(0.18), Color.accentColor.opacity(0.08)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            Canvas { ctx, sz in
                let barW = sz.width * 0.15
                let gap = sz.width * 0.08
                let totalW = barW * 3 + gap * 2
                let startX = (sz.width - totalW) / 2
                let baseY = sz.height * 0.77

                let heights: [(CGFloat, Double)] = [
                    (sz.height * 0.28, 0.55),
                    (sz.height * 0.44, 1.00),
                    (sz.height * 0.21, 0.42),
                ]
                for (i, item) in heights.enumerated() {
                    let x = startX + CGFloat(i) * (barW + gap)
                    let rect = CGRect(x: x, y: baseY - item.0, width: barW, height: item.0)
                    ctx.fill(
                        Path(roundedRect: rect, cornerRadius: 2),
                        with: .color(Color.accentColor.opacity(item.1))
                    )
                }

                // Subtle rounded crown arc above #1 column
                let midX = sz.width / 2
                let arcY = baseY - heights[1].0 - sz.height * 0.085
                var arc = Path()
                arc.addArc(
                    center: CGPoint(x: midX, y: arcY + 2.5),
                    radius: sz.width * 0.11,
                    startAngle: .degrees(210),
                    endAngle: .degrees(330),
                    clockwise: false
                )
                ctx.stroke(
                    arc,
                    with: .color(Color.accentColor),
                    style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
                )
            }
            shape.strokeBorder(Color.accentColor.opacity(0.32), lineWidth: 0.9)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
