import Foundation
import Combine
import Darwin
import CryptoKit

// 与 Windows 共用格式。仅摘要参与上传，时间、Token 分量和排序都留在本机。
private struct RankingDayBucket {
    var tokens: Int64 = 0
    var costUSD = 0.0
    var lines: [String] = []

    mutating func add(_ event: PricedEvent) {
        tokens += Int64(event.totalTokens)
        costUSD += max(0, event.cost.total)
        guard event.totalTokens > 0 else { return }
        let milliseconds = Int64((event.timestamp.timeIntervalSince1970 * 1000).rounded())
        lines.append("\(milliseconds):\(event.tool.rawValue):\(event.input):\(event.output):\(event.cacheWrite):\(event.cacheRead)")
    }

    func aggregate(day: String, app: String, pricing: String) -> RankingDailyAggregate {
        let digest: String? = lines.isEmpty ? nil : SHA256.hash(
            data: Data((lines.sorted().joined(separator: "\n") + "\n").utf8)
        ).map { String(format: "%02x", $0) }.joined()
        return RankingDailyAggregate(localDay: day, totalTokens: max(0, tokens),
            estimatedCostMicroUSD: max(0, Int64((costUSD * 1_000_000).rounded())),
            pricingVersion: pricing, appVersion: app, usageDigest: digest)
    }
}

/// AI 用量中心:定时扫描本地会话 JSONL,聚合后发布给 UI。
/// 契约:扫描与计价由独立文件实现 ——
///   UsageScanner:  `final class`,`func scanAll() -> [UsageEvent]`
///                  负责发现 ~/.claude/projects/**/*.jsonl(及 Codex 会话),
///                  解析、按 messageId+requestId 去重、按文件 mtime/offset 增量缓存。
///   PricingTable:  `enum`,`static func pricing(for model: String) -> ModelPricing?`
///                  内置价格表 + 归一化后的精确匹配。
@MainActor
final class UsageStore: ObservableObject {
    // 弹窗概览固定时间窗口,与监控台 filter 解耦;今日汇总仍供菜单栏/提醒等使用。
    @Published var today = UsagePeriodSummary()
    @Published var last24Hours = UsagePeriodSummary()
    @Published var thisMonth = UsagePeriodSummary()
    @Published private(set) var menuHistory = UsageHistory()
    @Published var burnRatePerHourUSD: Double = 0     // 最近 1 小时实际花费
    @Published var monthProjectionUSD: Double = 0     // 按本月日均外推整月
    @Published var lastScan: Date?
    @Published var scanning = false
    @Published private(set) var isReaggregating = false
    @Published private(set) var sourceStatuses: [ToolSourceStatus] = []
    @Published private(set) var recentActivity: RecentAIActivity?

    // 监控台窗口:多维筛选 + 即时重聚合
    @Published var filter = UsageFilter() {
        didSet { if oldValue != filter { reaggregate() } }
    }
    @Published private(set) var dashboard = DashboardData()

    /// 供预览/离屏渲染注入现成数据(不触发扫描)
    func injectForPreview(_ d: DashboardData) { dashboard = d }

    /// 最近有活动的工具("当前在用",3 小时内才算),用于额度主角/C 位选择;
    /// 没有近期活动返回 nil,由调用方退回"用得最多"的工具。
    var activeTool: ToolKind? {
        guard let recentActivity,
              recentActivity.timestamp > Date().addingTimeInterval(-3 * 3600) else { return nil }
        return recentActivity.tool
    }

    static let refreshInterval: TimeInterval = 60

    private let catalogStore: ModelCatalogStore
    private let scanOverride: (@Sendable () -> [UsageEvent])?
    init(catalogStore: ModelCatalogStore? = nil, scanOverride: (@Sendable () -> [UsageEvent])? = nil) {
        self.catalogStore = catalogStore ?? .shared
        self.scanOverride = scanOverride
    }

