import AppKit
import Combine
import SwiftUI

/// Routes window-opening requests from views hosted either in SwiftUI Scenes (`MenuBarExtra`)
/// or in our standalone borderless `AnchoredPopoverPanel` (`NSHostingView`).
@MainActor
enum AppWindowRouter {
    static var openWindowHandler: ((String) -> Void)?

    static func open(_ id: String) {
        MenuBarLabel.dismissAllPopovers()
        if id == "leaderboard" {
            DisplaySettings.shared.dashboardMode = .rankings
            openWindowHandler?("dashboard")
        } else {
            if id == "dashboard" && DisplaySettings.shared.dashboardMode == .rankings {
                DisplaySettings.shared.dashboardMode = .overview
            }
            openWindowHandler?(id)
        }
        NSApp.activate(ignoringOtherApps: true)
        if id == "dashboard" || id == "leaderboard" {
            DispatchQueue.main.async {
                if let win = NSApp.windows.first(where: {
                    $0.identifier?.rawValue == "dashboard" || $0.title.contains("监控台")
                }) {
                    win.makeKeyAndOrderFront(nil)
                }
            }
        }
    }
}

/// Screen geometry snapshot used by `MenuBarAnchorResolver` so anchor positioning
/// can be verified deterministically in unit tests without live displays.
struct ScreenAnchorGeometry: Equatable {
    let frame: NSRect
    let visibleFrame: NSRect
    let safeAreaTop: CGFloat
    let auxTopLeft: NSRect?
    let auxTopRight: NSRect?

    var hasNotch: Bool {
        auxTopLeft != nil && auxTopRight != nil
    }

    init(
        frame: NSRect,
        visibleFrame: NSRect,
        safeAreaTop: CGFloat,
        auxTopLeft: NSRect?,
        auxTopRight: NSRect?
    ) {
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.safeAreaTop = safeAreaTop
        self.auxTopLeft = auxTopLeft
        self.auxTopRight = auxTopRight
    }

    init(screen: NSScreen) {
        self.frame = screen.frame
        self.visibleFrame = screen.visibleFrame
        self.safeAreaTop = screen.safeAreaInsets.top
        self.auxTopLeft = screen.auxiliaryTopLeftArea
        self.auxTopRight = screen.auxiliaryTopRightArea
    }
}

enum PopoverAnchorPlacement: Equatable {
    case statusIcon(origin: NSPoint)
    case notch(origin: NSPoint)
    case topCenter(origin: NSPoint)

    var origin: NSPoint {
        switch self {
        case .statusIcon(let origin), .notch(let origin), .topCenter(let origin):
            return origin
        }
    }
}

/// Pure positioning calculator for TokenMini's top-anchored compact popover panel:
/// 1. When the top menu-bar status icon is genuinely visible (not occluded behind a MacBook notch),
///    align horizontally with the icon's center and sit flush beneath the menu bar.
/// 2. When the status icon cannot be displayed (e.g. crowded behind the notch),
///    anchor horizontally centered and flush beneath the physical notch area (or top-center on non-notched displays).
enum MenuBarAnchorResolver {
    static let screenMargin: CGFloat = 8
    static let menuBarGap: CGFloat = 4
    static let notchGap: CGFloat = 0

    static func isStatusItemVisible(
        iconRect: NSRect,
        windowVisible: Bool,
        occlusionVisible: Bool,
        alpha: CGFloat,
        on screen: ScreenAnchorGeometry
    ) -> Bool {
        guard windowVisible, occlusionVisible, alpha > 0.01,
              iconRect.width > 4, iconRect.height > 4 else {
            return false
        }
        guard screen.frame.intersects(iconRect) else { return false }

        if let auxRight = screen.auxTopRight, screen.hasNotch {
            // Right-side status items on a notched MacBook are only genuinely visible
            // when they lie inside auxiliaryTopRightArea; macOS clips/occludes items
            // pushed left into the notch.
            let withinRightMenuZone = iconRect.minX >= auxRight.minX - 2
                && iconRect.maxX <= auxRight.maxX + 2
            let inTopBand = iconRect.maxY >= screen.frame.maxY - max(screen.safeAreaTop, 44)
            return withinRightMenuZone && inTopBand
        }

        return iconRect.minX >= screen.frame.minX - 2
            && iconRect.maxX <= screen.frame.maxX + 2
    }

