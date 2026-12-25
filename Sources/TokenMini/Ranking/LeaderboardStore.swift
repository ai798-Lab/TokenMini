import Combine
import Foundation

@MainActor
final class LeaderboardStore: ObservableObject {
    @Published var metric: RankingMetric = .tokens
    @Published var period: RankingPeriod = .day
    @Published private(set) var isJoined = false
    @Published private(set) var profile: RankingProfile?
    @Published private(set) var ranking: RankingListResponse?
    @Published private(set) var rankingError: String?
    @Published private(set) var me: RankingMeResponse?
    @Published private(set) var loading = false
    @Published private(set) var signingIn = false
    @Published private(set) var sendingOtp = false
    @Published private(set) var savingProfile = false
    @Published private(set) var syncing = false
    @Published private(set) var lastSyncAt: Date?
    @Published var message: String?

    private let api: ZopcRankingAPIClient
    private let persistTokens: Bool
    private weak var usage: UsageStore?
    private var usageScanObservation: AnyCancellable?
    private var accessToken: String?
    private var refreshToken: String?
    private var refreshTask: Task<RankingRefreshResponse, Swift.Error>?
    private var uploadedDayFingerprints: [String: String] = [:]
    private var preparingUpload = false
    // 仅用于排行榜。与可选的产品统计分开，退出登录或升级均沿用同一个随机值。
    private lazy var rankingDeviceID = persistTokens ? Self.installationID(in: .standard) : UUID().uuidString.lowercased()
    static func installationID(in defaults: UserDefaults) -> String {
        let key = "tokenmini.ranking.installationID.v1"
        if let saved = defaults.string(forKey: key), let id = UUID(uuidString: saved) {
            return id.uuidString.lowercased()
        }
        let id = UUID().uuidString.lowercased()
        defaults.set(id, forKey: key)
        return id
    }
    private static let uploadedDaysDefaultsKey = "tokenmini.ranking.uploadedDayFingerprints.v1"
    private let uploadIntervalSeconds: TimeInterval = 15 * 60
    private let uploadJitterSeconds: TimeInterval = Double(Int.random(in: 0...120))
    private var started = false
    private var syncedInitialScan = false

    var snapshotUpdatedAt: Date? {
        guard let raw = ranking?.updatedAt, !raw.isEmpty else { return nil }
        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = isoFrac.date(from: raw) { return date }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        return iso.date(from: raw)
    }

    /// 紧凑浮窗入口卡片的副标题（随当前选中的日/周/月榜动态展示）。
    var compactStandingSummary: String {
        if isJoined, let me {
            let tRank = me.tokens.rank.map { String(format: "#%02d", $0) } ?? "--"
            let cRank = me.cost.rank.map { String(format: "#%02d", $0) } ?? "--"
            return L10n.text("\(period.label) Token \(tRank) · 消费 \(cRank)")
        }
        return L10n.text("查看你的 Token 消耗排在第几")
    }

    var refreshIntervalMinutes: Int {
        max(1, (ranking?.refreshIntervalSeconds ?? 900) / 60)
    }

    init(
        baseURL: URL = AppInfo.zopcAPIBase,
        sessionConfiguration: URLSessionConfiguration? = nil,
        persistTokens: Bool = true
    ) {
        self.api = ZopcRankingAPIClient(baseURL: baseURL, sessionConfiguration: sessionConfiguration)
        self.persistTokens = persistTokens
        if persistTokens, let session = RankingKeychain.loadSession() {
            accessToken = session.accessToken
            refreshToken = session.refreshToken
            isJoined = accessToken != nil || refreshToken != nil
            if let saved = UserDefaults.standard.dictionary(forKey: Self.uploadedDaysDefaultsKey) as? [String: String] {
                // 清理旧版本在首次扫描前误写入的 0:0 指纹，确保升级后立即补传当日真实消耗。
                uploadedDayFingerprints = saved.filter { $0.value != "0:0" }
            }
        }
    }

