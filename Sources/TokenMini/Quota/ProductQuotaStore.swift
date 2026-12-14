import Foundation
import Combine

@MainActor
final class ProductQuotaConnectionStore: ObservableObject {
    typealias Read = @Sendable (ProductQuotaConnection) async throws -> ProductQuotaReceipts.Reading
    @Published private(set) var accounts: [ProductQuotaConnection]
    @Published private(set) var refreshing: Set<UUID> = []
    private let defaults: UserDefaults
    private let read: Read
    private let clock: () -> Date
    private let pollInterval: TimeInterval
    private let key = "tokenmini.productQuota.connections.v1"
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private var lastAttempt: [UUID: Date] = [:]
    private var timer: Timer?

    init(defaults: UserDefaults, clock: @escaping () -> Date = Date.init, pollInterval: TimeInterval = 60,
         read: @escaping Read = { try await ProductQuotaTransport.fetch($0) }) {
        self.defaults = defaults
        self.clock = clock
        self.pollInterval = pollInterval
        self.read = read
        let cached = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([ProductQuotaConnection].self, from: $0) } ?? []
        accounts = cached.map(Self.restoreCachedModelScope)
    }

    private static func restoreCachedModelScope(_ connection: ProductQuotaConnection) -> ProductQuotaConnection {
        guard [.miniMaxCN, .miniMaxGlobal, .antigravity].contains(connection.source), var snapshot = connection.snapshot else { return connection }
        // Old caches retained the display label only. The localized "shared plan" marker is ours;
        // leave all other untyped pools available on the product until a fresh receipt supplies their exact IDs.
        let shared = Set((L10n.catalog["套餐共享"] ?? [:]).values).union(["套餐共享"])
        for index in snapshot.meters.indices where snapshot.meters[index].modelIDs == nil && snapshot.meters[index].modelGroup == nil {
            let label = snapshot.meters[index].label
            let title = label.components(separatedBy: " · ").first ?? label
            if connection.source == .antigravity || !shared.contains(title) { snapshot.meters[index].modelGroup = title }
        }
        var restored = connection
        restored.snapshot = snapshot
        return restored
    }

    func start() {
        guard timer == nil else { return }
        lastAttempt.removeAll()
        refreshDue()
        let timer = Timer(timeInterval: pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshDue() }
        }
        timer.tolerance = min(5, pollInterval / 10)
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        for task in tasks.values { task.cancel() }
        tasks.removeAll()
        refreshing.removeAll()
        lastAttempt.removeAll()
    }

    func refreshDue() {
        let now = clock()
        for account in accounts {
            if account.source == .file || lastAttempt[account.id].map({ now.timeIntervalSince($0) >= 295 }) != false {
                refresh(account.id)
            }
        }
    }

    func refresh(_ id: UUID) {
        guard tasks[id] == nil, let account = accounts.first(where: { $0.id == id }) else { return }
        lastAttempt[id] = clock()
        refreshing.insert(id)
        let read = self.read
        tasks[id] = Task { [weak self] in
            guard !Task.isCancelled else { return }
            let result: Result<ProductQuotaReceipts.Reading, ProductQuotaFailure>
            do { result = .success(try await read(account)) }
            catch { result = .failure(error as? ProductQuotaFailure ?? .connection) }
            guard !Task.isCancelled, let self, let index = self.accounts.firstIndex(where: { $0.id == id }) else { return }
            switch result {
            case .success(let reading):
                if let previous = self.accounts[index].accountID, previous != reading.identity {
                    self.accounts[index].failure = .identity
                } else if let previous = self.accounts[index].snapshot, previous.asOf > reading.snapshot.asOf {
                    self.accounts[index].failure = .malformed
                } else {
                    self.accounts[index].snapshot = reading.snapshot
                    self.accounts[index].accountID = reading.identity
                    self.accounts[index].lastSuccess = self.clock()
                    self.accounts[index].failure = nil
                }
            case .failure(let failure):
                self.accounts[index].failure = failure
            }
            self.accounts[index].lastResultAt = self.clock()
            self.refreshing.remove(id)
            self.tasks[id] = nil
            self.persist()
        }
    }

    func add(tool: ToolKind, source: ProductQuotaSource, account: String, key: String = "",
             file: URL? = nil, plan: ArkQuotaPlan? = nil,
             tencentRegion: TencentQuotaRegion? = nil, tencentPlan: TencentQuotaPlan? = nil) throws {
        guard source.supports(tool) else { throw ProductQuotaFailure.identity }
        let now = clock()
        let alias = source == .antigravity ? "Antigravity CLI" : account
        var connection = ProductQuotaConnection(id: UUID(), tool: tool, account: alias, source: source, arkPlan: plan,
                                               tencentPlan: tencentPlan, tencentRegion: tencentRegion)
        if source == .tencent && (tencentRegion == nil || tencentPlan == nil) { throw ProductQuotaFailure.account }
        if source == .file {
            guard let file else { throw ProductQuotaFailure.file }
            let reading = try ProductQuotaReceipts.read(ProductQuotaTransport.localData(at: file), for: connection, now: now)
            guard let identity = reading.identity else { throw ProductQuotaFailure.identity }
            connection = .init(id: connection.id, tool: tool, account: identity, source: source,
                               filePath: file.standardizedFileURL.path, accountID: identity, snapshot: reading.snapshot, lastSuccess: now, lastResultAt: now)
        } else {
            guard ProductQuotaReceipts.text(alias) == alias,
                  source != .ark || (ProductQuotaTransport.validProfile(alias) && plan != nil) else { throw ProductQuotaFailure.account }
        }
        guard !accounts.contains(where: {
            ($0.source == source && $0.tool == tool && $0.account == connection.account && $0.arkPlan == plan
                && $0.tencentPlan == tencentPlan && $0.tencentRegion == tencentRegion)
                || (connection.filePath != nil && $0.filePath == connection.filePath)
        }) else { throw ProductQuotaFailure.duplicate }
        if source.endpoint != nil {
            try ProductQuotaKeychain.save(key, connection: connection)
            if source == .deepSeek { connection.walletKeyID = ProductQuotaAccount.deepSeekWalletID(key) }
        }
        accounts.append(connection)
        persist()
        if source == .file { lastAttempt[connection.id] = now } else { refresh(connection.id) }
    }

    func remove(_ id: UUID) throws {
        guard let connection = accounts.first(where: { $0.id == id }) else { return }
        if connection.source.endpoint != nil { try ProductQuotaKeychain.remove(id) }
        tasks.removeValue(forKey: id)?.cancel()
        refreshing.remove(id)
        lastAttempt[id] = nil
        accounts.removeAll { $0.id == id }
        persist()
    }

    private func persist() { if let data = try? JSONEncoder().encode(accounts) { defaults.set(data, forKey: key) } }
}

