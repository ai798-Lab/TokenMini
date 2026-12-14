import SwiftUI
import AppKit

/// Klein (克莱因 · 极光玻璃):
/// Gallery-grade International Klein Blue (#002FA7) meets Apple VisionOS satin frosted glass
/// and a continuous sculptural Möbius strip. Restrained, luminous, architectural — zero harsh
/// neon glare, every surface layered like fine frosted crystal over velvety ultramarine light.
enum Klein {
    // Deep ultramarine night canvas
    static let bgTop = Color(red: 4/255, green: 8/255, blue: 24/255)
    static let bgMid = Color(red: 6/255, green: 17/255, blue: 56/255)
    static let bgBottom = Color(red: 3/255, green: 7/255, blue: 20/255)

    // True Yves Klein Ultramarine spectrum (no cheap cyan gamer glare)
    static let klein = Color(red: 0/255, green: 47/255, blue: 167/255)          // 国际克莱因蓝 #002FA7
    static let cobaltDeep = Color(red: 10/255, green: 29/255, blue: 110/255)    // 深群青 #0A1D6E
    static let kleinBright = Color(red: 29/255, green: 78/255, blue: 255/255)   // 亮群青 #1D4EFF
    static let cobaltGlow = Color(red: 96/255, green: 145/255, blue: 255/255)   // 柔钴光 #6091FF
    static let periwinkle = Color(red: 168/255, green: 197/255, blue: 255/255)  // 雾蓝高光 #A8C5FF
    static let ice = cobaltGlow
    static let iceLight = periwinkle

    // Satin frosted glass surfaces
    static let glassFill = Color.white.opacity(0.068)
    static let glassFillHi = Color.white.opacity(0.105)
    static let trackFill = Color(red: 2/255, green: 6/255, blue: 22/255).opacity(0.55)

    // High-legibility alabaster / starlight typography
    static let text = Color(red: 248/255, green: 250/255, blue: 255/255)        // 净白 #F8FAFF
    static let secondary = Color(red: 184/255, green: 197/255, blue: 224/255)   // 雾银 #B8C5E0
    static let muted = Color(red: 122/255, green: 139/255, blue: 176/255)       // 静谧灰蓝 #7A8BB0
    static let line = Color.white.opacity(0.14)
    static let lineSoft = Color.white.opacity(0.08)

    static let good = Color(red: 100/255, green: 220/255, blue: 196/255)
    static let warn = Color(red: 246/255, green: 178/255, blue: 86/255)
    static let danger = Color(red: 244/255, green: 94/255, blue: 118/255)

    static let contentInset: CGFloat = 14
    static let cardRadius: CGFloat = 15
    static let controlRadius: CGFloat = 9

    /// 克莱因群青 × 星光玻璃 8 色克制图表色板
    static let series: [Color] = [
        Color(red: 96/255, green: 145/255, blue: 255/255),  // 柔钴蓝
        Color(red: 168/255, green: 197/255, blue: 255/255), // 霜月蓝
        Color(red: 46/255, green: 98/255, blue: 255/255),   // 克莱因蓝
        Color(red: 129/255, green: 140/255, blue: 248/255), // 紫罗兰靛
        Color(red: 100/255, green: 220/255, blue: 196/255), // 冰川青
        Color(red: 192/255, green: 170/255, blue: 255/255), // 星雾紫
        Color(red: 246/255, green: 178/255, blue: 86/255),  // 暖星金
        Color(red: 226/255, green: 234/255, blue: 248/255), // 银白
    ]

    static var core: NSImage? = Bundle.main.url(forResource: "KleinCore", withExtension: "png")
        .flatMap { NSImage(contentsOf: $0) }