    func start(usage: UsageStore) {
        guard !started else { return }
        started = true
        self.usage = usage
        usageScanObservation = usage.$lastScan
            .compactMap { $0 }
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    let isFirstRealScan = !self.syncedInitialScan
                    await self.syncIfNeeded(force: isFirstRealScan)
                }
            }
        guard isJoined else { return }
        Task { [weak self] in
            guard let self else { return }
            if usage.lastScan != nil {
                await self.syncIfNeeded(force: true)
            }
            await self.load()
        }
    }

    /// 打开排行榜窗口或切换指标/周期时调用。公开榜单不要求登录。
    func load() async {
        loading = true
        rankingError = nil
        let selectedMetric = metric
        let selectedPeriod = period
        do {
            if isJoined {
                await syncIfNeeded()
                async let publicResult: RankingListResponse = authorized { token in
                    try await self.api.rankings(metric: selectedMetric, period: selectedPeriod, accessToken: token)
                }
                async let myResult: RankingMeResponse = authorized { token in
                    try await self.api.myRanking(period: selectedPeriod, accessToken: token)
                }
                let (nextRanking, nextMe) = try await (publicResult, myResult)
                guard metric == selectedMetric, period == selectedPeriod else { loading = false; return }
                me = nextMe
                profile = nextMe.profile
                ranking = Self.reconcileOwnEntry(in: nextRanking, with: nextMe.profile)
            } else {
                let nextRanking = try await api.rankings(metric: selectedMetric, period: selectedPeriod, accessToken: nil)
                guard metric == selectedMetric, period == selectedPeriod else { loading = false; return }
                ranking = nextRanking
                me = nil
            }
        } catch {
            rankingError = readable(error)
        }
        loading = false
    }

    // MARK: - App 内嵌 ZOPC 账号登录（手机号验证码 + 海外访问码）

    func sendOTP(phone: String) async throws -> Int {
        guard !sendingOtp else { return 60 }
        sendingOtp = true
        message = nil
        defer { sendingOtp = false }
        let normalized = Self.normalizePhoneInput(phone)
        let response = try await api.sendOTP(phone: normalized)
        return response.retryAfterSeconds ?? 60
    }

    func loginWithOTP(phone: String, code: String) async throws {
        guard !signingIn else { return }
        signingIn = true
        message = nil
        defer { signingIn = false }
        let normalized = Self.normalizePhoneInput(phone)
        let trimmedCode = code.trimmingCharacters(in: .whitespacesAndNewlines)
        let auth = try await api.verifyOTP(phone: normalized, code: trimmedCode)
        try persist(access: auth.token, refresh: auth.refreshToken)
        isJoined = true
        await syncIfNeeded(force: true)
        await load()
    }

    func loginWithSpecialCode(_ code: String) async throws {
        guard !signingIn else { return }
        signingIn = true
        message = nil
        defer { signingIn = false }
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        let auth = try await api.specialLogin(code: trimmed)
        try persist(access: auth.token, refresh: nil)
        isJoined = true
        await syncIfNeeded(force: true)
        await load()
    }

    // MARK: - 资料编辑（直写 ZOPC 官网用户资料体系并即时同步回排行榜）

    func updateNickname(_ rawNickname: String) async throws {
        guard isJoined, !savingProfile else { return }
        savingProfile = true
        message = nil
        defer { savingProfile = false }
        let trimmed = rawNickname.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 24 else {
            throw RankingAPIError.server(L10n.text("昵称长度需在 1 至 24 个字符之间"), 400)
        }
        let updated = try await authorized { token in
            try await self.api.updateNickname(trimmed, accessToken: token)
        }
        if var next = profile {
            next.nickname = updated.nickname ?? trimmed
            profile = next
        }
        if var next = me {
            next.profile.nickname = updated.nickname ?? trimmed
            me = next
        }
        if let current = ranking {
            ranking = Self.reconcileOwnEntry(in: current, with: profile)
        }
        await load()
    }

    func selectBuiltinAvatar(_ avatarId: String) async throws {
        guard isJoined, !savingProfile else { return }
        savingProfile = true
        message = nil
        defer { savingProfile = false }
        let expectedVersion = try await currentAvatarProfileVersion()
        let result = try await authorized { token in
            try await self.api.selectBuiltinAvatar(
                avatarId: avatarId,
                expectedProfileVersion: expectedVersion,
                idempotencyKey: Self.makeIdempotencyKey(),
                accessToken: token
            )
        }
        applyAvatarMutation(result)
        await load()
    }

    func uploadCustomAvatar(from fileURL: URL) async throws {
        guard isJoined, !savingProfile else { return }
        savingProfile = true
        message = nil
        defer { savingProfile = false }
        let rawData = try Data(contentsOf: fileURL)
        let processed = try ZopcAvatarImageProcessor.processSquare512PNG(from: rawData)
        let expectedVersion = try await currentAvatarProfileVersion()
        let key = Self.makeIdempotencyKey()

        let intent = try await authorized { token in
            try await self.api.requestAvatarUploadIntent(
                checksumSha256: processed.sha256Hex,
                size: processed.pngData.count,
                mime: processed.mime,
                width: processed.width,
                height: processed.height,
                expectedProfileVersion: expectedVersion,
                idempotencyKey: key,
                accessToken: token
            )
        }
        try await api.putAvatarBytes(
            uploadUrl: intent.uploadUrl,
            headers: intent.requiredHeaders,
            data: processed.pngData
        )
        let committed = try await authorized { token in
            try await self.api.commitCustomAvatar(
                quarantineKey: intent.quarantineKey,
                checksumSha256: processed.sha256Hex,
                size: processed.pngData.count,
                mime: processed.mime,
                width: processed.width,
                height: processed.height,
                expectedProfileVersion: expectedVersion,
                idempotencyKey: key,
                accessToken: token
            )
        }
        applyAvatarMutation(committed)
        await load()
    }

    // MARK: - 隐私设置、退出与每日汇总上报

    func setPublicProfile(_ enabled: Bool) async {
        guard isJoined else { return }
        message = nil
        do {
            try await authorized { token in
                try await self.api.setPrivacy(publicProfile: enabled, accessToken: token)
            }
            if var next = profile {
                next.publicProfile = enabled
                next.displayMode = enabled ? "public" : "masked"
                profile = next
            }
            if var next = me {
                next.profile.publicProfile = enabled
                next.profile.displayMode = enabled ? "public" : "masked"
                me = next
            }
            if let current = ranking {
                ranking = Self.reconcileOwnEntry(in: current, with: profile)
            }
            await load()
        } catch {
            message = readable(error)
        }
    }

    /// 退出排行榜：服务端删除榜单数据，本地清理钥匙串会话（保留 ZOPC 官网账号本身）。
    func leave() async {
        guard isJoined else { return }
        message = nil
        do {
            try await authorized { token in
                try await self.api.leaveRanking(accessToken: token)
            }
            clearLocalSession()
            rankingError = nil
            await load()
        } catch {
            message = readable(error)
        }
    }

    func syncIfNeeded(force: Bool = false) async {
        // 首次本地日志扫描完成前绝不上报，避免用空的 0:0 覆盖服务端已有记录并触发 15 分钟节流锁死真实上报。
        guard isJoined, let usage, let sampledAt = usage.lastScan, !syncing, !preparingUpload else { return }
        preparingUpload = true
        let allAggregates = await usage.rankingBackfillAggregates(now: sampledAt)
        preparingUpload = false
        guard isJoined, let todayDay = allAggregates.last?.localDay else { return }
        // 绝不上报 0:0：零消耗不会上榜，且严禁覆盖同日已有正值记录（如多设备或重启过渡态）。
        let aggregates = allAggregates.compactMap { summary -> RankingDailyAggregate? in
            guard summary.totalTokens > 0 || summary.estimatedCostMicroUSD > 0 else { return nil }
            var upload = summary
            upload.deviceID = rankingDeviceID
            upload.sampledAtMs = Int64(sampledAt.timeIntervalSince1970 * 1000)
            return upload
        }
        guard !aggregates.isEmpty else {
            syncedInitialScan = true
            return
        }

        // 旧版仅存总量和费用，首次升级时即使总量没变也要补传设备身份。
        let changed = aggregates.filter { uploadedDayFingerprints[$0.localDay] != $0.uploadFingerprint }
        let historicalPending = changed.filter { $0.localDay != todayDay }
        let todayPending = changed.first { $0.localDay == todayDay }

        let withinThrottleWindow: Bool = {
            guard let lastSyncAt else { return false }
            return Date().timeIntervalSince(lastSyncAt) < uploadIntervalSeconds + uploadJitterSeconds
        }()

        // 历史日补传（如首次登录、跨月、补昨晚跨日数据）立即执行一次；当日增量保持 15 分钟 + 随机抖动节流。
        var toUpload = historicalPending
        if let todayPending, force || !historicalPending.isEmpty || !withinThrottleWindow {
            toUpload.append(todayPending)
        }
        guard !toUpload.isEmpty else {
            if force || !withinThrottleWindow { syncedInitialScan = true }
            return
        }

        syncing = true
        var uploadedAny = false
        do {
            for aggregate in toUpload {
                try await authorized { token in
                    try await self.api.upload(aggregate, accessToken: token)
                }
                uploadedDayFingerprints[aggregate.localDay] = aggregate.uploadFingerprint
                uploadedAny = true
            }
            persistUploadedDayFingerprints()
            syncedInitialScan = true
            lastSyncAt = Date()
            message = nil
            async let refreshedMe: RankingMeResponse? = try? authorized { token in
                try await self.api.myRanking(period: self.period, accessToken: token)
            }
            async let refreshedList: RankingListResponse? = try? authorized { token in
                try await self.api.rankings(metric: self.metric, period: self.period, accessToken: token)
            }
            let (nextMe, nextList) = await (refreshedMe, refreshedList)
            if let nextMe {
                me = nextMe
                profile = nextMe.profile
            }
            if let nextList {
                ranking = Self.reconcileOwnEntry(in: nextList, with: profile)
            }
        } catch {
            if uploadedAny { persistUploadedDayFingerprints() }
            // 排行榜故障不影响本地监控；错误仅在排行榜页中展示。
            if message == nil { message = L10n.text("排行榜同步暂时不可用，本地监控不受影响") }
        }
        syncing = false
    }

    private func persistUploadedDayFingerprints() {
        guard persistTokens else { return }
        // 只保留最近 45 天键，避免 UserDefaults 无限增长。
        if uploadedDayFingerprints.count > 45 {
            let keepKeys = Set(uploadedDayFingerprints.keys.sorted().suffix(45))
            uploadedDayFingerprints = uploadedDayFingerprints.filter { keepKeys.contains($0.key) }
        }
        UserDefaults.standard.set(uploadedDayFingerprints, forKey: Self.uploadedDaysDefaultsKey)
    }

    // MARK: - Internal Helpers

    private func currentAvatarProfileVersion() async throws -> String {
        if let v = profile?.avatarProfileVersion, !v.isEmpty {
            return v
        }
        let fresh = try await authorized { token in
            try await self.api.myRanking(period: self.period, accessToken: token)
        }
        me = fresh
        profile = fresh.profile
        return fresh.profile.avatarProfileVersion
    }

    private func applyAvatarMutation(_ result: AvatarMutationResult) {
        if var next = profile {
            next.avatarRef = result.avatarRef
            next.avatarUrl = result.read?.signedGetUrl
            next.avatarProfileVersion = result.profileVersion
            profile = next
        }
        if var next = me {
            next.profile.avatarRef = result.avatarRef
            next.profile.avatarUrl = result.read?.signedGetUrl
            next.profile.avatarProfileVersion = result.profileVersion
            me = next
        }
        if let current = ranking {
            ranking = Self.reconcileOwnEntry(in: current, with: profile)
        }
    }

    /// 用当前登录用户最新资料（昵称、头像、公开状态）覆盖榜单缓存快照中的 본인行，
    /// 避免在 15 分钟共享快照尚未重建前出现上方名片与下方榜单行资料不一致。
    static func reconcileOwnEntry(
        in list: RankingListResponse,
        with profile: RankingProfile?
    ) -> RankingListResponse {
        guard let profile else { return list }
        func patch(_ entry: RankingEntry) -> RankingEntry {
            guard entry.isMe else { return entry }
            let nextName = profile.nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? entry.name
                : profile.nickname
            return RankingEntry(
                rank: entry.rank,
                userId: entry.userId,
                name: nextName,
                displayId: entry.displayId,
                memberCode: entry.memberCode,
                isMember: entry.isMember,
                avatarRef: profile.avatarRef,
                avatarUrl: profile.avatarUrl,
                isMasked: !profile.publicProfile,
                isMe: true,
                value: entry.value,
                tokens: entry.tokens,
                costMicroUsd: entry.costMicroUsd
            )
        }
        return RankingListResponse(
            metric: list.metric,
            period: list.period,
            periodStart: list.periodStart,
            updatedAt: list.updatedAt,
            refreshIntervalSeconds: list.refreshIntervalSeconds,
            entries: list.entries.map(patch),
            meEntry: list.meEntry.map(patch)
        )
    }

    private func authorized<T>(_ operation: @escaping (String) async throws -> T) async throws -> T {
        guard let accessToken else { return try await retryAfterRefresh(operation) }
        do {
            return try await operation(accessToken)
        } catch RankingAPIError.unauthorized {
            return try await retryAfterRefresh(operation)
        }
    }

    private func retryAfterRefresh<T>(
        _ operation: @escaping (String) async throws -> T
    ) async throws -> T {
        let token = try await refreshAccessToken()
        return try await operation(token)
    }

    private func refreshAccessToken() async throws -> String {
        if let refreshTask {
            return try await applyRefresh(refreshTask.value)
        }
        guard let refreshToken else {
            clearLocalSession()
            throw RankingAPIError.unauthorized
        }
        let task = Task { try await api.refresh(refreshToken: refreshToken) }
        refreshTask = task
        defer { refreshTask = nil }
        do {
            return try await applyRefresh(task.value)
        } catch RankingAPIError.unauthorized {
            clearLocalSession()
            throw RankingAPIError.unauthorized
        }
    }

    private func applyRefresh(_ response: RankingRefreshResponse) throws -> String {
        try persist(access: response.accessToken, refresh: response.refreshToken)
        return response.accessToken
    }

    private func persist(access: String, refresh: String?) throws {
        let effectiveRefresh = (refresh?.isEmpty == false) ? refresh : refreshToken
        if persistTokens {
            do {
                try RankingKeychain.saveSession(access: access, refresh: effectiveRefresh)
            } catch {
                RankingKeychain.clear()
                throw RankingAPIError.keychain
            }
        }
        accessToken = access
        if let effectiveRefresh, !effectiveRefresh.isEmpty {
            refreshToken = effectiveRefresh
        }
    }

    private func clearLocalSession() {
        if persistTokens { RankingKeychain.clear() }
        accessToken = nil
        refreshToken = nil
        refreshTask?.cancel()
        refreshTask = nil
        isJoined = false
        profile = nil
        me = nil
        uploadedDayFingerprints.removeAll()
        if persistTokens {
            UserDefaults.standard.removeObject(forKey: Self.uploadedDaysDefaultsKey)
        }
        syncedInitialScan = false
        lastSyncAt = nil
    }

    private func readable(_ error: Swift.Error) -> String {
        if let localized = error as? LocalizedError,
           let description = localized.errorDescription { return description }
        return L10n.text("服务暂时不可用，请稍后重试")
    }

    static func normalizePhoneInput(_ raw: String) -> String {
        let digits = raw.filter(\.isNumber)
        if digits.hasPrefix("86") && digits.count == 13 {
            return String(digits.dropFirst(2))
        }
        return digits
    }

    private static func makeIdempotencyKey() -> String {
        "tm_\(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased())"
    }
}

