import SwiftUI
import AppKit

/// Klein (克莱因 · 极光玻璃):
/// Sci-fi frosted glass over deep abyssal cobalt-obsidian (#050A18), illuminated by
/// International Klein Blue (#002FA7 / #2563EB) & electric ice-cyan (#38BDF8) ambient light orbs,
/// VisionOS-inspired directional glass specular borders, and a studio 3D optical prism core.
enum Klein {
    static let bgTop = Color(red: 5/255, green: 11/255, blue: 28/255)
    static let bgMid = Color(red: 7/255, green: 18/255, blue: 46/255)
    static let bgBottom = Color(red: 4/255, green: 8/255, blue: 20/255)

    static let klein = Color(red: 0/255, green: 47/255, blue: 167/255)          // 国际克莱因蓝 #002FA7
    static let kleinBright = Color(red: 37/255, green: 99/255, blue: 235/255)   // 电光克莱因蓝 #2563EB
    static let ice = Color(red: 56/255, green: 189/255, blue: 248/255)          // 极光冰蓝 #38BDF8
    static let iceLight = Color(red: 147/255, green: 197/255, blue: 253/255)    // 霜蓝高光 #93C5FD

    static let glassFill = Color(red: 10/255, green: 20/255, blue: 46/255).opacity(0.58)
    static let glassFillHi = Color(red: 16/255, green: 32/255, blue: 72/255).opacity(0.68)
    static let trackFill = Color(red: 3/255, green: 8/255, blue: 22/255).opacity(0.66)

    static let text = Color(red: 248/255, green: 250/255, blue: 252/255)        // 星光纯白
    static let secondary = Color(red: 182/255, green: 199/255, blue: 226/255)   // 霜银蓝
    static let muted = Color(red: 125/255, green: 147/255, blue: 184/255)       // 深空雾蓝
    static let line = Color(red: 147/255, green: 197/255, blue: 253/255).opacity(0.20)
    static let lineSoft = Color.white.opacity(0.08)

    static let warn = Color(red: 245/255, green: 158/255, blue: 11/255)
    static let danger = Color(red: 244/255, green: 63/255, blue: 94/255)
    static let good = Color(red: 45/255, green: 212/255, blue: 191/255)

    static let contentInset: CGFloat = 14
    static let cardRadius: CGFloat = 12
    static let controlRadius: CGFloat = 8

    static let series: [Color] = [
        Color(red: 56/255, green: 189/255, blue: 248/255),   // 极光冰蓝
        Color(red: 59/255, green: 130/255, blue: 246/255),   // 克莱因蓝
        Color(red: 129/255, green: 140/255, blue: 248/255),  // 星云靛
        Color(red: 45/255, green: 212/255, blue: 191/255),   // 霓虹青
        Color(red: 167/255, green: 139/255, blue: 250/255),  // 离子紫
        Color(red: 96/255, green: 165/255, blue: 250/255),   // 冰天蓝
        Color(red: 244/255, green: 114/255, blue: 182/255),  // 脉冲粉
        Color(red: 226/255, green: 232/255, blue: 240/255),  // 星光银
    ]

    static let core: NSImage? = Bundle.main.url(forResource: "KleinCore", withExtension: "png")
        .flatMap { NSImage(contentsOf: $0) }