    static var buttonGradient: LinearGradient {
        LinearGradient(
            colors: [klein, kleinBright],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static func quotaColor(_ usedRatio: Double) -> Color {
        if usedRatio >= 0.85 { return danger }
        if usedRatio >= 0.65 { return warn }
        return cobaltGlow
    }

    static func healthColor(_ level: ComputerHealth.Level) -> Color {
        switch level {
        case .good: return good
        case .warn: return warn
        case .critical: return danger
        }
    }
}

/// Velvety Yves Klein Ultramarine gradient mesh backdrop designed specifically to shine softly
/// through translucent frosted-glass cards with zero hard edges or clipped circles.
struct KleinBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Klein.bgTop, Klein.bgMid, Klein.bgBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Full-bleed seamless radial light fields (never clipped by Circle/Ellipse frames!)
            RadialGradient(
                stops: [
                    .init(color: Klein.klein.opacity(0.95), location: 0.0),
                    .init(color: Klein.kleinBright.opacity(0.38), location: 0.34),
                    .init(color: Klein.cobaltDeep.opacity(0.14), location: 0.65),
                    .init(color: .clear, location: 1.0),
                ],
                center: UnitPoint(x: 0.86, y: 0.12),
                startRadius: 4,
                endRadius: 340
            )

            RadialGradient(
                stops: [
                    .init(color: Klein.kleinBright.opacity(0.34), location: 0.0),
                    .init(color: Klein.klein.opacity(0.16), location: 0.45),
                    .init(color: .clear, location: 1.0),
                ],
                center: UnitPoint(x: 0.08, y: 0.56),
                startRadius: 4,
                endRadius: 270
            )

            RadialGradient(
                stops: [
                    .init(color: Klein.klein.opacity(0.72), location: 0.0),
                    .init(color: Klein.cobaltDeep.opacity(0.24), location: 0.48),
                    .init(color: .clear, location: 1.0),
                ],
                center: UnitPoint(x: 0.80, y: 0.94),
                startRadius: 4,
                endRadius: 280
            )
        }
        .allowsHitTesting(false)
    }
}

/// VisionOS-style satin frosted glass card: smooth translucent white-cobalt frost + crisp 1px
/// directional white rim light (no gaudy neon outer glow).
struct KleinGlassSurface: ViewModifier {
    var radius: CGFloat = Klein.cardRadius
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var hover = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                ZStack {
                    if !reduceTransparency {
                        shape.fill(.ultraThinMaterial).opacity(0.42)
                    }
                    shape.fill(Color(red: 7/255, green: 14/255, blue: 38/255).opacity(hover ? 0.56 : 0.48))
                    shape.fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(hover ? 0.13 : 0.095),
                                Color.white.opacity(0.03),
                                Klein.klein.opacity(0.08),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                }
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(hover ? 0.34 : 0.24),
                            Klein.periwinkle.opacity(0.14),
                            Color.white.opacity(0.05),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
                .allowsHitTesting(false)
            }
            .onHover { hover = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: hover)
    }
}