    private let scanner = UsageScanner()      // Claude Code
    private let additionalScanner = AdditionalUsageScanner()
    private let codexScanner = CodexScanner()  // Codex CLI
    private var timer: Timer?
    private let scanQueue = DispatchQueue(label: "tokenmini.aiusage", qos: .utility)
    private let aggregateQueue = DispatchQueue(label: "tokenmini.aiusage.aggregate", qos: .userInitiated)
    private var priced: [PricedEvent] = []    // 计价后按时间升序常驻,重聚合只做加法不重扫
    private var dashboardCache: [UsageFilter: DashboardData] = [:]
    private var pendingCatalogRefresh = false
    private var pricingRevision = PricingTable.snapshotVersion
    private var reaggGen = 0                   // 去抖代次:只发布最新一次结果

    func start() {
        guard timer == nil else { return }
        catalogStore.onChange = { [weak self] in
            guard let self else { return }
            if self.scanning { self.pendingCatalogRefresh = true } else { self.refresh() }
        }
        catalogStore.start()
        refresh()
        // .common 模式,理由同 SystemMonitor:default 模式在 event-tracking 期间会暂停
        let t = Timer(timeInterval: Self.refreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        t.tolerance = 10
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate(); timer = nil
    }

    /// 排行榜上传用的上海时区当日总量。只返回汇总值，不暴露模型、项目、路径或会话。
    func rankingDailyAggregate(now: Date = Date()) -> RankingDailyAggregate {
        Self.rankingDailyAggregate(events: priced, now: now, appVersion: AppInfo.displayVersion, pricingVersion: pricingRevision)
    }

    /// 排行榜补传用的上海时区每日汇总列表：覆盖当月 1 日与本周一中更早者至今日（最长 34 天，匹配后端 35 天校验窗口）。
    /// 过去日期仅返回有消耗的天；今日始终包含。按日期升序排列（过去在前，今日在后）。
    func rankingBackfillAggregates(now: Date = Date()) async -> [RankingDailyAggregate] {
        let events = priced, revision = pricingRevision, version = AppInfo.displayVersion
        return await Task.detached(priority: .utility) {
            Self.rankingBackfillAggregates(events: events, now: now, appVersion: version, pricingVersion: revision)
        }.value
    }

    nonisolated static func rankingDailyAggregate(
        events: [PricedEvent],
        now: Date,
        appVersion: String,
        pricingVersion: String = PricingTable.snapshotVersion
    ) -> RankingDailyAggregate {
        var calendar = Calendar(identifier: .gregorian)
        // 不用 ! 强制解包:时区数据库异常时会直接崩;退回 UTC 只影响榜单日界,不影响本地功能。
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? TimeZone(secondsFromGMT: 8 * 3600) ?? .gmt
        let start = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: 1, to: start)
            ?? start.addingTimeInterval(86_400)
        var bucket = RankingDayBucket()
        for event in events where event.timestamp >= start && event.timestamp < end {
            bucket.add(event)
        }
        let formatter = Self.shanghaiDayFormatter(calendar: calendar)
        return bucket.aggregate(day: formatter.string(from: now), app: appVersion, pricing: pricingVersion)
    }

