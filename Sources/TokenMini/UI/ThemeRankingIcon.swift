import SwiftUI

/// Bespoke, theme-matched vector emblem for the Leaderboard ("消耗排行") entry across all themes.
/// Replaces generic plain-text placeholders with iconography tailored to each skin's visual DNA.
struct ThemeRankingIcon: View {
    let theme: AppTheme
    var size: CGFloat = 32

    var body: some View {
        switch theme {
        case .klein:
            kleinEmblem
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

    /// Klein (Sci-Fi Frosted Glass): Frosted crystal squircle with illuminated International
    /// Klein Blue & starlight-white ascending prism podium and specular glass rim.
    private var kleinEmblem: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        return ZStack {
            shape.fill(
                LinearGradient(
                    colors: [
                        Color(red: 14/255, green: 34/255, blue: 88/255).opacity(0.90),
                        Color(red: 6/255, green: 14/255, blue: 38/255).opacity(0.95),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Klein.ice.opacity(0.38), Klein.klein.opacity(0.25), .clear],
                        center: .center,
                        startRadius: 1,
                        endRadius: size * 0.48
                    )
                )
            Canvas { ctx, sz in
                let barW = sz.width * 0.145
                let gap = sz.width * 0.08
                let totalW = barW * 3 + gap * 2
                let startX = (sz.width - totalW) / 2
                let baseY = sz.height * 0.78

                let bars: [(CGFloat, Color)] = [
                    (sz.height * 0.30, Klein.iceLight.opacity(0.75)),
                    (sz.height * 0.48, Klein.text),
                    (sz.height * 0.22, Klein.ice.opacity(0.60)),
                ]
                for (i, item) in bars.enumerated() {
                    let x = startX + CGFloat(i) * (barW + gap)
                    let rect = CGRect(x: x, y: baseY - item.0, width: barW, height: item.0)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: barW * 0.38), with: .color(item.1))
                }
                // Luminous ice-cyan starlight diamond above #1 bar
                let midX = startX + barW + gap + barW / 2
                let topY = baseY - bars[1].0 - 4.8
                var diamond = Path()
                diamond.move(to: CGPoint(x: midX, y: topY - 2.6))
                diamond.addLine(to: CGPoint(x: midX + 2.4, y: topY))
                diamond.addLine(to: CGPoint(x: midX, y: topY + 2.6))
                diamond.addLine(to: CGPoint(x: midX - 2.4, y: topY))
                diamond.closeSubpath()
                ctx.fill(diamond, with: .color(Klein.ice))
            }
            shape.strokeBorder(
                LinearGradient(
                    colors: [Klein.iceLight.opacity(0.65), Color.white.opacity(0.14), Klein.kleinBright.opacity(0.45)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1
            )
        }
        .frame(width: size, height: size)
        .shadow(color: Klein.kleinBright.opacity(0.35), radius: 5, y: 1)
        .accessibilityHidden(true)
    }

    /// Prism: Sharp geometric 3-bar ascending podium echoing TokenMini's 3-bar BrandMark.
    private var prismEmblem: some View {
        let shape = RoundedRectangle(cornerRadius: Prism.controlRadius + 1, style: .continuous)
        return ZStack {
            shape.fill(Prism.panelHi)
            Canvas { ctx, sz in
                let barW = sz.width * 0.145
                let gap = sz.width * 0.085
                let totalW = barW * 3 + gap * 2
                let startX = (sz.width - totalW) / 2
                let baseY = sz.height * 0.77

                let heights: [(CGFloat, Color)] = [
                    (sz.height * 0.30, Prism.silver.opacity(0.65)),  // #2
                    (sz.height * 0.48, Prism.mint),                   // #1 peak
                    (sz.height * 0.22, Prism.silver.opacity(0.45)),  // #3
                ]
                for (i, item) in heights.enumerated() {
                    let x = startX + CGFloat(i) * (barW + gap)
                    let rect = CGRect(x: x, y: baseY - item.0, width: barW, height: item.0)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(item.1))
                }
                // Signal peak dot above #1 bar
                let dotR: CGFloat = 1.8
                let midX = startX + barW + gap + barW / 2
                let dotRect = CGRect(x: midX - dotR, y: baseY - heights[1].0 - 5.2, width: dotR * 2, height: dotR * 2)
                ctx.fill(Path(ellipseIn: dotRect), with: .color(Prism.mint))
            }
            shape.strokeBorder(Prism.mint.opacity(0.45), lineWidth: 1)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// HUD: Cyan telemetry podium inside corner-cut frame.
    private var hudEmblem: some View {
        ZStack {
            CutCorner(cut: 5).fill(HUD.cyan.opacity(0.10))
            Image(systemName: "chart.bar.fill")
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(HUD.cyan)
            CutCorner(cut: 5).stroke(HUD.cyan.opacity(0.5), lineWidth: 1)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// LED: Glowing amber dot-matrix crown emblem.
    private var ledEmblem: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return ZStack {
            shape.fill(LED.bg)
            Image(systemName: "trophy.fill")
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(LED.amber)
                .shadow(color: LED.amber.opacity(0.65), radius: 4)
            shape.strokeBorder(LED.amber.opacity(0.4), lineWidth: 1)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// Classic: Refined native macOS medallion.
    private var classicEmblem: some View {
        ZStack {
            Circle().fill(Color.accentColor.opacity(0.12))
            Image(systemName: "trophy.fill")
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(Color.accentColor)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