// MARK: - ZOPC FC API Client

private struct ZopcRankingAPIClient {
    private let baseURL: URL
    private let session: URLSession
    private let decoder: JSONDecoder

    init(baseURL: URL, sessionConfiguration: URLSessionConfiguration? = nil) {
        self.baseURL = baseURL
        let configuration = sessionConfiguration ?? {
            let cfg = URLSessionConfiguration.ephemeral
            cfg.timeoutIntervalForRequest = 20
            cfg.timeoutIntervalForResource = 30
            cfg.waitsForConnectivity = true
            return cfg
        }()
        session = URLSession(configuration: configuration)
        decoder = JSONDecoder()
    }

    func sendOTP(phone: String) async throws -> ZopcOtpSendResponse {
        try await request(path: "/auth/otp/send", method: "POST", body: ["phone": phone])
    }

    func verifyOTP(phone: String, code: String) async throws -> ZopcOtpVerifyResponse {
        try await request(
            path: "/auth/otp/verify",
            method: "POST",
            body: ["phone": phone, "code": code, "client": "tokenmini"]
        )
    }

    func specialLogin(code: String) async throws -> ZopcSpecialLoginResponse {
        try await request(path: "/auth/special", method: "POST", body: ["code": code])
    }

    func refresh(refreshToken: String) async throws -> RankingRefreshResponse {
        try await request(
            path: "/tokenmini/auth/refresh",
            method: "POST",
            body: ["refreshToken": refreshToken]
        )
    }

