import AppKit
import SwiftUI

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

/// Manages the borderless, top-anchored `compact-popover` NSWindow used when clicking the Dock icon
/// or relaunching TokenMini (aligning to the visible menu-bar icon or flush beneath the notch).
@MainActor
final class AnchoredPopoverWindowManager {
    static let shared = AnchoredPopoverWindowManager()

    private weak var window: NSWindow?
    private var globalClickMonitor: Any?
    private var localEventMonitor: Any?
    private var resignActiveObserver: NSObjectProtocol?
    private var becomeKeyObserver: NSObjectProtocol?
    private var resizeObserver: NSObjectProtocol?

    var isVisible: Bool {
        window?.isVisible == true
    }

    func attach(_ window: NSWindow) {
        let isNew = (self.window !== window)
        self.window = window
        configureChrome(window)
        reposition(window)
        if isNew {
            observeWindowLifecycle(window)
        }
        if window.isVisible {
            installDismissMonitors()
        }
    }

    func present(openSwiftUIWindow: () -> Void) {
        if let window {
            configureChrome(window)
            reposition(window)
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            installDismissMonitors()
            return
        }
        openSwiftUIWindow()
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window else { return }
            self.configureChrome(window)
            self.reposition(window)
            window.makeKeyAndOrderFront(nil)
            self.installDismissMonitors()
        }
    }

    func hide() {
        removeDismissMonitors()
        window?.orderOut(nil)
    }

    func repositionCurrentWindow() {
        guard let window else { return }
        reposition(window)
    }

    private func configureChrome(_ window: NSWindow) {
        window.styleMask.remove([.closable, .miniaturizable, .resizable])
        window.styleMask.insert(.fullSizeContentView)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.isMovable = false
        window.isMovableByWindowBackground = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isRestorable = false
        window.level = .popUpMenu
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        for buttonType: NSWindow.ButtonType in [.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(buttonType)?.isHidden = true
        }
        if let titlebarView = window.standardWindowButton(.closeButton)?.superview,
           titlebarView !== window.contentView,
           titlebarView !== window.contentView?.superview {
            titlebarView.isHidden = true
        }
    }

    private func reposition(_ window: NSWindow) {
        let panelSize = window.frame.size.width > 10 && window.frame.size.height > 10
            ? window.frame.size
            : NSSize(width: 360, height: 620)
        let origin = computeTargetOrigin(for: panelSize)
        window.setFrameOrigin(origin)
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

    private func observeWindowLifecycle(_ window: NSWindow) {
        if let resizeObserver {
            NotificationCenter.default.removeObserver(resizeObserver)
        }
        resizeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let win = self.window, win.isVisible else { return }
                self.reposition(win)
            }
        }
    }

    private func installDismissMonitors() {
        removeDismissMonitors()

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.hide()
            }
        }

        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            guard let self, let panel = self.window, panel.isVisible else { return event }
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
                guard let self, let panel = self.window, panel.isVisible else { return }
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

/// Synchronously attaches and anchors the `compact-popover` NSWindow inside `viewDidMoveToWindow()`
/// so the very first displayed frame already has zero traffic lights and sits flush at the icon / notch.
struct AnchoredPopoverWindowBridge: NSViewRepresentable {
    final class AnchorView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            AnchoredPopoverWindowManager.shared.attach(window)
            DispatchQueue.main.async {
                AnchoredPopoverWindowManager.shared.repositionCurrentWindow()
            }
        }
    }

    func makeNSView(context: Context) -> AnchorView {
        AnchorView()
    }

    func updateNSView(_ nsView: AnchorView, context: Context) {
        guard let window = nsView.window else { return }
        AnchoredPopoverWindowManager.shared.attach(window)
    }
}