    static func resolveOrigin(
        panelSize: NSSize,
        iconRect: NSRect?,
        iconVisible: Bool,
        iconScreen: ScreenAnchorGeometry?,
        preferredScreen: ScreenAnchorGeometry
    ) -> PopoverAnchorPlacement {
        if iconVisible, let rect = iconRect, let screen = iconScreen {
            let rawX = rect.midX - panelSize.width / 2
            let x = clampX(rawX, width: panelSize.width, in: screen.visibleFrame)
            let topEdgeY = min(rect.minY, screen.visibleFrame.maxY) - menuBarGap
            let y = max(screen.visibleFrame.minY + screenMargin, topEdgeY - panelSize.height)
            return .statusIcon(origin: NSPoint(x: x.rounded(), y: y.rounded()))
        }

        let targetScreen: ScreenAnchorGeometry
        if let iconScreen, iconScreen.hasNotch {
            targetScreen = iconScreen
        } else {
            targetScreen = preferredScreen
        }

        if let auxLeft = targetScreen.auxTopLeft, let auxRight = targetScreen.auxTopRight {
            let notchMidX = (auxLeft.maxX + auxRight.minX) / 2
            let rawX = notchMidX - panelSize.width / 2
            let x = clampX(rawX, width: panelSize.width, in: targetScreen.visibleFrame)
            let notchBottomY = min(
                targetScreen.visibleFrame.maxY,
                targetScreen.frame.maxY - targetScreen.safeAreaTop
            ) - notchGap
            let y = max(targetScreen.visibleFrame.minY + screenMargin, notchBottomY - panelSize.height)
            return .notch(origin: NSPoint(x: x.rounded(), y: y.rounded()))
        }

        let rawX = targetScreen.visibleFrame.midX - panelSize.width / 2
        let x = clampX(rawX, width: panelSize.width, in: targetScreen.visibleFrame)
        let topEdgeY = targetScreen.visibleFrame.maxY - menuBarGap
        let y = max(targetScreen.visibleFrame.minY + screenMargin, topEdgeY - panelSize.height)
        return .topCenter(origin: NSPoint(x: x.rounded(), y: y.rounded()))
    }

    private static func clampX(_ x: CGFloat, width: CGFloat, in visible: NSRect) -> CGFloat {
        let minX = visible.minX + screenMargin
        let maxX = max(minX, visible.maxX - width - screenMargin)
        return min(max(x, minX), maxX)
    }
}

/// True borderless floating panel (no titlebar, no traffic lights, no 28pt safe-area gap,
/// positioned strictly at its final top-anchored frame BEFORE first display).
final class AnchoredPopoverPanel: NSPanel {
    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 620),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .popUpMenu
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovable = false
        isMovableByWindowBackground = false
        isRestorable = false
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Manages the borderless, top-anchored popover panel used when clicking the Dock icon
/// or relaunching TokenMini. Positioned directly before `makeKeyAndOrderFront` so it
/// never flashes in the center of the screen and never has titlebar chrome or bottom gaps.
@MainActor
final class AnchoredPopoverWindowManager {
    static let shared = AnchoredPopoverWindowManager()

    private var rootViewBuilder: (() -> AnyView)?
    private var panel: AnchoredPopoverPanel?
    private var hostingView: NSHostingView<AnyView>?
    private var themeObserver: AnyCancellable?
    private var globalClickMonitor: Any?
    private var localEventMonitor: Any?
    private var resignActiveObserver: NSObjectProtocol?
    private var becomeKeyObserver: NSObjectProtocol?

    var isVisible: Bool {
        panel?.isVisible == true
    }