    func rankings(metric: RankingMetric, period: RankingPeriod, accessToken: String?) async throws -> RankingListResponse {
        try await request(
            path: "/tokenmini/rankings",
            query: [
                URLQueryItem(name: "metric", value: metric.rawValue),
                URLQueryItem(name: "period", value: period.rawValue),
            ],
            accessToken: accessToken
        )
    }

    func myRanking(period: RankingPeriod, accessToken: String) async throws -> RankingMeResponse {
        try await request(
            path: "/tokenmini/rankings/me",
            query: [URLQueryItem(name: "period", value: period.rawValue)],
            accessToken: accessToken
        )
    }

    func upload(_ aggregate: RankingDailyAggregate, accessToken: String) async throws {
        let data = try JSONEncoder().encode(aggregate)
        let _: EmptyResponse = try await perform(
            path: "/tokenmini/me/daily-usage",
            method: "PUT",
            query: [],
            accessToken: accessToken,
            body: data
        )
    }

    func setPrivacy(publicProfile: Bool, accessToken: String) async throws {
        let _: EmptyResponse = try await request(
            path: "/tokenmini/me/privacy",
            method: "PATCH",
            accessToken: accessToken,
            body: PrivacyBody(publicProfile: publicProfile)
        )
    }

    func leaveRanking(accessToken: String) async throws {
        let _: EmptyResponse = try await perform(
            path: "/tokenmini/me/ranking",
            method: "DELETE",
            query: [],
            accessToken: accessToken,
            body: nil
        )
    }