    static var accentGradient: LinearGradient {
        LinearGradient(
            colors: [klein, kleinBright, ice.opacity(0.92)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var buttonGradient: LinearGradient {
        LinearGradient(
            colors: [Color(red: 0/255, green: 56/255, blue: 196/255), kleinBright],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static func quotaColor(_ usedRatio: Double) -> Color {
        if usedRatio >= 0.85 { return danger }
        if usedRatio >= 0.65 { return warn }
        return ice
    }

    static func healthColor(_ level: ComputerHealth.Level) -> Color {
        switch level {
        case .good: return good
        case .warn: return warn
        case .critical: return danger
        }
    }
}

/// Deep abyssal Klein Blue aurora backdrop behind translucent frosted glass panels.
struct KleinBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Klein.bgTop, Klein.bgMid, Klein.bgBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Ambient International Klein Blue light orbs refracted through glass cards
            GeometryReader { geo in
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Klein.klein.opacity(0.85), Klein.kleinBright.opacity(0.32), .clear],
                                center: .center,
                                startRadius: 10,
                                endRadius: max(geo.size.width * 0.72, 220)
                            )
                        )
                        .frame(width: max(geo.size.width * 1.15, 360), height: max(geo.size.width * 1.15, 360))
                        .position(x: geo.size.width * 0.88, y: geo.size.height * 0.14)

                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Klein.ice.opacity(0.28), Klein.klein.opacity(0.22), .clear],
                                center: .center,
                                startRadius: 8,
                                endRadius: max(geo.size.width * 0.62, 180)
                            )
                        )
                        .frame(width: max(geo.size.width * 0.95, 300), height: max(geo.size.width * 0.95, 300))
                        .position(x: geo.size.width * 0.14, y: geo.size.height * 0.56)

                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Klein.kleinBright.opacity(0.45), Klein.klein.opacity(0.18), .clear],
                                center: .center,
                                startRadius: 10,
                                endRadius: max(geo.size.width * 0.65, 200)
                            )
                        )
                        .frame(width: max(geo.size.width, 320), height: max(geo.size.width, 320))
                        .position(x: geo.size.width * 0.78, y: geo.size.height * 0.92)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// VisionOS-inspired frosted glass surface with translucent sheen and directional top-left specular rim.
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
                        shape.fill(.ultraThinMaterial).opacity(0.55)
                    }
                    shape.fill(hover ? Klein.glassFillHi : Klein.glassFill)
                    // Subtle diagonal frosted glass reflection sheen
                    shape.fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(hover ? 0.13 : 0.09),
                                Klein.kleinBright.opacity(0.06),
                                Color.white.opacity(0.02),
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
                            Klein.iceLight.opacity(hover ? 0.55 : 0.36),
                            Color.white.opacity(0.12),
                            Klein.kleinBright.opacity(hover ? 0.42 : 0.22),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
                .allowsHitTesting(false)
            }
            .shadow(color: Klein.klein.opacity(hover ? 0.28 : 0.14), radius: hover ? 14 : 7, y: 2)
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
                            ? [Klein.iceLight.opacity(0.65), Klein.kleinBright.opacity(0.4)]
                            : [Klein.iceLight.opacity(0.28), Color.white.opacity(0.08)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            }
            .shadow(color: prominent ? Klein.kleinBright.opacity(0.38) : .clear, radius: 8, y: 2)
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

/// 克莱因 · 极光玻璃主浮窗：深空渐变毛玻璃 + 国际克莱因蓝光晕 + 3D 光学晶核。
struct KleinPopoverView: View {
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
            KleinBackdrop()

            VStack(spacing: 0) {
                header
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [Klein.ice.opacity(0.45), Klein.line, .clear],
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
                HUDScrollView(accent: Klein.ice) {
                    VStack(spacing: 11) {
                        switch page {
                        case .overview:
                            KleinSimpleHomeView()
                            rankingEntryCard
                        case .system:
                            HUDSystemPanelView()
                        case .ai:
                            HUDAIPanelView(showsStandaloneControls: false)
                        case .skills:
                            HUDSkillsPanelView()
                        }
                    }
                    .padding(.horizontal, Klein.contentInset)
                    .padding(.top, 2)
                    .padding(.bottom, 14)
                    .frame(maxWidth: .infinity)
                }
                Rectangle().fill(Klein.line).frame(height: 1)
                footer
            }
        }
        .frame(width: 360, height: 636)
        .foregroundStyle(Klein.text)
        .preferredColorScheme(.dark)
        .tint(Klein.ice)
    }

    private var header: some View {
        HStack(spacing: 8) {
            BrandLockup()
                .environment(\.layoutDirection, .leftToRight)
                .foregroundStyle(Klein.text)
                .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 8)
            DisplaySettingsMenu()
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 11)
        .background(Color(red: 6/255, green: 14/255, blue: 34/255).opacity(0.55))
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
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Klein.buttonGradient)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .strokeBorder(Klein.iceLight.opacity(0.45), lineWidth: 0.75)
                                    )
                                    .shadow(color: Klein.kleinBright.opacity(0.48), radius: 7, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Klein.trackFill, in: RoundedRectangle(cornerRadius: 9.5, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                .strokeBorder(Klein.line, lineWidth: 1)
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
                        size: 34,
                        accent: Klein.ice,
                        border: Klein.line
                    )
                } else {
                    ThemeRankingIcon(theme: .klein, size: 34)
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
                HStack(spacing: 3) {
                    Text(L10n.text("进入"))
                    Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .semibold))
                }
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Klein.ice)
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
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Klein.iceLight)
                    Text(L10n.text("打开完整的中控台"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Klein.text)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Klein.iceLight)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10.5)
                .background(Klein.buttonGradient, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Klein.iceLight.opacity(0.45), lineWidth: 1)
                )
                .shadow(color: Klein.kleinBright.opacity(0.38), radius: 10, y: 2)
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
        .background(Color(red: 5/255, green: 11/255, blue: 26/255).opacity(0.62))
    }
}

