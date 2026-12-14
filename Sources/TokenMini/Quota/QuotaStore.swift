import Foundation
import Combine

/// 额度重置的纯状态机:只有旧窗口确实到达边界后,才把更晚的 resetsAt 视为新周期。
/// Codex 多会话快照可能乱序,且滚动额度的 resetsAt 会在未重置时向后漂移;两者都不是重置事件。
struct QuotaResetDetector {
    private var latest: [String: QuotaWindow] = [:]
    private let minimumCycleShift: TimeInterval = 120
    private let boundaryTolerance: TimeInterval = 120

    mutating func observe(_ quotas: [ToolQuota], now: Date) -> [QuotaWindow] {
        var resets: [QuotaWindow] = []
        for window in quotas.flatMap(\.windows) {
            guard let previous = latest[window.id] else {
                latest[window.id] = window
                continue
            }

            // 不让其他会话中更旧的事件把检测基线拉回去。
            guard window.asOf >= previous.asOf else { continue }

            let shift = window.resetsAt.timeIntervalSince(previous.resetsAt)
            if shift > minimumCycleShift {
                // 旧周期还有很久才到期却出现新的 resetsAt,是漂移/异常快照。
                // 忽略它且不污染基线,避免形成“旧→新→旧→新”的反复提醒。
                guard now >= previous.resetsAt.addingTimeInterval(-boundaryTolerance) else { continue }
                if window.resetsAt > now { resets.append(window) }
            }

            // 新事件的向前校正可以接受,但不会触发提醒。
            latest[window.id] = window
        }
        return resets
    }
}

/// 额度中心:聚合 Claude(OAuth 端点,权威、实时)与 Codex(rollout 文件,截至上次会话)。
/// Codex 随文件读取(快),Claude 走网络(低频)。
@MainActor
final class QuotaStore: ObservableObject {
    @Published private(set) var quotas: [ToolQuota] = []
    @Published private(set) var lastRefresh: Date?
    @Published private(set) var claudeAccessEnabled: Bool
    @Published private(set) var deepSeekAccessEnabled: Bool
    @Published private(set) var deepSeekBalance: DeepSeekBalance?
    @Published private(set) var deepSeekModels: [String] = []
    @Published private(set) var deepSeekError: String?
    @Published private(set) var deepSeekRefreshing = false
    private var deepSeekGeneration = 0
    private var deepSeekTask: Task<Void, Never>?
    private var claudeGeneration = 0
    private var claudeTask: Task<Void, Never>?
    let productConnections: ProductQuotaConnectionStore
    private var productObservation: AnyCancellable?
    private(set) var lastClaudeProductQuota: ToolQuota?
    private(set) var lastCodexProductQuota: ToolQuota?
    private(set) var lastClaudeProductReadAt: Date?
    private(set) var lastCodexProductReadAt: Date?
    private(set) var claudeProductFailure: ProductQuotaFailure?
    private(set) var deepSeekBalanceQueryFailed = false
    private(set) var deepSeekProductKeyID: String?
    private(set) var lastDeepSeekBalanceResultAt: Date?

    /// 供预览/离屏渲染注入现成数据
    func injectForPreview(_ q: [ToolQuota]) { quotas = q; lastRefresh = Date() }

    static let codexInterval: TimeInterval = 90    // Codex 读文件,便宜
    static let claudeInterval: TimeInterval = 300  // Claude 走网络,5 分钟一次防 429

    private let codexReader = CodexQuotaReader()
    private let defaults: UserDefaults
    private let confirmClaudeAccess: @MainActor () -> Bool
    private let fetchClaude: @MainActor (ClaudeKeychainAccessMode) async throws -> ToolQuota?
    private let readDeepSeekKey: @MainActor () throws -> String
    private let fetchDeepSeekBalance: @MainActor (String) async throws -> DeepSeekBalance
    private let fetchDeepSeekModels: @MainActor (String) async throws -> [String]
    private let queue = DispatchQueue(label: "tokenmini.quota", qos: .utility)
    private var codexTimer: Timer?
    private var claudeTimer: Timer?

