import SwiftUI

/// Dedicated continuous-ribbon glass iconography for the Klein (克莱因 · 莫比乌斯玻璃) theme.
/// Every glyph shares the same calm, architectural thin-stroke curve language so nothing feels
/// borrowed from Prism, HUD, or generic system icons.

/// Mathematical continuous infinity / Möbius ribbon vector mark.
struct KleinMobiusGlyph: View {
    var size: CGFloat = 20
    var primary: Color = .white
    var secondary: Color = Klein.cobaltGlow

    var body: some View {
        Canvas { ctx, sz in
            let w = sz.width
            let h = sz.height
            let cx = w / 2
            let cy = h / 2
            let rx = w * 0.39
            let ry = h * 0.25

            func lemniscate(steps: Int) -> [CGPoint] {
                (0...steps).map { i in
                    let t = Double(i) / Double(steps) * 2.0 * .pi
                    let denom = 1.0 + sin(t) * sin(t)
                    let x = cx + CGFloat(cos(t) / denom) * rx
                    let y = cy + CGFloat(sin(t) * cos(t) / denom) * (ry * 2.0)
                    return CGPoint(x: x, y: y)
                }
            }

            let pts = lemniscate(steps: 72)
            var ribbon = Path()
            for (idx, pt) in pts.enumerated() {
                if idx == 0 { ribbon.move(to: pt) } else { ribbon.addLine(to: pt) }
            }
            ribbon.closeSubpath()

            // Soft under-ribbon Klein blue luminous body
            ctx.stroke(
                ribbon,
                with: .linearGradient(
                    Gradient(colors: [secondary, Klein.klein, secondary.opacity(0.85)]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: w, y: h)
                ),
                style: StrokeStyle(lineWidth: max(2.2, size * 0.16), lineCap: .round, lineJoin: .round)
            )

            // Crisp specular highlight filament along the upper edge of the twist
            var highlight = Path()
            for idx in 0...36 {
                let pt = pts[idx]
                let shifted = CGPoint(x: pt.x, y: pt.y - size * 0.025)
                if idx == 0 { highlight.move(to: shifted) } else { highlight.addLine(to: shifted) }
            }
            ctx.stroke(
                highlight,
                with: .linearGradient(
                    Gradient(colors: [primary.opacity(0.95), primary.opacity(0.25)]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: w, y: h)
                ),
                style: StrokeStyle(lineWidth: max(0.9, size * 0.065), lineCap: .round, lineJoin: .round)
            )
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Bespoke glass-framed Möbius infinity emblem for the Klein header brand mark.
struct KleinHeaderMark: View {
    var size: CGFloat = 26

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
        ZStack {
            shape.fill(
                LinearGradient(
                    colors: [Klein.klein, Klein.cobaltDeep],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            KleinMobiusGlyph(size: size * 0.72, primary: .white, secondary: Klein.periwinkle)
            shape.strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(0.45), Color.white.opacity(0.08)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 0.9
            )
        }
        .frame(width: size, height: size)
    }
}

/// Bespoke frosted-glass Möbius & Zenith Star crest for the Leaderboard ("消耗排行") card.
struct KleinRankingEmblem: View {
    var size: CGFloat = 34

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
        ZStack {
            shape.fill(
                LinearGradient(
                    colors: [
                        Klein.klein.opacity(0.82),
                        Color(red: 9/255, green: 20/255, blue: 62/255).opacity(0.95),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            // Soft internal glass diffusion glow
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Klein.cobaltGlow.opacity(0.45), .clear],
                        center: .top,
                        startRadius: 1,
                        endRadius: size * 0.55
                    )
                )
            Canvas { ctx, sz in
                let cx = sz.width / 2
                let cy = sz.height * 0.58
                let rx = sz.width * 0.30
                let ry = sz.height * 0.16

                // Lower Möbius orbital ribbon
                var loop = Path()
                for i in 0...60 {
                    let t = Double(i) / 60.0 * 2.0 * .pi
                    let denom = 1.0 + sin(t) * sin(t)
                    let x = cx + CGFloat(cos(t) / denom) * rx
                    let y = cy + CGFloat(sin(t) * cos(t) / denom) * (ry * 2.0)
                    if i == 0 { loop.move(to: CGPoint(x: x, y: y)) }
                    else { loop.addLine(to: CGPoint(x: x, y: y)) }
                }
                loop.closeSubpath()
                ctx.stroke(
                    loop,
                    with: .linearGradient(
                        Gradient(colors: [Color.white.opacity(0.92), Klein.periwinkle.opacity(0.72)]),
                        startPoint: CGPoint(x: cx - rx, y: cy),
                        endPoint: CGPoint(x: cx + rx, y: cy)
                    ),
                    style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round)
                )

                // Crystalline 4-point zenith star hovering above the loop
                let sy = sz.height * 0.28
                let outer: CGFloat = sz.width * 0.14
                let inner: CGFloat = sz.width * 0.045
                var star = Path()
                for i in 0..<8 {
                    let a = (Double(i) * 45.0 - 90.0) * .pi / 180.0
                    let r = i.isMultiple(of: 2) ? outer : inner
                    let pt = CGPoint(x: cx + cos(a) * r, y: sy + sin(a) * r)
                    if i == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
                }
                star.closeSubpath()
                ctx.fill(star, with: .color(.white))
            }
            shape.strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(0.45), Klein.periwinkle.opacity(0.25), Color.white.opacity(0.06)],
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

/// Custom glass-encased geometric glyph for Codex / Claude quota cards.
struct KleinToolGlyph: View {
    let tool: ToolKind
    var size: CGFloat = 20

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.08))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75))
            Canvas { ctx, sz in
                let cx = sz.width / 2
                let cy = sz.height / 2
                let r = sz.width * 0.27
                if tool == .claude {
                    // Delicate 4-petal crystalline orbital star
                    var star = Path()
                    for i in 0..<8 {
                        let a = (Double(i) * 45.0 - 90.0) * .pi / 180.0
                        let rad = i.isMultiple(of: 2) ? r : r * 0.34
                        let pt = CGPoint(x: cx + cos(a) * rad, y: cy + sin(a) * rad)
                        if i == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
                    }
                    star.closeSubpath()
                    ctx.fill(star, with: .color(Klein.periwinkle))
                } else {
                    // Precision open-ring orbital code glyph
                    var arc = Path()
                    arc.addArc(center: CGPoint(x: cx, y: cy), radius: r,
                               startAngle: .degrees(-135), endAngle: .degrees(135), clockwise: false)
                    ctx.stroke(arc, with: .color(Klein.periwinkle), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                    ctx.fill(Path(ellipseIn: CGRect(x: cx + r * 0.45, y: cy - 1.4, width: 2.8, height: 2.8)),
                             with: .color(.white))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Bespoke dual-orbit glass portal icon for the Dashboard CTA.
struct KleinPortalGlyph: View {
    var size: CGFloat = 15

    var body: some View {
        Canvas { ctx, sz in
            let r = min(sz.width, sz.height) * 0.38
            let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
            var ring = Path()
            ring.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            ctx.stroke(ring, with: .color(Color.white.opacity(0.85)), lineWidth: 1.25)

            var inner = Path()
            inner.addEllipse(in: CGRect(x: c.x - r * 0.42, y: c.y - r * 0.42, width: r * 0.84, height: r * 0.84))
            ctx.fill(inner, with: .color(Klein.periwinkle))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Bespoke ultra-thin appearance sliders icon for the top-right glass pill button.
struct KleinSlidersGlyph: View {
    var size: CGFloat = 13

    var body: some View {
        Canvas { ctx, sz in
            let w = sz.width
            let y1 = sz.height * 0.30
            let y2 = sz.height * 0.70

            var l1 = Path()
            l1.move(to: CGPoint(x: 1, y: y1)); l1.addLine(to: CGPoint(x: w - 1, y: y1))
            var l2 = Path()
            l2.move(to: CGPoint(x: 1, y: y2)); l2.addLine(to: CGPoint(x: w - 1, y: y2))

            ctx.stroke(l1, with: .color(Color.white.opacity(0.65)), style: StrokeStyle(lineWidth: 1.15, lineCap: .round))
            ctx.stroke(l2, with: .color(Color.white.opacity(0.65)), style: StrokeStyle(lineWidth: 1.15, lineCap: .round))

            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.60 - 2.1, y: y1 - 2.1, width: 4.2, height: 4.2)), with: .color(.white))
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.36 - 2.1, y: y2 - 2.1, width: 4.2, height: 4.2)), with: .color(Klein.periwinkle))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Bespoke razor-clean diagonal optical arrow for glass action links.
struct KleinArrowGlyph: View {
    var size: CGFloat = 11
    var color: Color = Klein.periwinkle

    var body: some View {
        Canvas { ctx, sz in
            let m = sz.width * 0.22
            var p = Path()
            p.move(to: CGPoint(x: m, y: sz.height - m))
            p.addLine(to: CGPoint(x: sz.width - m, y: m))
            p.move(to: CGPoint(x: sz.width * 0.42, y: m))
            p.addLine(to: CGPoint(x: sz.width - m, y: m))
            p.addLine(to: CGPoint(x: sz.width - m, y: sz.height * 0.58))
            ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
