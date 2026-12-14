import SwiftUI
import AppKit

/// The website's paper / ink / signal palette is shared by every Prism component.
/// Artwork stays static; only direct control feedback animates.
enum Prism {
    static let bg = Color(red: 11/255, green: 13/255, blue: 12/255)
    static let panel = Color(red: 21/255, green: 26/255, blue: 22/255)
    static let panelHi = Color(red: 31/255, green: 38/255, blue: 30/255)
    static let mint = Color(red: 181/255, green: 255/255, blue: 57/255)
    static let silver = Color(red: 241/255, green: 241/255, blue: 233/255)
    static let secondary = Color(red: 183/255, green: 193/255, blue: 177/255)
    static let faint = Color(red: 154/255, green: 168/255, blue: 142/255)
    static let line = Color(red: 64/255, green: 75/255, blue: 57/255)
    static let contentInset: CGFloat = 14
    static let radius: CGFloat = 6
    static let controlRadius: CGFloat = 4
    static func label(_ size: CGFloat = 11, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight)
    }
    static let series: [Color] = [mint, silver,
        Color(red: 0.32, green: 0.76, blue: 0.60),
        Color(red: 0.62, green: 0.76, blue: 0.88),
        Color(red: 0.80, green: 0.72, blue: 0.46),
        Color(red: 0.62, green: 0.73, blue: 0.39)]
    static let core: NSImage? = Bundle.main.url(forResource: "PrismCore", withExtension: "png")
        .flatMap { NSImage(contentsOf: $0) }
}

struct PrismSurface: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hover = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Prism.radius, style: .continuous)
        content
            .background(hover ? Prism.panelHi : Prism.panel, in: shape)
            .overlay { shape.strokeBorder(Prism.line, lineWidth: 1).allowsHitTesting(false) }
            .onHover { hover = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: hover)
    }
}

/// A single geometry and state treatment for buttons, filters and selected tabs.
struct PrismControlChrome: ViewModifier {
    var active = false
    var accent: Color = Prism.mint
    var pressed = false
    var size: CGFloat = 11
    var subtle = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var mouse: CGPoint?
    private var hover: Bool { isEnabled && mouse != nil }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Prism.controlRadius)
        content
            .font(Prism.label(max(size, 10), active ? .bold : .medium))
            .foregroundStyle(active ? (subtle ? accent : Prism.bg) : (hover ? Prism.silver : Prism.secondary))
            .padding(.horizontal, 10).frame(minHeight: 28)
            .background(active ? (subtle ? accent.opacity(0.12) : accent) : (hover ? Prism.panelHi : Prism.panel), in: shape)
            .overlay(shape.strokeBorder(active ? accent.opacity(subtle ? 0.5 : 1) : Prism.line, lineWidth: 1))
            .overlay {
                SweepBorder(shape: shape, color: active ? Prism.silver : accent,
                            lineWidth: 1.5, radius: 28, drive: .follow(isEnabled ? mouse : nil))
            }
            .mouseSpotlight(color: reduceTransparency || !isEnabled ? nil : Prism.silver,
                            at: mouse, radius: 55, intensity: active ? 0.16 : 0.10, clip: shape)
            .opacity(isEnabled ? (pressed ? 0.75 : 1) : 0.4)
            .scaleEffect(pressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hover)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: pressed)
            .trackingMouse($mouse)
    }
}

struct PrismButtonStyle: ButtonStyle {
    var prominent = false
    var accent: Color = Prism.mint
    var size: CGFloat = 11
    var subtle = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(PrismControlChrome(active: prominent, accent: accent,
                                                       pressed: configuration.isPressed, size: size, subtle: subtle))
    }
}

struct PrismArtwork: View {
    var body: some View {
        if let image = Prism.core {
            Image(nsImage: image).resizable().scaledToFill().accessibilityHidden(true)
        }
    }
}