    func updateNickname(_ nickname: String, accessToken: String) async throws -> NicknameUpdateResponse {
        try await request(
            path: "/member/profile/nickname",
            method: "POST",
            accessToken: accessToken,
            body: ["nickname": nickname]
        )
    }

    func selectBuiltinAvatar(
        avatarId: String,
        expectedProfileVersion: String,
        idempotencyKey: String,
        accessToken: String
    ) async throws -> AvatarMutationResult {
        try await request(
            path: "/member/avatar/select-builtin",
            method: "POST",
            accessToken: accessToken,
            body: SelectBuiltinAvatarBody(
                avatarId: avatarId,
                visibility: "self",
                idempotencyKey: idempotencyKey,
                expectedProfileVersion: expectedProfileVersion
            )
        )
    }

    func requestAvatarUploadIntent(
        checksumSha256: String,
        size: Int,
        mime: String,
        width: Int,
        height: Int,
        expectedProfileVersion: String,
        idempotencyKey: String,
        accessToken: String
    ) async throws -> AvatarUploadIntentResponse {
        try await request(
            path: "/member/avatar/upload-intent",
            method: "POST",
            accessToken: accessToken,
            body: AvatarUploadIntentBody(
                checksumSha256: checksumSha256,
                size: size,
                mime: mime,
                width: width,
                height: height,
                visibility: "self",
                idempotencyKey: idempotencyKey,
                expectedProfileVersion: expectedProfileVersion
            )
        )
    }