/// 克莱因极光玻璃总览：3D 晶核主卡 → 渐变毛玻璃额度进度条 → 冰蓝趋势与热力图 → 电脑健康状态。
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
                CompactUsageHistoryView(accent: Klein.ice)
                    .padding(13)
                    .modifier(KleinGlassSurface())
                healthCard
            }
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack(alignment: .trailing) {
                // Studio 3D Klein Blue optical glass prism artwork blended seamlessly on the right
                if let art = Klein.core {
                    Image(nsImage: art)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 196, height: 96)
                        .blendMode(.screen)
                        .mask(
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: 0.0),
                                    .init(color: .white.opacity(0.85), location: 0.28),
                                    .init(color: .white, location: 1.0),
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .offset(x: 16, y: -4)
                        .allowsHitTesting(false)
                }

                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Klein.ice)
                                .frame(width: 6, height: 6)
                                .shadow(color: Klein.ice.opacity(0.9), radius: 4)
                            Text(L10n.text("今日 Token"))
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(Klein.iceLight)
                        }
                        Text(usage.lastScan == nil ? "—" : settings.tokens(usage.today.totalTokens))
                            .font(.system(size: 34, weight: .bold))
                            .monospacedDigit()
                            .tracking(-0.8)
                            .foregroundStyle(Klein.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)
                            .contentTransition(.numericText())
                            .frame(maxWidth: 168, alignment: .leading)
                        Text(L10n.text("输入 · 输出 · 缓存"))
                            .font(.system(size: 10))
                            .foregroundStyle(Klein.secondary.opacity(0.85))
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(minHeight: 82)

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
        .clipped()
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
                .foregroundStyle(accentValue ? Klein.iceLight : Klein.text)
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
                .shadow(color: dotColor.opacity(0.8), radius: 4)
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
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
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
            HStack(spacing: 6) {
                Image(systemName: quota.tool == .claude ? "sparkle" : "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Klein.ice)
                Text(quota.tool.label)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Klein.text)
                if let plan = quota.plan, !plan.isEmpty {
                    Text(plan.uppercased())
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Klein.iceLight)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(Klein.kleinBright.opacity(0.28), in: Capsule())
                        .overlay(Capsule().strokeBorder(Klein.iceLight.opacity(0.35), lineWidth: 0.75))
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
        .padding(13)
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
            return LinearGradient(colors: [Klein.good, Klein.ice], startPoint: .leading, endPoint: .trailing)
        }
        if ratio >= 0.85 {
            return LinearGradient(colors: [Color(red: 225/255, green: 29/255, blue: 72/255), Klein.danger], startPoint: .leading, endPoint: .trailing)
        }
        if ratio >= 0.65 {
            return LinearGradient(colors: [Color(red: 217/255, green: 119/255, blue: 6/255), Klein.warn], startPoint: .leading, endPoint: .trailing)
        }
        return LinearGradient(colors: [Klein.klein, Klein.kleinBright, Klein.ice], startPoint: .leading, endPoint: .trailing)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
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
                        .overlay(Capsule().strokeBorder(Klein.line, lineWidth: 0.75))
                    Capsule()
                        .fill(barGradient)
                        .frame(width: fillWidth)
                        .shadow(color: fillColor.opacity(0.55), radius: 5)
                }
            }
            .frame(height: 7)

            HStack(spacing: 4) {
                Image(systemName: "clock")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Klein.muted)
                Text(window.hasReset(now: now)
                     ? L10n.text("已重置，随时可用")
                     : L10n.text("还能用 \(QuotaFormat.duration(window.remaining(now: now))) · \(QuotaFormat.resetClock(window.resetsAt)) 重置"))
                    .font(.system(size: 10.5))
                    .monospacedDigit()
                    .foregroundStyle(Klein.muted)
            }
        }
    }
}