struct KleinButtonStyle: ButtonStyle {
    var prominent = false
    var size: CGFloat = 11.5

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Klein.controlRadius, style: .continuous)
        configuration.label
            .font(.system(size: size, weight: prominent ? .semibold : .medium))
            .foregroundStyle(Klein.text)
            .padding(.horizontal, 12)
            .frame(minHeight: 28)
            .background {
                if prominent {
                    shape.fill(Klein.buttonGradient)
                } else {
                    shape.fill(Klein.glassFill)
                }
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: prominent
                            ? [Color.white.opacity(0.42), Klein.periwinkle.opacity(0.18)]
                            : [Color.white.opacity(0.22), Color.white.opacity(0.06)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            }
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

/// 克莱因 · 极光玻璃主浮窗：纯正国际克莱因蓝 + 缎面渐变毛玻璃 + 莫比乌斯环视觉语言。
struct KleinPopoverView: View {
    @EnvironmentObject private var system: SystemMonitor
    @EnvironmentObject private var usage: UsageStore
    @EnvironmentObject private var quota: QuotaStore
    @EnvironmentObject private var leaderboard: LeaderboardStore
    @ObservedObject private var settings = DisplaySettings.shared
    @State private var page: Page = .overview
    @State private var settingsPresented = false

    enum Page: String, CaseIterable {
        case overview = "总览"
        case system = "系统"
        case ai = "AI 用量"
        case skills = "Skills"
    }

    var body: some View {
        ZStack {
            KleinBackdrop()

            VStack(spacing: 0) {
                header
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.18), Color.white.opacity(0.05), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: 1)
                segmentedTabs
                    .padding(.horizontal, Klein.contentInset)
                    .padding(.top, 11)
                    .padding(.bottom, 9)
                UpdateNoticeView()
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 11) {
                        switch page {
                        case .overview:
                            KleinSimpleHomeView()
                            rankingEntryCard
                        case .system:
                            ClassicSystemPanelView()
                                .padding(12)
                                .modifier(KleinGlassSurface())
                        case .ai:
                            ClassicAIPanelView()
                                .padding(12)
                                .modifier(KleinGlassSurface())
                        case .skills:
                            ClassicSkillsPanelView()
                                .padding(12)
                                .modifier(KleinGlassSurface())
                        }
                    }
                    .padding(.horizontal, Klein.contentInset)
                    .padding(.top, 2)
                    .padding(.bottom, 14)
                    .frame(maxWidth: .infinity)
                }
                Rectangle().fill(Klein.lineSoft).frame(height: 1)
                footer
            }
        }
        .frame(width: 360, height: 642)
        .foregroundStyle(Klein.text)
        .preferredColorScheme(.dark)
        .tint(Klein.cobaltGlow)
    }

    private var header: some View {
        HStack(spacing: 9) {
            KleinHeaderMark(size: 26)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("TokenMini")
                    .font(.system(size: 16, weight: .semibold))
                    .tracking(-0.3)
                    .foregroundStyle(Klein.text)
                Text("Beta")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Klein.periwinkle)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Color.white.opacity(0.08), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.75))
            }
            .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: 8)

            Button {
                settingsPresented.toggle()
            } label: {
                HStack(spacing: 6) {
                    KleinSlidersGlyph(size: 13)
                    Text(L10n.text("外观"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Klein.text)
                }
                .padding(.horizontal, 11)
                .frame(height: 28)
                .background(Color.white.opacity(0.08), in: Capsule())
                .overlay(
                    Capsule().strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.28), Color.white.opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.9
                    )
                )
            }
            .buttonStyle(.plain)
            .fixedSize(horizontal: true, vertical: false)
            .popover(isPresented: $settingsPresented, arrowEdge: .bottom) {
                AppearanceSettingsPanel()
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 11)
        .background(Color(red: 4/255, green: 10/255, blue: 30/255).opacity(0.45))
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
                        .foregroundStyle(active ? Klein.text : Klein.secondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6.5)
                        .background {
                            if active {
                                Capsule()
                                    .fill(Klein.buttonGradient)
                                    .overlay(
                                        Capsule().strokeBorder(Color.white.opacity(0.32), lineWidth: 0.75)
                                    )
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Klein.trackFill, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.9))
    }

    private var rankingEntryCard: some View {
        Button {
            AppWindowRouter.open("leaderboard")
        } label: {
            HStack(spacing: 12) {
                if leaderboard.isJoined, let profile = leaderboard.profile {
                    ZopcAvatarView(
                        avatarRef: profile.avatarRef,
                        avatarUrl: profile.avatarUrl,
                        fallbackText: profile.nickname,
                        isMember: profile.isMember,
                        masked: false,
                        size: 34,
                        accent: Klein.cobaltGlow,
                        border: Klein.line
                    )
                } else {
                    KleinRankingEmblem(size: 34)
                }
                VStack(alignment: .leading, spacing: 2.5) {
                    Text(leaderboard.isJoined && leaderboard.profile != nil
                         ? L10n.text("消耗排行 · ") + (leaderboard.profile?.nickname ?? "")
                         : L10n.text("消耗排行"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Klein.text)
                        .lineLimit(1)
                    Text(rankingSubtitle)
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(Klein.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    Text(L10n.text("进入"))
                    KleinArrowGlyph(size: 11, color: Klein.periwinkle)
                }
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Klein.periwinkle)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .modifier(KleinGlassSurface())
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
                HStack(spacing: 9) {
                    KleinPortalGlyph(size: 15)
                    Text(L10n.text("打开完整的中控台"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Klein.text)
                    Spacer()
                    KleinArrowGlyph(size: 12, color: Klein.periwinkle)
                }
                .padding(.horizontal, 15)
                .padding(.vertical, 10.5)
                .background(Klein.buttonGradient, in: Capsule())
                .overlay(
                    Capsule().strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.38), Klein.periwinkle.opacity(0.12)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
                )
            }
            .buttonStyle(PressableButtonStyle())

            HStack {
                Text(usage.scanning
                     ? L10n.text("正在更新本地数据…")
                     : usage.lastScan.map { L10n.text("更新于 \($0.formatted(date: .omitted, time: .shortened))") }
                       ?? L10n.text("等待本地数据"))
                    .foregroundStyle(Klein.muted)
                Spacer()
                Button(L10n.text("退出")) { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .foregroundStyle(Klein.secondary)
            }
            .font(.system(size: 10.5))
        }
        .padding(.horizontal, Klein.contentInset)
        .padding(.vertical, 11)
        .background(Color(red: 4/255, green: 9/255, blue: 26/255).opacity(0.55))
    }
}

/// 克莱因极光玻璃总览：莫比乌斯环雕塑主卡 → 毛玻璃额度进度条 → 趋势与半年活动 → 系统健康状态。
struct KleinSimpleHomeView: View {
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
                            KleinQuotaCard(quota: q, now: now)
                        }
                    }
                }
                CompactUsageHistoryView(accent: Klein.cobaltGlow)
                    .padding(14)
                    .modifier(KleinGlassSurface())
                healthCard
            }
        }
    }

    private var heroCard: some View {
        let shape = RoundedRectangle(cornerRadius: Klein.cardRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        KleinMobiusGlyph(size: 14, primary: .white, secondary: Klein.cobaltGlow)
                        Text(L10n.text("今日 Token"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Klein.periwinkle)
                    }
                    Text(usage.lastScan == nil ? "—" : settings.tokens(usage.today.totalTokens))
                        .font(.system(size: 34, weight: .bold))
                        .monospacedDigit()
                        .tracking(-0.8)
                        .foregroundStyle(Klein.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                        .contentTransition(.numericText())
                        .frame(maxWidth: 162, alignment: .leading)
                    Text(L10n.text("输入 · 输出 · 缓存"))
                        .font(.system(size: 10))
                        .foregroundStyle(Klein.secondary.opacity(0.82))
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 86)

            Rectangle().fill(Klein.lineSoft).frame(height: 1)

            HStack(spacing: 0) {
                spendCell(
                    title: L10n.text("24 小时估算"),
                    value: settings.currencyStr(usage.last24Hours.totalCostUSD),
                    accentValue: true
                )
                Rectangle().fill(Klein.lineSoft).frame(width: 1, height: 30)
                spendCell(
                    title: L10n.text("本月累计"),
                    value: settings.currencyStr(usage.thisMonth.totalCostUSD),
                    accentValue: false
                )
            }
        }
        .padding(14)
        .overlay(alignment: .topTrailing) {
            // Sculptural 3D Klein Blue frosted-glass Möbius strip anchored to the full card edge
            if let art = Klein.core {
                Image(nsImage: art)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 184, height: 92)
                    .blendMode(.screen)
                    .opacity(0.96)
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .white.opacity(0.9), location: 0.22),
                                .init(color: .white, location: 1.0),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .padding(.top, 10)
                    .padding(.trailing, 4)
                    .allowsHitTesting(false)
            }
        }
        .clipShape(shape)
        .modifier(KleinGlassSurface())
    }

    private func spendCell(title: String, value: String, accentValue: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2.5) {
            Text(title)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Klein.muted)
            Text(value)
                .font(.system(size: 16.5, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(accentValue ? Klein.periwinkle : Klein.text)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
    }

    private var healthCard: some View {
        let h = ComputerHealth.evaluate(system)
        let dotColor = Klein.healthColor(h.level)
        return HStack(spacing: 10) {
            Circle()
                .fill(dotColor)
                .frame(width: 7.5, height: 7.5)
            VStack(alignment: .leading, spacing: 1.5) {
                Text(h.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Klein.text)
                Text(h.detail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Klein.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            HStack(spacing: 12) {
                miniLoad("CPU", Int((system.cpu.totalUsage * 100).rounded()))
                miniLoad(L10n.text("内存"), Int((system.memory.usageRatio * 100).rounded()))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10.5)
        .modifier(KleinGlassSurface())
    }

    private func miniLoad(_ label: String, _ pct: Int) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(label).font(.system(size: 9.5)).foregroundStyle(Klein.muted)
            Text("\(pct)%")
                .font(.system(size: 12.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Klein.text)
        }
    }
}

private struct KleinQuotaCard: View {
    let quota: ToolQuota
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                KleinToolGlyph(tool: quota.tool, size: 22)
                Text(quota.tool.label)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Klein.text)
                if let plan = quota.plan, !plan.isEmpty {
                    Text(plan.uppercased())
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Klein.periwinkle)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Klein.klein.opacity(0.45), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.20), lineWidth: 0.75))
                }
                Spacer()
                if !quota.authoritative {
                    Text(L10n.text("估算"))
                        .font(.system(size: 10))
                        .foregroundStyle(Klein.muted)
                }
            }

            VStack(alignment: .leading, spacing: 9) {
                ForEach(quota.windows) { w in
                    KleinQuotaRow(window: w, now: now)
                }
            }
        }
        .padding(14)
        .modifier(KleinGlassSurface())
    }
}