    func configure(rootViewBuilder: @escaping () -> AnyView) {
        self.rootViewBuilder = rootViewBuilder
        if themeObserver == nil {
            themeObserver = DisplaySettings.shared.$theme
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in
                    DispatchQueue.main.async {
                        self?.resizeAndAnchorIfVisible()
                    }
                }
        }
    }

    func present() {
        guard let panel = ensurePanel() else { return }
        applyExactSizeAndAnchor(to: panel)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.invalidateShadow()
        installDismissMonitors()
    }

    func hide() {
        removeDismissMonitors()
        panel?.orderOut(nil)
    }

    private func ensurePanel() -> AnchoredPopoverPanel? {
        if let panel { return panel }
        guard let rootViewBuilder else { return nil }
        let p = AnchoredPopoverPanel()
        let host = NSHostingView(rootView: rootViewBuilder())
        host.sizingOptions = [.intrinsicContentSize]
        host.translatesAutoresizingMaskIntoConstraints = true
        p.contentView = host
        self.panel = p
        self.hostingView = host
        return p
    }

    private func resizeAndAnchorIfVisible() {
        guard let panel, panel.isVisible else { return }
        applyExactSizeAndAnchor(to: panel)
        panel.invalidateShadow()
    }

    private func applyExactSizeAndAnchor(to panel: AnchoredPopoverPanel) {
        let size = measureContentSize()
        let origin = computeTargetOrigin(for: size)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        hostingView?.frame = NSRect(origin: .zero, size: size)
    }

    private func measureContentSize() -> NSSize {
        if let host = hostingView {
            host.layoutSubtreeIfNeeded()
            let fit = host.fittingSize
            if fit.width >= 260 && fit.height >= 260 {
                return NSSize(width: fit.width.rounded(), height: fit.height.rounded())
            }
        }
        switch DisplaySettings.shared.theme {
        case .prism: return NSSize(width: 360, height: 620)
        case .klein, .gameboy, .walkman, .popart: return NSSize(width: 360, height: 642)
        case .classic, .hud, .led: return NSSize(width: 340, height: 560)
        }
    }

    private func computeTargetOrigin(for panelSize: NSSize) -> NSPoint {
        let status = MenuBarLabel.statusItemAnchorInfo()
        let preferredNSScreen =
            NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) && $0.hasNotch })
            ?? NSScreen.builtInNotch
            ?? NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
            ?? NSScreen.main
            ?? NSScreen.screens.first

        guard let preferredNSScreen else { return .zero }

        let placement = MenuBarAnchorResolver.resolveOrigin(
            panelSize: panelSize,
            iconRect: status?.iconRect,
            iconVisible: status?.isVisible ?? false,
            iconScreen: status?.screen.map(ScreenAnchorGeometry.init(screen:)),
            preferredScreen: ScreenAnchorGeometry(screen: preferredNSScreen)
        )
        return placement.origin
    }

    private func installDismissMonitors() {
        removeDismissMonitors()

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.hide()
            }
        }

        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            guard let self, let panel = self.panel, panel.isVisible else { return event }
            if event.type == .keyDown {
                if event.keyCode == 53 && panel.isKeyWindow {
                    self.hide()
                    return nil
                }
                return event
            }
            guard let clickedWindow = event.window else { return event }
            if clickedWindow === panel || self.isAuxiliaryWindow(clickedWindow, of: panel) {
                return event
            }
            self.hide()
            return event
        }

        resignActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.hide()
            }
        }

        becomeKeyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let newKey = note.object as? NSWindow else { return }
            Task { @MainActor [weak self] in
                guard let self, let panel = self.panel, panel.isVisible else { return }
                if newKey === panel || self.isAuxiliaryWindow(newKey, of: panel) { return }
                self.hide()
            }
        }
    }

    private func isAuxiliaryWindow(_ candidate: NSWindow, of panel: NSWindow) -> Bool {
        if candidate.parent === panel || candidate.sheetParent === panel { return true }
        if panel.childWindows?.contains(candidate) == true { return true }
        let name = String(describing: type(of: candidate))
        return name.contains("Popover") || name.contains("Menu") || name.contains("StatusBar")
    }

    private func removeDismissMonitors() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
        if let localEventMonitor {
            NSEvent.removeMonitor(localEventMonitor)
            self.localEventMonitor = nil
        }
        if let resignActiveObserver {
            NotificationCenter.default.removeObserver(resignActiveObserver)
            self.resignActiveObserver = nil
        }
        if let becomeKeyObserver {
            NotificationCenter.default.removeObserver(becomeKeyObserver)
            self.becomeKeyObserver = nil
        }
    }
}
