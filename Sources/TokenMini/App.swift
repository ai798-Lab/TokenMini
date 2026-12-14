import SwiftUI
import AppKit
import UserNotifications
import Darwin

enum WorkbenchPreview {
    static let active = Bundle.main.bundleIdentifier == "com.liangheping.tokenmini.workbench-preview"
    static var supportDirectoryName: String { active ? "TokenMini-Workbench" : "TokenMini" }
}

@main
struct TokenMiniApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var system = SystemMonitor()
    @StateObject private var usage = UsageStore()
    @StateObject private var cleanup = CleanupStore()
    @StateObject private var processActions = ProcessActionStore()
    @StateObject private var quota = QuotaStore()
    @StateObject private var skillStore = SkillManagerStore()
    @StateObject private var leaderboard = LeaderboardStore()
    @StateObject private var language = AppLanguageStore.shared
    @AppStorage("macpulse.onboardingCompleted") private var onboardingCompleted = false

    var body: some Scene {
        MenuBarExtra {
            PopoverView().localizedInterface()
                .analyticsSurface(.menuViewed)
                .environmentObject(system)
                .environmentObject(usage)
                .environmentObject(cleanup)
                .environmentObject(processActions)
                .environmentObject(quota)
                .environmentObject(skillStore)
                .environmentObject(leaderboard)
        } label: {
            Group {
                if WorkbenchPreview.active { Image(systemName: "chart.bar.xaxis") }
                else { MenuBarLabel(system: system, usage: usage, quota: quota).localizedInterface() }
            }
                .onAppear {
                    if WorkbenchPreview.active {
                        if onboardingCompleted { usage.start(); quota.start() }
                        return
                    }
                    system.start()
                    UpdateController.shared.start()
                    leaderboard.start(usage: usage)
                    NotchDock.shared.start(system: system, usage: usage, quota: quota)
                    AnchoredPopoverWindowManager.shared.configure {
                        AnyView(
                            PopoverView().localizedInterface()
                                .analyticsSurface(.menuViewed)
                                .environmentObject(system)
                                .environmentObject(usage)
                                .environmentObject(cleanup)
                                .environmentObject(processActions)
                                .environmentObject(quota)
                                .environmentObject(skillStore)
                                .environmentObject(leaderboard)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(
                                            DisplaySettings.shared.isDarkSkin
                                                ? Color.white.opacity(0.10)
                                                : Color.black.opacity(0.12),
                                            lineWidth: 0.5
                                        )
                                        .allowsHitTesting(false)
                                }
                        )
                    }
                    if UserDefaults.standard.bool(forKey: "macpulse.onboardingCompleted") {
                        usage.start()
                        quota.start()
                        VibeMoments.shared.start(system: system, usage: usage)
                    }
                }
                .modifier(AutoOpenDashboard())
        }
        .menuBarExtraStyle(.window)

        // 独立的 Token 监控台窗口(单实例);从弹窗「打开监控台」按钮开启
        Window(L10n.lookup("TokenMini · Token 监控台", language: language.resolved), id: "dashboard") {
            Group {
                if WorkbenchPreview.active && !onboardingCompleted {
                    FirstRunPrivacyView {
                        onboardingCompleted = true
                        usage.start()
                        quota.start()
                    }.frame(minWidth: 760, minHeight: 560)
                } else { DashboardRoot() }
            }.localizedInterface()
                .navigationTitle(L10n.lookup("TokenMini · Token 监控台", language: language.resolved))
                .analyticsSurface(.dashboardViewed)
                .environmentObject(usage)
                .environmentObject(system)
                .environmentObject(quota)
                .environmentObject(leaderboard)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 980, height: 660)
        .commands {
            CommandGroup(after: .windowArrangement) {
                Button(L10n.text("打开菜单栏浮窗")) {
                    MenuBarLabel.showPanel {
                        NotificationCenter.default.post(name: Notification.Name("TokenMini.openCompactPanel"), object: nil)
                    }
                }
            }
        }

        Window(L10n.lookup("TokenMini · 清理与内存管理", language: language.resolved), id: "maintenance") {
            MaintenanceView().localizedInterface()
                .navigationTitle(L10n.lookup("TokenMini · 清理与内存管理", language: language.resolved))
                .analyticsSurface(.maintenanceViewed)
                .environmentObject(cleanup)
                .environmentObject(system)
                .environmentObject(processActions)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 700, height: 650)

        Window(L10n.lookup("消耗排行", language: language.resolved), id: "leaderboard") {
            LeaderboardView().localizedInterface()
                .navigationTitle(L10n.lookup("消耗排行", language: language.resolved))
                .analyticsSurface(.rankingsViewed)
                .environmentObject(leaderboard)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 620, height: 700)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let singleInstance = SingleInstanceGuard()
    private var duplicateLaunchObserver: NSObjectProtocol?
    private var reopenNotificationObserver: NSObjectProtocol?
    private var duplicateGuardTimer: Timer?
    private var terminatingDuplicatePIDs: Set<pid_t> = []
    private static let reopenNotificationName = Notification.Name("com.liangheping.tokenmini.reopen")

    func applicationWillFinishLaunching(_ notification: Notification) {
        guard singleInstance.acquire() else {
            // 同一用户已经有一份 TokenMini 在运行：先唤醒正在运行的实例把中控台拉到前面，再退出重复副本。
            DistributedNotificationCenter.default().postNotificationName(
                Self.reopenNotificationName, object: nil, userInfo: nil, deliverImmediately: true
            )
            NSLog("[single-instance] another TokenMini is already running; signaled reopen and terminating duplicate")
            NSApp.terminate(nil)
            return
        }
        terminateOtherInstances()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 默认在底部程序坞显示入口，避免刘海屏遮挡顶部菜单栏图标；可在设置中切回纯菜单栏态。
        DisplaySettings.shared.applyDockVisibility()
        reopenNotificationObserver = DistributedNotificationCenter.default().addObserver(
            forName: Self.reopenNotificationName, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in
                MenuBarLabel.showPanel {
                    NotificationCenter.default.post(name: Notification.Name("TokenMini.openCompactPanel"), object: nil)
                }
            }
        }
        duplicateLaunchObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil, queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey]
                    as? NSRunningApplication else { return }
            self?.terminateIfDuplicate(app)
        }
        let guardTimer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.terminateOtherInstances()
        }
        guardTimer.tolerance = 0.2
        RunLoop.main.add(guardTimer, forMode: .common)
        duplicateGuardTimer = guardTimer
        NotificationManager.shared.bootstrap()
        ProductAnalytics.shared.start()
        showInstallLocationWarningIfNeeded()

        let environment = ProcessInfo.processInfo.environment
        // TOKENMINI_NOTIF_TEST 在 8 秒后发送本地测试通知。
        if (environment["TOKENMINI_NOTIF_TEST"] ?? environment["MACPULSE_NOTIF_TEST"]) != nil {
            let c = UNUserNotificationCenter.current()
            c.getNotificationSettings { s in NSLog("[notif-test] authStatus=\(s.authorizationStatus.rawValue)") }
            let content = UNMutableNotificationContent()
            content.title = L10n.text("Codex · 5 小时额度已重置")
            content.body = L10n.text("满血复活,可以继续了 🎉")
            content.sound = .default
            content.userInfo = ["tool": "codex", "kind": "fiveHour"]
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 8, repeats: false)
            c.add(UNNotificationRequest(identifier: "notif-test", content: content, trigger: trigger)) { err in
                NSLog("[notif-test] add err=\(String(describing: err))")
                c.getPendingNotificationRequests { r in NSLog("[notif-test] pending=\(r.count)") }
            }
        }

        // TOKENMINI_NOTCH_TEST 在启动后显示刘海测试提醒。
        if (environment["TOKENMINI_NOTCH_TEST"] ?? environment["MACPULSE_NOTCH_TEST"]) != nil {
            NSLog("[notch-test] armed")
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                NSLog("[notch-test] firing flash; screens=\(NSScreen.screens.count) notch=\(String(describing: NSScreen.builtInNotch?.notchSize))")
                NotchController.shared.flash(
                    NotchAlert(icon: "checkmark.circle.fill",
                               title: L10n.text("Claude · 5 小时额度已重置"),
                               subtitle: L10n.text("满血复活,可以继续了 🎉"),
                               tint: .green),
                    duration: 30, sound: false)
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // 点击底部程序坞图标与点击顶部菜单栏保持一致：先弹 360×620 小窗，是否打开完整中控台由用户自行选择。
        Task { @MainActor in
            MenuBarLabel.showPanel {
                NotificationCenter.default.post(name: Notification.Name("TokenMini.openCompactPanel"), object: nil)
            }
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        ProductAnalytics.shared.stop()
        duplicateGuardTimer?.invalidate()
        if let duplicateLaunchObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(duplicateLaunchObserver)
        }
        if let reopenNotificationObserver {
            DistributedNotificationCenter.default().removeObserver(reopenNotificationObserver)
        }
    }

    /// 兼容电脑里尚未升级、还不知道互斥锁的旧副本：当前新版启动时清掉旧副本，
    /// 之后若旧副本又被登录项/用户启动，也会在它创建第二个刘海后立即终止。
    private func terminateOtherInstances() {
        guard let bundleID = Bundle.main.bundleIdentifier else { return }
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            .forEach(terminateIfDuplicate)
    }

    private func terminateIfDuplicate(_ app: NSRunningApplication) {
        guard app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              app.bundleIdentifier == Bundle.main.bundleIdentifier,
              !terminatingDuplicatePIDs.contains(app.processIdentifier) else { return }
        let pid = app.processIdentifier
        terminatingDuplicatePIDs.insert(pid)
        NSLog("[single-instance] terminating later duplicate pid=\(app.processIdentifier)")
        let accepted = app.terminate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            if !accepted || !app.isTerminated { _ = app.forceTerminate() }
            self?.terminatingDuplicatePIDs.remove(pid)
        }
    }

    private func showInstallLocationWarningIfNeeded() {
        guard Bundle.main.bundlePath.hasPrefix("/Volumes/") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = L10n.text("请先把 TokenMini 拖到“应用程序”")
            alert.informativeText = L10n.text("当前正在磁盘镜像中运行，应用内更新无法可靠安装。请退出后把 TokenMini 拖入 Applications，再从那里启动。")
            alert.addButton(withTitle: L10n.text("打开应用程序文件夹"))
            alert.addButton(withTitle: L10n.text("稍后"))
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications", isDirectory: true))
            }
        }
    }

}