    private var claudeQuota: ToolQuota?
    private var codexQuota: ToolQuota?
    private var resetDetector = QuotaResetDetector()
    private var warnedCycles: Set<String> = []     // 本轮已提醒过"快用完"的窗口周期,防重复

    private static let claudeAccessKey = "macpulse.claudeQuotaAccessEnabled"
    private static let claudeConsentKey = "macpulse.claudeQuotaCredentialConsent.v1"
    private var isConfirmingClaudeAccess = false
    /// 当用户拒绝钥匙串授权或系统拒绝静默访问时暂停定时轮询，杜绝反复弹密码框。
    private var claudeKeychainPaused = false

    init(defaults: UserDefaults = .standard,
         confirmClaudeAccess: @escaping @MainActor () -> Bool = { ClaudeQuotaConsentDialog.confirm() },
         fetchClaude: @escaping @MainActor (ClaudeKeychainAccessMode) async throws -> ToolQuota? = {
             try await ClaudeQuotaReader().fetch(accessMode: $0)
         },
         readDeepSeekKey: @escaping @MainActor () throws -> String = { try DeepSeekAccountReader.credential() },
         fetchDeepSeekBalance: @escaping @MainActor (String) async throws -> DeepSeekBalance = { try await DeepSeekAccountReader.fetchBalance(key: $0) },
         fetchDeepSeekModels: @escaping @MainActor (String) async throws -> [String] = { try await DeepSeekAccountReader.fetchModels(key: $0) }) {
        self.defaults = defaults
        self.productConnections = ProductQuotaConnectionStore(defaults: defaults)
        self.confirmClaudeAccess = confirmClaudeAccess
        self.fetchClaude = fetchClaude
        self.readDeepSeekKey = readDeepSeekKey
        self.fetchDeepSeekBalance = fetchDeepSeekBalance
        self.fetchDeepSeekModels = fetchDeepSeekModels
        deepSeekAccessEnabled = defaults.bool(forKey: "macpulse.deepSeekBalanceAccessEnabled")
        // 新用户默认关闭：读取 Claude Code-credentials 会触发 macOS 登录钥匙串 ACL 密码弹窗，
        // 必须由用户主动开启后再请求钥匙串授权。
        claudeAccessEnabled = defaults.bool(forKey: Self.claudeAccessKey)
            && defaults.bool(forKey: Self.claudeConsentKey)
        if !claudeAccessEnabled {
            defaults.set(false, forKey: Self.claudeAccessKey)
        }
        productObservation = productConnections.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
    }

