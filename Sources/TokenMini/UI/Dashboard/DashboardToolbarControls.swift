import SwiftUI

/// A single label and geometry contract for all five dashboard actions, including Menu.
struct DashboardToolbarLabel: View {
    let title: String
    let icon: String
    var selected = false
    @ObservedObject private var settings = DisplaySettings.shared

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .symbolRenderingMode(.monochrome)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
            Text(title).font(.system(size: 12, weight: .medium))
        }
        .foregroundStyle(labelForeground)
        .lineLimit(1)
        .fixedSize()
        .contentShape(Rectangle())
    }

    private var labelForeground: Color {
        if selected {
            switch settings.theme {
            case .klein: return Klein.text
            case .gameboy: return GameBoy.lcdLightest
            case .popart: return PopArt.cardWhite
            case .prism, .walkman, .hud, .led: return .black
            case .classic: return .white
            }
        }
        switch settings.theme {
        case .prism: return Prism.silver
        case .klein: return Klein.text
        case .gameboy: return GameBoy.lcdInk
        case .walkman: return Walkman.chrome
        case .popart: return PopArt.ink
        case .hud, .led: return .white
        case .classic: return .primary
        }
    }
}

struct DashboardToolbarChrome: ViewModifier {
    var selected = false
    var pressed = false
    @ObservedObject private var settings = DisplaySettings.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.isEnabled) private var isEnabled
    @State private var mouse: CGPoint?
    private var hovering: Bool { isEnabled && mouse != nil }

    private var fill: Color {
        if selected { return settings.isKlein ? Klein.kleinBright : themeAccent() }
        if settings.isPrism { return hovering ? Prism.panelHi : Prism.panel }
        if settings.isKlein { return hovering ? Klein.glassFillHi : Klein.glassFill }
        if settings.isGameBoy { return hovering ? GameBoy.lcdLight : GameBoy.lcdLightest }
        if settings.isWalkman { return hovering ? Walkman.panel : Walkman.shell }
        if settings.isPopArt { return hovering ? PopArt.yellow : PopArt.cardWhite }
        return Color.primary.opacity(hovering ? 0.10 : 0.04)
    }

    func body(content: Content) -> some View {
        let radius: CGFloat = settings.isGameBoy ? 0 : (settings.isKlein ? Klein.controlRadius : (settings.isPopArt ? 7 : 5))
        let strokeColor: Color = {
            if settings.isGameBoy { return GameBoy.lcdInk }
            if settings.isPopArt { return PopArt.ink }
            if selected { return settings.isKlein ? Klein.iceLight.opacity(0.6) : themeAccent() }
            if settings.isPrism { return Prism.line }
            if settings.isKlein { return Klein.line }
            if settings.isWalkman { return Walkman.line }
            return Color.primary.opacity(0.2)
        }()
        let lineW: CGFloat = (settings.isGameBoy || settings.isPopArt) ? 1.8 : 1
        content
            .font(.system(size: 12, weight: settings.isPopArt ? .heavy : .medium))
            .padding(.horizontal, 12)
            .frame(height: 30)
            .contentShape(Rectangle())
            .background(fill, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(strokeColor, lineWidth: lineW))
            .overlay {
                if settings.isDarkSkin {
                    SweepBorder(shape: RoundedRectangle(cornerRadius: 5),
                                color: selected ? .white : themeAccent(), lineWidth: 1.5, radius: 32,
                                drive: .follow(isEnabled ? mouse : nil))
                }
            }
            .mouseSpotlight(color: settings.isDarkSkin && isEnabled && !reduceTransparency ? .white : nil,
                            at: mouse, radius: 60, intensity: selected ? 0.16 : 0.10,
                            clip: RoundedRectangle(cornerRadius: 5))
            .opacity(pressed ? 0.72 : 1)
            .trackingMouse($mouse)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovering)
    }
}

struct DashboardToolbarButtonStyle: ButtonStyle {
    var selected = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(DashboardToolbarChrome(selected: selected, pressed: configuration.isPressed))
    }
}

struct DashboardAppearanceChrome: ViewModifier {
    let unified: Bool
    @ObservedObject private var settings = DisplaySettings.shared
    func body(content: Content) -> some View {
        if unified {
            content.menuStyle(.button).buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .tint(settings.isPrism ? Prism.silver : (settings.isDarkSkin ? .white : .primary))
                .modifier(DashboardToolbarChrome())
        } else {
            content.menuStyle(.borderlessButton).modifier(ThemedMenuChrome())
        }
    }
}