/// 进程级互斥锁:同一 macOS 用户只能有一个 TokenMini 实例。
/// 文件可以留在 /private/tmp;真正的锁由内核持有，进程退出后会自动释放。
private final class SingleInstanceGuard {
    private var descriptor: Int32 = -1

    func acquire() -> Bool {
        guard descriptor < 0 else { return true }
        // An explicitly repackaged local analytics fixture must not contend with the installed app.
        let lockName: String
        if WorkbenchPreview.active { lockName = "tokenmini-workbench-preview" }
        else if Bundle.main.bundleIdentifier == "com.liangheping.tokenmini.analytics-test" { lockName = "tokenmini-analytics-test" }
        else { lockName = "macpulse" }
        let path = "/private/tmp/\(lockName)-\(getuid()).lock"
        let fd = open(path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
        guard fd >= 0 else {
            // 临时目录异常不应让 app 完全打不开；仅在明确拿不到锁时阻止重复实例。
            return true
        }
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            close(fd)
            return false
        }
        descriptor = fd
        return true
    }

    deinit {
        guard descriptor >= 0 else { return }
        flock(descriptor, LOCK_UN)
        close(descriptor)
    }
}

/// 调试用:用环境变量自动打开指定窗口,便于离屏验收(正常使用不受影响)。
private struct AutoOpenDashboard: ViewModifier {
    @Environment(\.openWindow) private var openWindow
    func body(content: Content) -> some View {
        content.onReceive(NotificationCenter.default.publisher(for: Notification.Name("TokenMini.openMaintenance"))) { _ in
            openWindow(id: "maintenance")
            NSApp.activate(ignoringOtherApps: true)
        }.onReceive(NotificationCenter.default.publisher(for: Notification.Name("TokenMini.openDashboard"))) { _ in
            openWindow(id: "dashboard")
            NSApp.activate(ignoringOtherApps: true)
        }.onReceive(NotificationCenter.default.publisher(for: Notification.Name("TokenMini.openCompactPanel"))) { _ in
            AnchoredPopoverWindowManager.shared.present()
        }.onAppear {
            AppWindowRouter.openWindowHandler = { id in
                openWindow(id: id)
            }
            let environment = ProcessInfo.processInfo.environment
            if WorkbenchPreview.active {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    NSApp.setActivationPolicy(.regular)
                    openWindow(id: "dashboard")
                    NSApp.activate(ignoringOtherApps: true)
                }
            } else if (environment["TOKENMINI_AUTOOPEN"] ?? environment["MACPULSE_AUTOOPEN"]) != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 12) { openWindow(id: "dashboard") }
            }
            if (environment["TOKENMINI_OPEN_LEADERBOARD"] ?? environment["MACPULSE_OPEN_LEADERBOARD"]) != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { openWindow(id: "leaderboard") }
            }
        }
    }
}