@MainActor
extension QuotaStore {
    var connectedProductTools: Set<ToolKind> { Set(productQuotaAccounts(tools: []).flatMap(\.products)) }

    func compactQuotaText(for tool: ToolKind, now: Date, models: Set<String> = []) -> String? {
        let accounts = productQuotaAccounts(tools: [tool], models: models)
        guard !accounts.isEmpty else { return nil }
        let values = accounts.prefix(2).map { account -> String in
            let text: String
            if account.error != nil { text = L10n.text("读取异常 · 当前余量未知") }
            else if let snapshot = account.snapshot {
                if snapshot.meters.allSatisfy({ snapshot.expired($0, now: now) }) {
                    let allReset = !snapshot.meters.isEmpty && snapshot.meters.allSatisfy {
                        ($0.resetsAt.map { $0 <= now } ?? false) || ($0.periodEnd.map { $0 <= now } ?? false)
                    }
                    text = allReset ? L10n.text("周期已重置 · 待同步") : L10n.text("快照待刷新")
                } else {
                    text = account.compactText(now: now) ?? L10n.text("当前余量未知")
                }
            } else { text = L10n.text("已接入 · 等待额度") }
            return accounts.count == 1 ? text : account.name + " · " + text
        }
        let prefix = accounts.count > 1 ? L10n.text("\(accounts.count) 个额度账户") + " · " : ""
        return prefix + values.joined(separator: " / ")
    }