    func putAvatarBytes(uploadUrl: String, headers: [String: String], data: Data) async throws {
        guard let url = URL(string: uploadUrl) else {
            throw RankingAPIError.invalidResponse
        }
        var req = URLRequest(url: url)
        req.httpMethod = "PUT"
        req.httpBody = data
        for (k, v) in headers {
            req.setValue(v, forHTTPHeaderField: k)
        }
        let (_, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw RankingAPIError.server(L10n.text("头像上传失败，请重试"), (response as? HTTPURLResponse)?.statusCode ?? 500)
        }
    }

    func commitCustomAvatar(
        quarantineKey: String,
        checksumSha256: String,
        size: Int,
        mime: String,
        width: Int,
        height: Int,
        expectedProfileVersion: String,
        idempotencyKey: String,
        accessToken: String
    ) async throws -> AvatarMutationResult {
        try await request(
            path: "/member/avatar/custom/commit",
            method: "POST",
            accessToken: accessToken,
            body: AvatarCustomCommitBody(
                quarantineKey: quarantineKey,
                checksumSha256: checksumSha256,
                size: size,
                mime: mime,
                width: width,
                height: height,
                visibility: "self",
                idempotencyKey: idempotencyKey,
                expectedProfileVersion: expectedProfileVersion
            )
        )
    }