    nonisolated static func rankingBackfillAggregates(
        events: [PricedEvent],
        now: Date,
        appVersion: String,
        pricingVersion: String = PricingTable.snapshotVersion
    ) -> [RankingDailyAggregate] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? TimeZone(secondsFromGMT: 8 * 3600) ?? .gmt
        let todayStart = calendar.startOfDay(for: now)
        let todayEnd = calendar.date(byAdding: .day, value: 1, to: todayStart)
            ?? todayStart.addingTimeInterval(86_400)
        let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: todayStart)) ?? todayStart
        let weekday = calendar.component(.weekday, from: todayStart)
        let daysSinceMonday = (weekday + 5) % 7
        let weekStart = calendar.date(byAdding: .day, value: -daysSinceMonday, to: todayStart) ?? todayStart
        let earliestAllowed = calendar.date(byAdding: .day, value: -34, to: todayStart) ?? todayStart
        let windowStart = max(earliestAllowed, min(monthStart, weekStart))

        let formatter = Self.shanghaiDayFormatter(calendar: calendar)
        var buckets: [String: RankingDayBucket] = [:]
        for event in events where event.timestamp >= windowStart && event.timestamp < todayEnd {
            let dayKey = formatter.string(from: event.timestamp)
            buckets[dayKey, default: RankingDayBucket()].add(event)
        }

        let todayKey = formatter.string(from: todayStart)
        var results: [RankingDailyAggregate] = []
        var cursor = windowStart
        while cursor < todayEnd {
            let dayKey = formatter.string(from: cursor)
            let totals = (buckets[dayKey] ?? RankingDayBucket()).aggregate(day: dayKey, app: appVersion, pricing: pricingVersion)
            if dayKey == todayKey || totals.totalTokens > 0 || totals.estimatedCostMicroUSD > 0 {
                results.append(totals)
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return results
    }

    nonisolated private static func shanghaiDayFormatter(calendar: Calendar) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }

    func refresh() {
        guard !scanning else { return }
        scanning = true
        let scanOverride = self.scanOverride
        let scanner = self.scanner
        let codexScanner = self.codexScanner
        let additionalScanner = self.additionalScanner
        let filter = self.filter
        let filterGeneration = reaggGen
        PricingTable.reloadCustomPrices()
        let snapshot = PricingSnapshot(catalog: catalogStore.catalog, overrides: PricingTable.customPrices())
        scanQueue.async { [weak self] in
            // 整轮 Foundation 文件遍历/JSON 解码放进一个外层池。只有池先排空，
            // malloc 才能识别并归还扫描时产生的小对象页；仅给逐块解析套池仍会
            // 让 resourceValues/URL/Decoder 的临时对象拖到 GCD block 结束。
            let scanResult = autoreleasepool { () -> (
                priced: [PricedEvent], summary: AggregateResult,
                dashboard: DashboardData, alertDashboard: DashboardData,
                recentActivity: RecentAIActivity?, statuses: [ToolSourceStatus]
            ) in
                // 合并多数据源:Claude Code + Codex CLI(各自内部已防重,来源不重叠可直接拼)
                var events: [UsageEvent]
                var statuses: [ToolSourceStatus] = []
                if let scanOverride {
                    events = scanOverride()
                } else {
                    events = scanner.scanAll()
                    events.append(contentsOf: codexScanner.scanAll())
                    let additional = additionalScanner.scanAll()
                    events = UsageImport.join(native: events, additional: additional.events)
                    statuses = [ToolKind.claude, .codex].map { tool in
                        let count = events.filter { $0.sourceApp == tool.rawValue }.count
                        let extra = additional.statuses.first { $0.tool == tool }.map { " · " + $0.detail } ?? ""
                        if tool == .codex {
                            var detail = L10n.text("本地记录与计量账本 · 已读取 \(codexScanner.compressedFiles) 个压缩文件")
                            if codexScanner.readFailures > 0 { detail += L10n.text("；\(codexScanner.readFailures) 个文件读取失败，保留已核实记录") }
                            if codexScanner.historyPersistenceFailed { detail += L10n.text("；计量账本保存异常，请保留原会话") }
                            return ToolSourceStatus(tool: tool, count: count, detail: detail + extra)
                        }
                        let detail = count > 0 ? L10n.text("本地记录 · 自动更新") : L10n.text("近一年未发现可读取用量")
                        return ToolSourceStatus(tool: tool, count: count, detail: detail + extra)
                    } + additional.statuses.filter { $0.tool != .claude && $0.tool != .codex }
                }
                let now = Date()
                var priced = events.map { PricedEvent.from($0, snapshot: snapshot) }        // 一次计价定型
                priced.sort { $0.timestamp < $1.timestamp }                                  // 升序排列:热路径日期分桶命中率 99.9%
                let result = Self.aggregate(priced: priced, now: now)   // 今日一瞥固定桶
                let dash = UsageAggregator.run(priced, filter: filter, now: now, calendar: .current, unfilteredHistory: result.history)
                let alertDash = UsageAggregator.run(
                    priced, filter: UsageFilter(time: .today), now: now, calendar: .current, includeActivity: false,
                    includeWorkbench: false)
                return (priced, result, dash, alertDash, Self.latestActivity(in: priced), statuses)
            }
            malloc_zone_pressure_relief(nil, 0)
            Task { @MainActor in
                guard let self else { return }
                self.priced = scanResult.priced
                self.dashboardCache.removeAll(keepingCapacity: true)
                self.dashboardCache[filter] = scanResult.dashboard
                self.pricingRevision = snapshot.revision
                self.sourceStatuses = scanResult.statuses
                self.recentActivity = scanResult.recentActivity
                self.today = scanResult.summary.today
                self.last24Hours = scanResult.summary.last24Hours
                self.thisMonth = scanResult.summary.thisMonth
                self.menuHistory = scanResult.summary.history
                self.burnRatePerHourUSD = scanResult.summary.burnRate
                self.monthProjectionUSD = scanResult.summary.projection
                let filterUnchanged = self.reaggGen == filterGeneration
                // Invalidate delayed aggregations that captured the previous priced array.
                self.reaggGen &+= 1
                if filterUnchanged {
                    self.dashboard = scanResult.dashboard
                    self.isReaggregating = false
                } else {
                    // 扫描期间筛选被修改:旧筛选结果不能覆盖新筛选;用刚扫到的数据重算。
                    self.reaggregate()
                }
                self.prewarmPreset(.last30Days, priced: scanResult.priced, history: scanResult.summary.history)
                self.lastScan = Date()
                self.scanning = false
                if self.pendingCatalogRefresh { self.pendingCatalogRefresh = false; self.refresh() }
                let topProject = scanResult.alertDashboard.insight.topProject.map {
                    DisplaySettings.shared.projectName($0)
                }
                NotificationManager.shared.evaluateCostAlerts(
                    hourlyUSD: scanResult.alertDashboard.burn.perHourUSD,
                    todayUSD: scanResult.alertDashboard.overview.totalCostUSD,
                    topProject: topProject)
            }
        }
    }

    nonisolated static func latestActivity(in events: [PricedEvent]) -> RecentAIActivity? {
        guard let latest = events.max(by: { $0.timestamp < $1.timestamp }) else { return nil }
        return RecentAIActivity(tool: latest.tool, model: latest.model, timestamp: latest.timestamp)
    }

    /// 筛选变更:只重聚合内存事件表,走独立高优先级 aggregateQueue,绝不被后台扫描阻塞;
    /// 同扫描周期内已算过的预设/筛选直接 0ms 命中缓存。
    private func reaggregate() {
        reaggGen &+= 1
        let gen = reaggGen
        let filter = self.filter
        if let cached = dashboardCache[filter] {
            dashboard = cached
            isReaggregating = false
            return
        }
        isReaggregating = true
        let priced = self.priced
        let history = menuHistory
        let dataStamp = history.scannedAt
        aggregateQueue.asyncAfter(deadline: .now() + 0.015) { [weak self] in
            let dash = UsageAggregator.run(priced, filter: filter, now: dataStamp ?? Date(), calendar: .current, unfilteredHistory: history)
            Task { @MainActor in
                guard let self else { return }
                if self.menuHistory.scannedAt == dataStamp {
                    self.dashboardCache[filter] = dash
                    if self.dashboardCache.count > 24 {
                        self.dashboardCache.removeAll(keepingCapacity: true)
                        self.dashboardCache[filter] = dash
                    }
                }
                guard self.reaggGen == gen else { return }  // 被更晚筛选取代则丢弃
                self.dashboard = dash
                self.isReaggregating = false
            }
        }
    }

    private func prewarmPreset(_ range: UsageFilter.TimeRange, priced: [PricedEvent], history: UsageHistory) {
        let presetFilter = UsageFilter(time: range)
        guard dashboardCache[presetFilter] == nil else { return }
        let dataStamp = history.scannedAt
        aggregateQueue.async { [weak self] in
            let dash = UsageAggregator.run(priced, filter: presetFilter, now: dataStamp ?? Date(), calendar: .current, unfilteredHistory: history)
            Task { @MainActor in
                guard let self, self.menuHistory.scannedAt == dataStamp else { return }
                self.dashboardCache[presetFilter] = dash
            }
        }
    }

    // MARK: - 聚合(纯函数,便于测试)

    struct AggregateResult {
        var today = UsagePeriodSummary()
        var last24Hours = UsagePeriodSummary()
        var thisMonth = UsagePeriodSummary()
        var history = UsageHistory()
        var burnRate: Double = 0
        var projection: Double = 0
    }

    nonisolated static func aggregate(events: [UsageEvent], now: Date, snapshot: PricingSnapshot? = nil) -> AggregateResult {
        aggregate(priced: events.map { PricedEvent.from($0, snapshot: snapshot) }, now: now)
    }

    nonisolated static func aggregate(priced events: [PricedEvent], now: Date, calendar cal: Calendar = .current) -> AggregateResult {
        let todayStart = cal.startOfDay(for: now)
        let monthStart = cal.dateInterval(of: .month, for: now)?.start ?? todayStart
        let hourAgo = now.addingTimeInterval(-3600)
        let historyStart = UsageAggregator.timeBounds(.lastYear, now: now, cal: cal).0
        var result = AggregateResult()
        result.history.scannedAt = now
        let rollingStart = now.addingTimeInterval(-86_400)
        var currentDay = DateInterval(start: .distantPast, duration: 0)
        for e in events where e.timestamp >= historyStart && e.timestamp < now {
            if e.timestamp < currentDay.start || e.timestamp >= currentDay.end {
                guard let day = cal.dateInterval(of: .day, for: e.timestamp) else { continue }
                currentDay = day
            }
            let tally = UsageTally(e)
            result.history.record(tally, at: e.timestamp, day: currentDay.start)
            if e.timestamp >= rollingStart {
                add(&result.last24Hours, e, tally.costUSD)
            }
            if e.timestamp >= todayStart { add(&result.today, e, tally.costUSD) }
            if e.timestamp >= monthStart { add(&result.thisMonth, e, tally.costUSD) }
            if e.timestamp >= hourAgo { result.burnRate += tally.costUSD }
        }

        // 整月外推:本月日均 × 当月天数
        let dayOfMonth = cal.component(.day, from: now)
        let daysInMonth = cal.range(of: .day, in: .month, for: now)?.count ?? 30
        if dayOfMonth > 0 {
            result.projection = result.thisMonth.totalCostUSD / Double(dayOfMonth) * Double(daysInMonth)
        }
        return result
    }

    private nonisolated static func add(_ s: inout UsagePeriodSummary, _ e: PricedEvent, _ cost: Double) {
        s.totalCostUSD += cost
        s.inputTokens += e.input
        s.outputTokens += e.output
        s.cacheCreationTokens += e.cacheWrite
        s.cacheReadTokens += e.cacheRead
        s.eventCount += 1
        var m = s.byModel[e.model] ?? ModelUsage()
        m.costUSD += cost
        m.inputTokens += e.input
        m.outputTokens += e.output
        m.cacheCreationTokens += e.cacheWrite
        m.cacheReadTokens += e.cacheRead
        m.eventCount += 1
        s.byModel[e.model] = m
    }
}