struct PrismPopoverView: View {
    @EnvironmentObject private var usage: UsageStore
    @EnvironmentObject private var leaderboard: LeaderboardStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var settings = DisplaySettings.shared
    @State private var page: Page = .overview
    enum Page: String, CaseIterable { case overview = "总览", system = "系统", ai = "AI 用量", skills = "Skills" }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                BrandLockup().environment(\.layoutDirection, .leftToRight).foregroundStyle(Color(red: 24/255, green: 33/255, blue: 28/255))
                Spacer(minLength: 0)
                DisplaySettingsMenu().foregroundStyle(Prism.secondary)
            }
            .padding(.horizontal, 16).padding(.vertical, 9).background(Prism.silver)
            ThemedSegmented(items: Page.allCases.map { ($0, $0.rawValue) }, selection: $page, size: 11, level: .primary, fillsWidth: true)
                .padding(.horizontal, Prism.contentInset).padding(.vertical, 12)
            UpdateNoticeView()
            HUDScrollView(accent: Prism.mint) {
                VStack(spacing: 12) {
                    switch page {
                    case .overview:
                        tokenHero
                        HUDSimpleHomeView().padding(.horizontal, Prism.contentInset)
                        rankingEntryCard.padding(.horizontal, Prism.contentInset)
                    case .system: HUDSystemPanelView()
                    case .ai: HUDAIPanelView(showsStandaloneControls: false)
                    case .skills: HUDSkillsPanelView()
                    }
                }
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity)
            }
            VStack(spacing: 10) {
                Button { openWindow(id: "dashboard") } label: {
                    HStack {
                        Image(systemName: "chart.xyaxis.line")
                        Text(L10n.text("打开完整的中控台"))
                        Spacer()
                        Image(systemName: "arrow.up.right")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 13).padding(.vertical, 11)
                    .foregroundStyle(Prism.silver).background(Prism.panel, in: RoundedRectangle(cornerRadius: Prism.controlRadius))
                    .overlay(RoundedRectangle(cornerRadius: Prism.controlRadius).strokeBorder(Prism.line))
                }.buttonStyle(PressableButtonStyle())
                HStack {
                    Text(usage.scanning ? L10n.text("正在更新本地数据…") : usage.lastScan.map { L10n.text("更新于 \($0.formatted(date: .omitted, time: .shortened))") } ?? L10n.text("等待本地数据"))
                    Spacer()
                    Button(L10n.text("退出")) { NSApp.terminate(nil) }.buttonStyle(.plain)
                }.font(.system(size: 10)).foregroundStyle(Prism.secondary)
            }.padding(Prism.contentInset).background(Prism.bg)
        }
        .frame(width: 360, height: 620)
        .background(Prism.bg)
        .preferredColorScheme(.dark).tint(Prism.mint)
    }

    private var tokenHero: some View {
        PrismTokenHero(value: usage.lastScan == nil ? "—" : settings.tokens(usage.today.totalTokens))
    }

    private var rankingEntryCard: some View {
        Button {
            openWindow(id: "leaderboard")
            NSApp.activate(ignoringOtherApps: true)
        } label: {
            HStack(spacing: 10) {
                if leaderboard.isJoined, let profile = leaderboard.profile {
                    ZopcAvatarView(
                        avatarRef: profile.avatarRef,
                        avatarUrl: profile.avatarUrl,
                        fallbackText: profile.nickname,
                        isMember: profile.isMember,
                        masked: false,
                        size: 30,
                        accent: Prism.mint,
                        border: Prism.line
                    )
                } else {
                    ZStack {
                        Circle().fill(Prism.mint.opacity(0.10))
                        Circle().strokeBorder(Prism.mint, lineWidth: 1)
                        Text(L10n.text("榜"))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Prism.mint)
                    }
                    .frame(width: 30, height: 30)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(leaderboard.isJoined && leaderboard.profile != nil
                         ? L10n.text("消耗排行 · ") + (leaderboard.profile?.nickname ?? "")
                         : L10n.text("消耗排行"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Prism.silver)
                        .lineLimit(1)
                    Text(rankingSubtitle)
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(Prism.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                HStack(spacing: 2) {
                    Text(L10n.text("进入"))
                    Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .semibold))
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Prism.mint)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Prism.panel, in: RoundedRectangle(cornerRadius: Prism.radius))
            .overlay(RoundedRectangle(cornerRadius: Prism.radius).strokeBorder(Prism.mint.opacity(0.45), lineWidth: 1))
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
}