    private func request<Response: Decodable>(
        path: String,
        method: String = "GET",
        query: [URLQueryItem] = [],
        accessToken: String? = nil
    ) async throws -> Response {
        try await perform(path: path, method: method, query: query, accessToken: accessToken, body: nil)
    }

    private func request<Response: Decodable, Body: Encodable>(
        path: String,
        method: String,
        query: [URLQueryItem] = [],
        accessToken: String? = nil,
        body: Body
    ) async throws -> Response {
        try await perform(
            path: path,
            method: method,
            query: query,
            accessToken: accessToken,
            body: try JSONEncoder().encode(body)
        )
    }

    private func perform<Response: Decodable>(
        path: String,
        method: String,
        query: [URLQueryItem],
        accessToken: String?,
        body: Data?
    ) async throws -> Response {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        let basePath = components?.path.hasSuffix("/") == true ? String((components?.path ?? "").dropLast()) : (components?.path ?? "")
        components?.path = basePath + path
        components?.queryItems = query.isEmpty ? nil : query
        guard let url = components?.url else { throw RankingAPIError.configuration(L10n.text("服务地址无效")) }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("TokenMini/\(AppInfo.version)", forHTTPHeaderField: "User-Agent")
        if let accessToken { request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw RankingAPIError.invalidResponse }
        if http.statusCode == 401 { throw RankingAPIError.unauthorized }
        guard (200..<300).contains(http.statusCode) else {
            let server = try? decoder.decode(ZopcErrorBody.self, from: data)
            throw RankingAPIError.server(Self.friendlyError(server?.error ?? server?.code ?? server?.message), http.statusCode)
        }
        if Response.self == EmptyResponse.self {
            return EmptyResponse() as! Response
        }
        do { return try decoder.decode(Response.self, from: data) }
        catch { throw RankingAPIError.invalidResponse }
    }