    func start() {
        guard codexTimer == nil else { return }
        productConnections.start()
        refreshCodex()
        if claudeAccessEnabled { refreshClaude() }
        if deepSeekAccessEnabled { refreshDeepSeek() }
        let ct = Timer(timeInterval: Self.codexInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshCodex() }
        }
        let clt = Timer(timeInterval: Self.claudeInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshClaude(); self?.refreshDeepSeek() }
        }
        ct.tolerance = 15; clt.tolerance = 30
        RunLoop.main.add(ct, forMode: .common)
        RunLoop.main.add(clt, forMode: .common)
        codexTimer = ct; claudeTimer = clt
    }

    func stop() {
        productConnections.stop()
        cancelClaudeRead()
        cancelDeepSeekRead()
        codexTimer?.invalidate(); codexTimer = nil
        claudeTimer?.invalidate(); claudeTimer = nil
    }

    func setDeepSeekAccessEnabled(_ enabled: Bool) {
        guard deepSeekAccessEnabled != enabled else { return }
        cancelDeepSeekRead()
        deepSeekAccessEnabled = enabled
        defaults.set(enabled, forKey: "macpulse.deepSeekBalanceAccessEnabled")
        deepSeekBalanceQueryFailed = false
        if enabled { refreshDeepSeek() }
        else { deepSeekBalance = nil; deepSeekModels = []; deepSeekError = nil; deepSeekProductKeyID = nil; lastDeepSeekBalanceResultAt = nil }
    }

    func refreshDeepSeek() {
        guard deepSeekAccessEnabled, !deepSeekRefreshing else { return }
        deepSeekRefreshing = true
        let generation = deepSeekGeneration
        deepSeekTask = Task { [weak self] in
            guard let self, !Task.isCancelled, self.deepSeekAccessEnabled, generation == self.deepSeekGeneration else { return }
            defer {
                if generation == self.deepSeekGeneration {
                    self.deepSeekRefreshing = false
                    self.deepSeekTask = nil
                }
            }
            var requestedWallet: String?
            do {
                let key = try self.readDeepSeekKey()
                requestedWallet = ProductQuotaAccount.deepSeekWalletID(key)
                self.selectDeepSeekWallet(requestedWallet)
                let balance = try await self.fetchDeepSeekBalance(key)
                guard self.deepSeekAccessEnabled, generation == self.deepSeekGeneration else { return }
                self.deepSeekBalance = balance
                self.lastDeepSeekBalanceResultAt = Date()
                self.deepSeekBalanceQueryFailed = false
                self.deepSeekError = nil
                do {
                    let models = try await self.fetchDeepSeekModels(key)
                    guard self.deepSeekAccessEnabled, generation == self.deepSeekGeneration else { return }
                    self.deepSeekModels = models
                }
                catch { if generation == self.deepSeekGeneration { self.deepSeekError = L10n.text("余额已更新，模型列表暂时未更新。") } }
            } catch {
                guard self.deepSeekAccessEnabled, generation == self.deepSeekGeneration else { return }
                if requestedWallet == nil { self.selectDeepSeekWallet(nil) }
                self.deepSeekBalanceQueryFailed = true
                self.lastDeepSeekBalanceResultAt = Date()
                self.deepSeekError = error.localizedDescription
            }
        }
    }

    /// Claude 额度默认开启（启动走静默 Keychain 读取）；手动关闭再重开时允许交互式读取。
    func setClaudeAccessEnabled(_ enabled: Bool) {
        guard claudeAccessEnabled != enabled, !isConfirmingClaudeAccess else { return }
        if enabled {
            isConfirmingClaudeAccess = true
            defer { isConfirmingClaudeAccess = false }
            guard confirmClaudeAccess() else { return }
        }
        cancelClaudeRead()
        claudeKeychainPaused = false
        claudeAccessEnabled = enabled
        defaults.set(enabled, forKey: Self.claudeConsentKey)
        defaults.set(enabled, forKey: Self.claudeAccessKey)
        if enabled {
            refreshClaude(accessMode: .userInitiated)
        } else {
            claudeQuota = nil
            lastClaudeProductQuota = nil
            lastClaudeProductReadAt = nil
            claudeProductFailure = nil
            publish()
        }
    }

    private func refreshCodex() {
        let reader = codexReader
        queue.async { [weak self] in
            let q = reader.read()
            Task { @MainActor in
                if let q {
                    self?.lastCodexProductQuota = q
                    self?.lastCodexProductReadAt = Date()
                }
                self?.codexQuota = q
                self?.publish()
            }
        }
    }

    private func refreshClaude(accessMode: ClaudeKeychainAccessMode = .background) {
        guard claudeAccessEnabled, claudeTask == nil else { return }
        if case .background = accessMode, claudeKeychainPaused { return }
        let fetch = fetchClaude, generation = claudeGeneration
        claudeTask = Task { [weak self] in
            guard !Task.isCancelled, self?.claudeGeneration == generation, self?.claudeAccessEnabled == true else { return }
            let q: ToolQuota?, failure: ProductQuotaFailure?
            do {
                q = try await fetch(accessMode)
                failure = q == nil ? .connection : nil
            } catch {
                q = nil
                failure = error as? ProductQuotaFailure ?? .connection
            }
            guard let self, !Task.isCancelled, generation == self.claudeGeneration, self.claudeAccessEnabled else { return }
            self.claudeTask = nil
            self.claudeProductFailure = failure
            if failure == .denied {
                // 用户点击「拒绝」或系统拦截时立即停止后台轮询，避免每 5 分钟再次弹窗。
                self.claudeKeychainPaused = true
            } else if q != nil {
                self.claudeKeychainPaused = false
                self.lastClaudeProductQuota = q
                self.lastClaudeProductReadAt = Date()
            }
            self.claudeQuota = q
            self.publish()
        }
    }

    private func cancelClaudeRead() {
        claudeGeneration &+= 1
        claudeTask?.cancel()
        claudeTask = nil
    }

    private func cancelDeepSeekRead() {
        deepSeekGeneration &+= 1
        deepSeekTask?.cancel()
        deepSeekTask = nil
        deepSeekRefreshing = false
    }

    private func selectDeepSeekWallet(_ id: String?) {
        guard deepSeekProductKeyID != id else { return }
        deepSeekProductKeyID = id
        deepSeekBalance = nil
        deepSeekModels = []
        deepSeekError = nil
        lastDeepSeekBalanceResultAt = nil
    }

    private func publish() {
        quotas = [claudeQuota, codexQuota].compactMap { $0 }
        lastRefresh = Date()
        detectResets(quotas)                                    // 直接触发刘海强提醒(不依赖通知权限)
        detectWarnings(quotas)                                  // 快用完:短暂弹一下,不持久挂条
        NotificationManager.shared.scheduleResetNotifications(quotas)  // 系统通知:尽力而为的第二通道
    }

    /// 额度快用完(5 小时额度 ≥ 85%)时,在刘海"短暂弹一下"提醒;每个额度周期只弹一次。
    private func detectWarnings(_ quotas: [ToolQuota]) {
        guard NotificationManager.shared.enabled else { return }
        let now = Date()
        var current = Set<String>()
        for q in quotas {
            for w in q.windows where w.kind == .fiveHour {
                let cycle = "\(w.id)@\(Int(w.resetsAt.timeIntervalSince1970))"
                current.insert(cycle)
                if !w.hasReset(now: now), w.usedPercent >= 85, !warnedCycles.contains(cycle) {
                    warnedCycles.insert(cycle)
                    NotchController.shared.flash(
                        NotchAlert(icon: "eye.fill",
                                   title: L10n.text("快到边啦，我帮你盯着"),
                                   subtitle: L10n.text("\(q.tool.label) 还剩约 \(QuotaFormat.duration(w.remaining(now: now)))，先写最重要的"),
                                   tint: .orange),
                        duration: 6, sound: true)
                }
            }
        }
        warnedCycles.formIntersection(current)   // 清掉已过期周期,下个周期可再提醒
    }

    /// 探测重置:旧窗口已到期 + resetsAt 进入新周期 → 弹刘海强提醒。
    /// 首次见到只建基线不弹,避免启动时补弹一堆历史。
    private func detectResets(_ quotas: [ToolQuota]) {
        let resetWindows = resetDetector.observe(quotas, now: Date())
        guard NotificationManager.shared.enabled else { return }
        for w in resetWindows {
            NotchController.shared.flash(
                NotchAlert(icon: "checkmark.circle.fill",
                           title: L10n.text("满血回来啦，可以继续了 🎉"),
                           subtitle: L10n.text("\(w.tool.label) · \(w.kind.label)已经恢复"),
                           tint: .green),
                duration: 7, sound: true)
        }
    }

    /// 最紧张的窗口(有效已用最高),用于菜单栏/强提醒
    func mostConstrained(now: Date) -> QuotaWindow? {
        quotas.flatMap { $0.windows }.max { $0.effectiveUsed(now: now) < $1.effectiveUsed(now: now) }
    }
}