    func productQuotaAccounts(tools: Set<ToolKind>, models: Set<String> = []) -> [ProductQuotaAccount] {
        var result: [ProductQuotaAccount] = productConnections.accounts.map { account in
            let source = account.source.endpoint?.host ?? account.source.title
            let name = account.source == .antigravity ? L10n.text("当前 CLI 登录身份") : account.account
            return .init(id: account.id.uuidString, tool: account.tool, name: name, source: source,
                         snapshot: account.snapshot, lastSuccess: account.lastSuccess, error: account.failure?.errorDescription,
                         walletKeyID: account.walletKeyID, lastResultAt: account.lastResultAt)
        }
        for tool: ToolKind in [.claude, .codex] {
            let q = quotas.first { $0.tool == tool }
            let previous = tool == .claude ? lastClaudeProductQuota : lastCodexProductQuota
            guard q != nil || previous != nil || (tool == .claude && claudeAccessEnabled && claudeProductFailure != nil) else { continue }
            let receipt = q ?? previous
            let snapshot: ProductQuotaSnapshot? = receipt.flatMap { receipt in
                guard receipt.reportedTimeIsValid else { return nil }
                let meters = receipt.windows.map {
                    ProductQuotaMeter(label: $0.kind.label, percentLeft: $0.reportedPercentIsValid ? 100 - $0.usedPercent : nil, resetsAt: $0.resetsAt)
                }
                let validUntil: Date
                if tool == .codex {
                    let latestReset = meters.compactMap(\.resetsAt).filter { $0 > receipt.asOf }.max()
                    validUntil = max(receipt.asOf.addingTimeInterval(86400), latestReset ?? .distantPast)
                } else {
                    validUntil = receipt.asOf.addingTimeInterval(900)
                }
                return ProductQuotaSnapshot(asOf: receipt.asOf, validUntil: validUntil, meters: meters)
            }
            let name = L10n.text("本机账户") + (receipt?.plan.map { " · " + $0 } ?? "")
            var error: String?
            if tool == .claude, let failure = claudeProductFailure {
                error = failure.errorDescription
            } else if receipt?.reportedTimeIsValid == false || receipt?.windows.allSatisfy({ !$0.reportedPercentIsValid }) == true {
                error = ProductQuotaFailure.malformed.errorDescription
            } else if q == nil && previous != nil {
                error = ProductQuotaFailure.connection.errorDescription
            }
            result.append(.init(id: "native-" + tool.rawValue, tool: tool, name: name,
                                source: tool == .codex ? L10n.text("本地会话额度回执") : L10n.text("Claude 账户用量接口"),
                                snapshot: snapshot, lastSuccess: tool == .codex ? lastCodexProductReadAt : lastClaudeProductReadAt,
                                error: error))
        }
        // The legacy key may originate in the environment or Harness. Its balance belongs to the API wallet.
        if deepSeekAccessEnabled {
            let snapshot = deepSeekBalance.map { balance in
                ProductQuotaSnapshot(asOf: balance.asOf, validUntil: balance.asOf.addingTimeInterval(900),
                    meters: balance.amounts.map { .init(label: L10n.text("账户余额"), unit: $0.currency, remaining: Double($0.total)) },
                    available: balance.available)
            }
            result.append(.init(id: "native-deepseek", tool: .deepseekAPI, name: L10n.text("本机 API 账户"),
                                source: "api.deepseek.com", snapshot: snapshot,
                                lastSuccess: snapshot?.asOf, error: deepSeekBalanceQueryFailed ? deepSeekError : nil,
                                walletKeyID: deepSeekProductKeyID, lastResultAt: lastDeepSeekBalanceResultAt))
        }
        return Self.uniqueQuotaAccounts(result).compactMap { account in
            guard tools.isEmpty || !tools.isDisjoint(with: account.products) else { return nil }
            guard !models.isEmpty else { return account }
            guard var snapshot = account.snapshot else { return nil }
            // Without a product source from usage, an account-wide wallet must prove its own model connection.
            if tools.isEmpty && !snapshot.meters.contains(where: { $0.modelIDs.map { !models.isDisjoint(with: $0) } == true }) {
                return nil
            }
            snapshot.meters = snapshot.meters.filter { $0.matches(models: models) }
            guard !snapshot.meters.isEmpty else { return nil }
            var scoped = account
            scoped.snapshot = snapshot
            return scoped
        }
    }

    func modelQuotaProducts(tools: Set<ToolKind>) -> [String: Set<ToolKind>] {
        var result: [String: Set<ToolKind>] = [:]
        for account in productQuotaAccounts(tools: tools) {
            let products = tools.isEmpty ? account.products : tools.intersection(account.products)
            for meter in account.snapshot?.meters ?? [] where meter.valueText != nil {
                for model in meter.modelIDs ?? [] { result[model, default: []].formUnion(products) }
            }
        }
        return result
    }

    static func uniqueQuotaAccounts(_ accounts: [ProductQuotaAccount]) -> [ProductQuotaAccount] {
        var seen = Set<String>()
        let wallets = Dictionary(grouping: accounts.compactMap { a in a.walletKeyID.map { ($0, a) } }, by: { $0.0 })
        return accounts.compactMap { account in
            guard let key = account.walletKeyID, let matches = wallets[key]?.map(\.1), matches.count > 1 else { return account }
            guard seen.insert(key).inserted else { return nil }
            let best = matches.filter { $0.snapshot != nil }.max { ($0.lastSuccess ?? .distantPast) < ($1.lastSuccess ?? .distantPast) } ?? account
            let latest = matches.max { ($0.lastResultAt ?? $0.lastSuccess ?? .distantPast) < ($1.lastResultAt ?? $1.lastSuccess ?? .distantPast) } ?? best
            let names = Set(matches.map(\.name)).sorted().joined(separator: " / ")
            let tools = Set(matches.flatMap(\.products))
            return ProductQuotaAccount(id: account.id, tool: tools.contains(.deepseekAPI) ? .deepseekAPI : account.tool,
                                       name: names, source: best.source, snapshot: best.snapshot, lastSuccess: best.lastSuccess,
                                       error: latest.error, linkedTools: tools, walletKeyID: key, lastResultAt: latest.lastResultAt)
        }
    }
}