private struct KleinQuotaRow: View {
    let window: QuotaWindow
    let now: Date

    private var ratio: Double {
        window.hasReset(now: now) ? 0 : min(1, max(0, window.effectiveUsed(now: now) / 100))
    }

    private var fillColor: Color {
        window.hasReset(now: now) ? Klein.good : Klein.quotaColor(ratio)
    }

    private var barGradient: LinearGradient {
        if window.hasReset(now: now) {
            return LinearGradient(colors: [Klein.good, Klein.periwinkle], startPoint: .leading, endPoint: .trailing)
        }
        if ratio >= 0.85 {
            return LinearGradient(colors: [Color(red: 210/255, green: 50/255, blue: 86/255), Klein.danger], startPoint: .leading, endPoint: .trailing)
        }
        if ratio >= 0.65 {
            return LinearGradient(colors: [Color(red: 217/255, green: 129/255, blue: 42/255), Klein.warn], startPoint: .leading, endPoint: .trailing)
        }
        return LinearGradient(colors: [Klein.klein, Klein.kleinBright, Klein.periwinkle], startPoint: .leading, endPoint: .trailing)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5.5) {
            HStack(alignment: .firstTextBaseline) {
                Text(window.kind.label)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Klein.secondary)
                Spacer()
                Text(window.hasReset(now: now)
                     ? L10n.text("满额可用")
                     : L10n.text("已用 \(Int(window.usedPercent.rounded()))%"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(fillColor)
            }

            GeometryReader { geo in
                let fillWidth = max(ratio > 0 ? 6 : 0, geo.size.width * ratio)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Klein.trackFill)
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.75))
                    Capsule()
                        .fill(barGradient)
                        .frame(width: fillWidth)
                }
            }
            .frame(height: 6.5)

            Text(window.hasReset(now: now)
                 ? L10n.text("已重置 · 随时可用")
                 : L10n.text("还能用 \(QuotaFormat.duration(window.remaining(now: now))) · \(QuotaFormat.resetClock(window.resetsAt)) 重置"))
                .font(.system(size: 10.5))
                .monospacedDigit()
                .foregroundStyle(Klein.muted)
        }
    }
}