    private static func friendlyError(_ code: String?) -> String {
        switch code {
        case "invalid_phone": return L10n.text("请输入有效的 11 位中国大陆手机号")
        case "invalid_code": return L10n.text("验证码错误或已过期，请重新输入")
        case "too_many_attempts", "rate_limited": return L10n.text("操作过于频繁，请稍后再试")
        case "invalid_nickname": return L10n.text("昵称长度需为 1 至 24 字且不含换行等控制字符")
        case "invalid_builtin_avatar", "builtin_manifest_unavailable": return L10n.text("所选内置头像暂不可用，请刷新后重试")
        case "profile_conflict": return L10n.text("资料版本已更新，请重试一次")
        case "upload_too_large": return L10n.text("头像文件超过 4 MB 上限")
        case "invalid_image": return L10n.text("图片格式不受支持，请选择 PNG 或 JPG")
        case "tokenmini_rankings_unavailable", "tokenmini_unavailable": return L10n.text("排行榜服务正在维护中，本地监控不受影响")
        case "not_found": return L10n.text("排行榜接口尚未就绪，请稍后再试")
        case "internal_error", "service_unavailable": return L10n.text("服务暂时不可用，请稍后重试")
        default:
            if let code, !code.isEmpty, code.contains(where: { !$0.isASCII }) {
                return code
            }
            return L10n.text("服务暂时不可用，请稍后重试")
        }
    }
}

private struct PrivacyBody: Encodable { let publicProfile: Bool }
private struct SelectBuiltinAvatarBody: Encodable {
    let avatarId: String
    let visibility: String
    let idempotencyKey: String
    let expectedProfileVersion: String
}
private struct AvatarUploadIntentBody: Encodable {
    let checksumSha256: String
    let size: Int
    let mime: String
    let width: Int
    let height: Int
    let visibility: String
    let idempotencyKey: String
    let expectedProfileVersion: String
}
private struct AvatarCustomCommitBody: Encodable {
    let quarantineKey: String
    let checksumSha256: String
    let size: Int
    let mime: String
    let width: Int
    let height: Int
    let visibility: String
    let idempotencyKey: String
    let expectedProfileVersion: String
}

private struct ZopcOtpSendResponse: Decodable {
    let ok: Bool
    let retryAfterSeconds: Int?
}
private struct ZopcOtpVerifyResponse: Decodable {
    let ok: Bool
    let token: String
    let refreshToken: String?
}
private struct ZopcSpecialLoginResponse: Decodable {
    let ok: Bool
    let token: String
}
private struct NicknameUpdateResponse: Decodable {
    let ok: Bool
    let nickname: String?
}
private struct AvatarUploadIntentResponse: Decodable {
    let quarantineKey: String
    let uploadUrl: String
    let requiredHeaders: [String: String]
}
private struct AvatarReadInfo: Decodable {
    let signedGetUrl: String
}
private struct AvatarMutationResult: Decodable {
    let profileVersion: String
    let avatarRef: String
    let read: AvatarReadInfo?
}
private struct ZopcErrorBody: Decodable {
    let error: String?
    let code: String?
    let message: String?
}
private struct EmptyResponse: Decodable {}

enum RankingAPIError: LocalizedError, Equatable {
    case configuration(String)
    case unauthorized
    case keychain
    case invalidResponse
    case server(String, Int)

    var errorDescription: String? {
        switch self {
        case .configuration(let message): return message
        case .unauthorized: return L10n.text("登录已过期，请重新登录")
        case .keychain: return L10n.text("无法把登录信息保存到本机钥匙串")
        case .invalidResponse: return L10n.text("排行榜服务返回了无法识别的数据")
        case .server(let message, _): return message
        }
    }
}
