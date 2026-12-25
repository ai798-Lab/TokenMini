import Foundation

/// 内置模型价格表 + 模型名归一化 / 精确匹配。
/// 契约(见 UsageStore.swift 顶部):`static func pricing(for model: String) -> ModelPricing?`。
/// 未匹配返回 nil,调用方按 0 计——宁可少算也不默默套错价。
enum PricingTable {

    /// 随排行榜日汇总一起上报，便于后台识别不同版本价格表造成的估值差异。
    static let snapshotVersion = "2026-12-25"

    // 计价热路径:每次 pricing(for:) 都做 normalize(多个正则)+ 前缀匹配,
    // 而 distinct 模型只有几十个。memo 把十几万次调用降到几十次实算。
    // 计价发生在串行 scanQueue 上,但仍用锁兜底以防未来多线程调用。
    private static let memoLock = NSLock()
    nonisolated(unsafe) private static var memo: [String: ModelPricing?] = [:]

    static func pricing(for model: String) -> ModelPricing? {
        memoLock.lock()
        if let hit = memo[model] { memoLock.unlock(); return hit }
        memoLock.unlock()
        let custom = customPrices()
        let key = normalize(model, preserving: { custom[$0] != nil })
        let result = custom[key] ?? table[key] ?? communityPrices[model.trimmingCharacters(in: .whitespacesAndNewlines)]
        memoLock.lock(); memo[model] = .some(result); memoLock.unlock()
        return result
    }

    /// fast 模式(usage.speed == "fast")的费用倍率;不支持 fast 的模型返回 1。
    /// 数据来源:Anthropic 官方页 —— Opus 5/4.8 fast $10/$50(2x),Opus 4.7 fast $30/$150(6x,2026-07-24 移除)。
    /// GPT-6.3 Astra 官方 fast 档是标准档的 2 倍($16/$80),与 GPT-6.2 Astra 同档;官方未提供 ultrafast。
    static func fastMultiplier(for model: String) -> Double {
        let m = normalize(model)
        if ["gpt-6.3-astra", "gpt-6.2-astra", "gpt-6.2-sol", "gpt-6-astra", "gpt-6.1-sol", "gpt-6.1-terra", "gpt-6-sol", "gpt-6-luna", "gpt-5.6-sol", "gpt-5.6-terra", "gpt-5.6-luna"].contains(m) { return 2.0 }
        if ["claude-fable-5-2", "claude-opus-5-6", "claude-opus-5-5", "claude-opus-5", "claude-opus-4-8"].contains(m) { return 2.0 }
        if m == "claude-opus-4-7" { return 6.0 }
        return 1.0
    }

    struct CustomRate: Codable {
        var input: Double, output: Double, cacheWrite: Double, cacheRead: Double
        var valid: Bool { [input, output, cacheWrite, cacheRead].allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 1_000_000 } }
        var pricing: ModelPricing { ModelPricing(inputPerMTok: input, outputPerMTok: output, cacheWritePerMTok: cacheWrite, cacheReadPerMTok: cacheRead) }
    }
    nonisolated(unsafe) private static var overrides: [String: ModelPricing] = [:]
    static func reloadCustomPrices() {
        let data = UserDefaults.standard.data(forKey: "modelPriceOverrides") ?? Data()
        let rates = (try? JSONDecoder().decode([String: CustomRate].self, from: data)) ?? [:]
        memoLock.lock(); defer { memoLock.unlock() }
        overrides = rates.filter { $0.value.valid }.mapValues(\.pricing)
        memo.removeAll()
    }
    static func customPrices() -> [String: ModelPricing] {
        memoLock.lock(); defer { memoLock.unlock() }; return overrides
    }
    static func saveCustomPrice(model: String, rate: CustomRate) throws {
        guard rate.valid, !normalize(model).isEmpty else { throw CocoaError(.validationMissingMandatoryProperty) }
        let data = UserDefaults.standard.data(forKey: "modelPriceOverrides") ?? Data()
        var rates = (try? JSONDecoder().decode([String: CustomRate].self, from: data)) ?? [:]
        let key = normalize(model, preserving: { rates[$0] != nil })
        rates[key] = rate
        UserDefaults.standard.set(try JSONEncoder().encode(rates), forKey: "modelPriceOverrides")
        reloadCustomPrices()
    }

    /// Pinned ccusage/models.dev reference snapshot. Exact raw IDs only: provider prices must not collide.
    /// Tiered models are intentionally excluded until their tier semantics are implemented.
    static let communityPrices: [String: ModelPricing] = {
        #if DEBUG
        let resourceBundle: Bundle? = Bundle.main.resourceURL.flatMap { Bundle(url: $0.appendingPathComponent("TokenMini_TokenMini.bundle")) } ?? Bundle.module
        #else
        // SPM's generated Bundle.module embeds an absolute build-machine path.
        // Release apps resolve only the resource shipped inside the signed bundle.
        let resourceBundle = Bundle.main.resourceURL.flatMap { Bundle(url: $0.appendingPathComponent("TokenMini_TokenMini.bundle")) }
        #endif
        guard let url = resourceBundle?.url(forResource: "CommunityPrices", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let rates = try? JSONDecoder().decode([String: CustomRate].self, from: data) else { return [:] }
        return rates.filter { $0.value.valid }.mapValues(\.pricing)
    }()

    // MARK: - 归一化(内部纯函数,可测)

    // 方舟六位版本号逐个登记，未知版本不能靠截断后缀套价。
    private static let providerAliases: [String: String] = {
        let groups = [
            "kimi-k3.2-flash": ["k3.2-flash", "k3.2", "kimi-k3.2", "kimi k3.2", "kimi k3.2 flash", "k3.2 flash", "kimi-k3-2-flash"],
            "hy3": ["hy-3", "hy3-202608", "hunyuan-hy3", "hunyuan-3.0", "混元hy3", "混元 hy3"],
            "hy4": ["hy-4", "hunyuan-hy4", "hunyuan-4.0", "混元hy4", "混元 hy4"],
            "hy4-flash": ["hy4 flash", "hy4.1-flash", "hy4.1 flash", "hunyuan-hy4-flash", "hy-4-flash"],
            "hy-mt3-plus": ["hy-mt2-plus"],
            "hy-mt3-pro": ["hy-mt2-pro"],
            "hy-mt3-lite": ["hy-mt2-lite"],
            "hunyuan-t1": ["hunyuan t1", "混元t1", "混元 t1"],
            "hunyuan-turbos": ["hunyuan turbo s", "hunyuan-turbo-s", "混元turbo s"],
            "doubao-seed-2.2-turbo": ["seed-2.2-turbo", "doubao-seed-2-2-turbo", "seed-2-2-turbo", "seed 2.2 turbo", "doubao-seed-2-2-turbo-261215"],
            "doubao-seed-2.1-pro": ["seed-2.1-pro", "doubao-seed-2-1-pro", "seed-2-1-pro", "seed 2.1 pro", "doubao-seed-2-1-pro-260628", "doubao-seed-2-1-pro-260915"],
            "doubao-seed-2.1-lite": ["seed-2.1-lite", "doubao-seed-2-1-lite", "seed-2-1-lite", "seed 2.1 lite", "doubao-seed-2-1-lite-260915"],
            "doubao-seed-2.1-turbo": ["seed-2.1-turbo", "doubao-seed-2-1-turbo", "seed-2-1-turbo", "seed 2.1 turbo", "doubao-seed-2-1-turbo-260628"],
            "doubao-seed-2.0-pro": ["seed-2.0-pro", "doubao-seed-2-0-pro", "seed-2-0-pro", "seed 2.0 pro", "doubao-seed-2-0-pro-260215"],
            "doubao-seed-2.0-code": ["seed-2.0-code", "doubao-seed-2-0-code", "seed-2-0-code", "seed 2.0 code", "doubao-seed-2-0-code-preview-260215"],
            "doubao-seed-2.0-lite": ["seed-2.0-lite", "doubao-seed-2-0-lite", "seed-2-0-lite", "seed 2.0 lite", "doubao-seed-2-0-lite-260215", "doubao-seed-2-0-lite-260428"],
            "doubao-seed-2.0-mini": ["seed-2.0-mini", "doubao-seed-2-0-mini", "seed-2-0-mini", "seed 2.0 mini", "doubao-seed-2-0-mini-260215", "doubao-seed-2-0-mini-260428"],
            "doubao-seed-character": ["seed-character", "doubao-seed-character-251128", "doubao-seed-character-260628"],
            "doubao-seed-translation": ["seed-translation", "doubao-seed-translation-250915"],
            "doubao-seed-evolving": ["seed-evolving"],
        ]
        return Dictionary(uniqueKeysWithValues: groups.flatMap { id, aliases in aliases.map { ($0, id) } })
    }()

    /// 各来源实际出现的模型名形态:claude-sonnet-4-5-20250929、us.anthropic.claude-opus-4-8、
    /// vertex_ai/claude-fable-5@20260201、anthropic.claude-3-5-sonnet-20241022-v2:0、
    /// gemini-3-pro-preview、claude-sonnet-4-5[1m]。
    static func normalize(_ raw: String, preserving hasOverride: (String) -> Bool = { _ in false }) -> String {
        var m = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        // 去 provider 前缀:anthropic/、openai/、vertex_ai/ 等,取 "/" 最后一段
        if let slash = m.lastIndex(of: "/") {
            let tail = String(m[m.index(after: slash)...])
            // 这些渠道独立定价，保留完整 ID，继续精确查询各自的社区报价。
            if m.hasPrefix("openrouter/bytedance-seed/") { m.removeFirst("openrouter/".count) }
            if (m.hasPrefix("bytedance-seed/") || m.hasPrefix("bytedance/")),
               table[m] != nil, !hasOverride(tail) { return m }
            if (m.hasPrefix("deepinfra/") || m.hasPrefix("novita/")),
               (tail == "hy3" || tail.hasPrefix("seed-2.")), !hasOverride(tail) { return m }
            m = tail
        }
        m.replace(#/^(us|eu|au|jp|apac|global)\.anthropic\./#, with: "")
        m.replace(#/^anthropic\./#, with: "")
        // 去后缀:顺序有讲究——日期快照规则的 .*$ 会顺带吃掉其后的 -v1:0 等尾巴
        m.replace(#/\[1m\]$/#, with: "")
        m.replace(#/[-@](?:20\d{6}|20\d{2}-\d{2}-\d{2}).*$/#, with: "")
        m.replace(#/-v\d+(:\d+)?$/#, with: "")
        let isRoleLatest = m == "hunyuan-role-latest"
        m.replace(#/-(latest|preview)$/#, with: "")
        // 旧版允许给未收录的名称单独设置价格。新增别名后仍优先用用户的原价。
        if hasOverride(m) { return m }
        if isRoleLatest { return "hy-role" }
        if let canonical = providerAliases[m] { return canonical }
        let aliases = [
            "claude-opus-5.6": "claude-opus-5-6", "claude-sonnet-5.6": "claude-sonnet-5-6",
            "claude-fable-5.2": "claude-fable-5-2",
            "claude-fable-5.1": "claude-fable-5-1", "claude-mythos-5.1": "claude-mythos-5-1",
            "k3": "kimi-k3", "k3.1-pro": "kimi-k3.1-pro", "k3.1-pro-highspeed": "kimi-k3.1-pro-highspeed",
            "deepseek-v4-flash 正式版": "deepseek-v4-flash", "deepseek-v4-pro 正式版": "deepseek-v4-pro",
            "deepseek-v4.1-flash-1017": "deepseek-flash", "deepseek-v4.1-flash-1214": "deepseek-flash",
            "deepseek-v4-flash-vision-exp": "deepseek-flash",
            "deepseek-v4-pro-0813": "deepseek-v4-pro",
            // Antigravity / Gemini CLI 显式思考强度与档位别名（严格显式映射，绝不做泛化后缀剥离）
            "gemini-helium-minimal": "gemini-helium", "gemini-helium-low": "gemini-helium",
            "gemini-helium-medium": "gemini-helium", "gemini-helium-high": "gemini-helium",
            "gemini-helium-extra": "gemini-helium", "gemini-helium-xhigh": "gemini-helium",
            "gemini-helium-tiered": "gemini-helium",
            "gemini-helium-tiered-minimal": "gemini-helium", "gemini-helium-tiered-low": "gemini-helium",
            "gemini-helium-tiered-medium": "gemini-helium", "gemini-helium-tiered-high": "gemini-helium",
            "gemini-helium-tiered-extra": "gemini-helium", "gemini-helium-tiered-xhigh": "gemini-helium",
            "gemini-4-helium-minimal": "gemini-4-helium", "gemini-4-helium-low": "gemini-4-helium",
            "gemini-4-helium-medium": "gemini-4-helium", "gemini-4-helium-high": "gemini-4-helium",
            "gemini-4-helium-extra": "gemini-4-helium", "gemini-4-helium-xhigh": "gemini-4-helium",
            "gemini-4-helium-tiered": "gemini-4-helium",
            "gemini-4-helium-tiered-minimal": "gemini-4-helium", "gemini-4-helium-tiered-low": "gemini-4-helium",
            "gemini-4-helium-tiered-medium": "gemini-4-helium", "gemini-4-helium-tiered-high": "gemini-4-helium",
            "gemini-4-helium-tiered-extra": "gemini-4-helium", "gemini-4-helium-tiered-xhigh": "gemini-4-helium",
            "gemini-4-neon-low": "gemini-4-neon", "gemini-4-neon-medium": "gemini-4-neon",
            "gemini-4-neon-high": "gemini-4-neon", "gemini-4-neon-extra": "gemini-4-neon",
            "gemini-4-neon-xhigh": "gemini-4-neon",
            "gemini-4-hydrogen-low": "gemini-4-hydrogen", "gemini-4-hydrogen-medium": "gemini-4-hydrogen",
            "gemini-4-hydrogen-high": "gemini-4-hydrogen", "gemini-4-hydrogen-extra": "gemini-4-hydrogen",
            "gemini-4-hydrogen-xhigh": "gemini-4-hydrogen",
            "gemini-4-hydrogen-tiered": "gemini-4-hydrogen",
            "gemini-4-hydrogen-tiered-low": "gemini-4-hydrogen", "gemini-4-hydrogen-tiered-medium": "gemini-4-hydrogen",
            "gemini-4-hydrogen-tiered-high": "gemini-4-hydrogen", "gemini-4-hydrogen-tiered-extra": "gemini-4-hydrogen",
            "gemini-4-hydrogen-tiered-xhigh": "gemini-4-hydrogen",
            "gemini-4-carbon-low": "gemini-4-carbon", "gemini-4-carbon-medium": "gemini-4-carbon",
            "gemini-4-carbon-high": "gemini-4-carbon", "gemini-4-carbon-extra": "gemini-4-carbon",
            "gemini-4-carbon-xhigh": "gemini-4-carbon",
            "gemini-4-argon-low": "gemini-4-argon", "gemini-4-argon-medium": "gemini-4-argon",
            "gemini-4-argon-high": "gemini-4-argon", "gemini-4-argon-extra": "gemini-4-argon",
            "gemini-4-argon-xhigh": "gemini-4-argon",
            "gemini-3.8-flash-low": "gemini-3.8-flash", "gemini-3.8-flash-medium": "gemini-3.8-flash",
            "gemini-3.8-flash-high": "gemini-3.8-flash",
            "gemini-3.7-flash-low": "gemini-3.7-flash", "gemini-3.7-flash-medium": "gemini-3.7-flash",
            "gemini-3.7-flash-high": "gemini-3.7-flash",
            "gemini-3.6-flash-low": "gemini-3.6-flash", "gemini-3.6-flash-medium": "gemini-3.6-flash",
            "gemini-3.6-flash-high": "gemini-3.6-flash",
            "gemini-3.1-pro-low": "gemini-3.1-pro", "gemini-3.1-pro-medium": "gemini-3.1-pro",
            "gemini-3.1-pro-high": "gemini-3.1-pro",
            "gemini-3.1-pro-preview-low": "gemini-3.1-pro", "gemini-3.1-pro-preview-high": "gemini-3.1-pro",
            // Antigravity 路由的 Claude 显式思考强度别名
            "claude-opus-5-6-low": "claude-opus-5-6", "claude-opus-5-6-medium": "claude-opus-5-6",
            "claude-opus-5-6-high": "claude-opus-5-6", "claude-opus-5-6-extra": "claude-opus-5-6",
            "claude-opus-5-6-xhigh": "claude-opus-5-6",
            "claude-sonnet-5-6-low": "claude-sonnet-5-6", "claude-sonnet-5-6-medium": "claude-sonnet-5-6",
            "claude-sonnet-5-6-high": "claude-sonnet-5-6", "claude-sonnet-5-6-extra": "claude-sonnet-5-6",
            "claude-sonnet-5-6-xhigh": "claude-sonnet-5-6",
            "claude-opus-5-5-low": "claude-opus-5-5", "claude-opus-5-5-medium": "claude-opus-5-5",
            "claude-opus-5-5-high": "claude-opus-5-5", "claude-opus-5-5-extra": "claude-opus-5-5",
            "claude-opus-5-5-xhigh": "claude-opus-5-5",
            "claude-sonnet-5-5-low": "claude-sonnet-5-5", "claude-sonnet-5-5-medium": "claude-sonnet-5-5",
            "claude-sonnet-5-5-high": "claude-sonnet-5-5", "claude-sonnet-5-5-extra": "claude-sonnet-5-5",
            "claude-sonnet-5-5-xhigh": "claude-sonnet-5-5",
            "claude-fable-5-2-low": "claude-fable-5-2", "claude-fable-5-2-medium": "claude-fable-5-2",
            "claude-fable-5-2-high": "claude-fable-5-2", "claude-fable-5-2-extra": "claude-fable-5-2",
            "claude-fable-5-2-xhigh": "claude-fable-5-2"
        ]
        return aliases[m] ?? m
    }

    // MARK: - 匹配(内部纯函数,可测)

    static func match(_ normalized: String) -> ModelPricing? {
        guard !normalized.isEmpty else { return nil }
        // 未知后缀/短前缀绝不套用近似价格;否则 gpt-5.6-sol 会被旧版误算成 gpt-5。
        return customPrices()[normalized] ?? table[normalized]
    }

    // MARK: - 价格表(USD / 1M token)

    // 只有人民币报价的模型按 Mac 默认汇率折为美元，两端使用同一基准。
    // 日志里的缓存写入已从普通输入扣除，未命中的部分按输入单价计一次。
    // 方舟显式缓存按存储时长另收费，不能把每小时存储价当作写入单价。
    private static let cnyPerUSD = 7.2
    private static func yuan(_ input: Double, _ output: Double, _ read: Double? = nil,
                             tiers: [ModelPricing.PromptTier]? = nil) -> ModelPricing {
        ModelPricing(inputPerMTok: input / cnyPerUSD, outputPerMTok: output / cnyPerUSD,
                     cacheWritePerMTok: input / cnyPerUSD, cacheReadPerMTok: (read ?? input) / cnyPerUSD,
                     promptTiers: tiers)
    }
    private static func tier(_ aboveK: Int, _ input: Double, _ output: Double, _ read: Double) -> ModelPricing.PromptTier {
        .init(above: aboveK * 1024, input: input / cnyPerUSD, output: output / cnyPerUSD, read: read / cnyPerUSD)
    }
    private static let seedPro = yuan(3.2, 16, 0.64, tiers: [tier(32, 4.8, 24, 0.96), tier(128, 9.6, 48, 1.92)])

    /// Anthropic:cacheWrite = 5 分钟 TTL 写入价(1.25x 输入),cacheWrite1h = 1 小时 TTL(2x 输入),
    /// cacheRead = 0.1x 输入。Claude Code 的缓存写入以 1h 为主,两档必须分开计。
    /// OpenAI 常规模型 / Gemini 无 cache 写入费；GPT-5.6 的延长缓存写入按官方倍率单列。
    static let table: [String: ModelPricing] = [
        // 独立渠道沿用随包报价，不能去前缀后套方舟价。https://openrouter.ai/bytedance-seed/seed-2-1-turbo
        "bytedance-seed/seed-2-1-turbo": ModelPricing(inputPerMTok: 0.5, outputPerMTok: 2.5, cacheWritePerMTok: 0.5, cacheReadPerMTok: 0.25),
        "bytedance/seed-2.1-turbo": ModelPricing(inputPerMTok: 0.5, outputPerMTok: 2.5, cacheWritePerMTok: 0.5, cacheReadPerMTok: 0.1),
        "bytedance/doubao-seed-2.1-turbo": ModelPricing(inputPerMTok: 0.5, outputPerMTok: 2.5, cacheWritePerMTok: 0.5, cacheReadPerMTok: 0.25),
        "bytedance/doubao-seed-2.1-pro": ModelPricing(inputPerMTok: 1, outputPerMTok: 5, cacheWritePerMTok: 1, cacheReadPerMTok: 0.5),
        "bytedance/doubao-seed-character": ModelPricing(inputPerMTok: 0.1179, outputPerMTok: 0.2947, cacheWritePerMTok: 0.0025, cacheReadPerMTok: 0.0236),
        // 2026-12-25，官方标准美元价。K3.2 Flash 已公布参考价，尚未全面开放 API。
        // https://platform.kimi.ai/docs/pricing/chat
        "kimi-k3.2-flash": ModelPricing(inputPerMTok: 0.30, outputPerMTok: 1.20, cacheWritePerMTok: 0.30,
                                        cacheReadPerMTok: 0.006, cacheWrite1hPerMTok: 0.60),
        // https://www.tencentcloud.com/document/product/1300/78937
        // 按在线推理目录价，不含限时优惠。Hy4.1 Flash 的 API ID 仍为 hy4-flash。
        "hy4-flash": ModelPricing(inputPerMTok: 0.07, outputPerMTok: 0.281, cacheWritePerMTok: 0.07, cacheReadPerMTok: 0.003),
        "hy4": ModelPricing(inputPerMTok: 0.834, outputPerMTok: 2.501, cacheWritePerMTok: 0.834, cacheReadPerMTok: 0.042),
        "hy3": ModelPricing(inputPerMTok: 0.132, outputPerMTok: 0.528, cacheWritePerMTok: 0.132, cacheReadPerMTok: 0.033),
        // https://cloud.tencent.com/document/product/1823/130055
        // https://cloud.tencent.com/document/product/1729/97731
        // https://main.qcloudimg.com/raw/document/product/pdf/1759_104196_cn.pdf#page=45
        "hy-role": yuan(2.4, 9.6),
        "hy-mt3-pro": yuan(0.5, 2),
        "hy-mt3-plus": yuan(0.5, 2),
        "hy-mt3-lite": yuan(0.3, 1.2),
        "hy-vision-2.0-instruct": yuan(7.5, 17.5),
        "hy-vision-1.5-thinking": yuan(3, 9),
        "hy-vision-1.5-instruct": yuan(3, 9),
        "hy-vision-video": yuan(3, 9),
        "hunyuan-t1": yuan(1, 4),
        "hunyuan-turbos": yuan(0.8, 2),
        "hunyuan-a13b": yuan(0.5, 2),
        "hunyuan-translation": yuan(1.2, 3.6),
        "hunyuan-translation-lite": yuan(1, 3),
        "hunyuan-t1-vision": yuan(3, 9),
        "hunyuan-turbos-vision": yuan(3, 9),
        "hunyuan-turbos-vision-video": yuan(3, 9),
        "hunyuan-embedding": yuan(0.7, 0.7),
        // 火山方舟常规在线推理，非音频。分档看含缓存的整次输入。
        // https://docs.volcengine.com/docs/ark/model-pricing?lang=zh
        // https://console.volcengine.com/ark/region:cn-beijing/model/detail?Id=doubao-seed-2-0-code
        "doubao-seed-evolving": yuan(3, 15, 0.15),
        "doubao-seed-2.2-turbo": yuan(3, 15, 0.15),
        "doubao-seed-2.1-pro": yuan(6, 30, 1.2),
        "doubao-seed-2.1-turbo": yuan(3, 15, 0.6),
        "doubao-seed-2.1-lite": yuan(0.8, 2.7, 0.16),
        "doubao-seed-2.0-pro": seedPro,
        "doubao-seed-2.0-code": seedPro,
        "doubao-seed-2.0-lite": yuan(0.6, 3.6, 0.12, tiers: [tier(32, 0.9, 5.4, 0.18), tier(128, 1.8, 10.8, 0.36)]),
        "doubao-seed-2.0-mini": yuan(0.2, 2, 0.04, tiers: [tier(32, 0.4, 4, 0.08), tier(128, 0.8, 8, 0.16)]),
        "doubao-seed-character": yuan(0.8, 2, 0.16, tiers: [tier(32, 1.2, 6, 0.16)]),
        "doubao-seed-translation": yuan(1.2, 3.6),
        // Verified 2026-12-22, official Anthropic standard USD / MTok (Claude Opus 5.6 & Sonnet 5.6, unified 1M context).
        // https://platform.claude.com/docs/en/about-claude/pricing
        "claude-opus-5-6": ModelPricing(inputPerMTok: 4, outputPerMTok: 20, cacheWritePerMTok: 5,
                                        cacheReadPerMTok: 0.2, cacheWrite1hPerMTok: 8),
        "claude-sonnet-5-6": ModelPricing(inputPerMTok: 2, outputPerMTok: 10, cacheWritePerMTok: 2.5,
                                          cacheReadPerMTok: 0.1, cacheWrite1hPerMTok: 4),
        // Verified 2026-12-13, official standard USD / MTok (OpenAI GPT-6.3 Astra).
        // https://developers.openai.com/api/docs/pricing
        // https://developers.openai.com/api/docs/models/gpt-6.3-astra
        // 缓存写入按官方 30 分钟保留价计;12 小时保留价未建模,与 GPT-6.2 Astra 一致。
        "gpt-6.3-astra": ModelPricing(inputPerMTok: 8, outputPerMTok: 40, cacheWritePerMTok: 10, cacheReadPerMTok: 0.4,
                                      fullRequestThreshold: 272000, fullRequestInputMultiplier: 2, fullRequestOutputMultiplier: 1.5),
        // Verified 2026-11-26, official standard USD / MTok (OpenAI GPT-6.2 & Anthropic Claude Fable 5.2).
        "gpt-6.2-astra": ModelPricing(inputPerMTok: 8, outputPerMTok: 40, cacheWritePerMTok: 10, cacheReadPerMTok: 0.4,
                                      fullRequestThreshold: 272000, fullRequestInputMultiplier: 2, fullRequestOutputMultiplier: 1.5),
        "gpt-6.2-sol": ModelPricing(inputPerMTok: 2, outputPerMTok: 10, cacheWritePerMTok: 2.5, cacheReadPerMTok: 0.1,
                                    fullRequestThreshold: 272000, fullRequestInputMultiplier: 2, fullRequestOutputMultiplier: 1.5),
        "claude-fable-5-2": ModelPricing(inputPerMTok: 8, outputPerMTok: 40, cacheWritePerMTok: 10,
                                         cacheReadPerMTok: 0.2, cacheWrite1hPerMTok: 16),
        // Verified 2026-11-07, official standard USD / MTok. Sources in docs/monitoring-2026-11-07.md.
        "gpt-6.1-sol": ModelPricing(inputPerMTok: 2, outputPerMTok: 10, cacheWritePerMTok: 2.5, cacheReadPerMTok: 0.1,
                                   fullRequestThreshold: 272000, fullRequestInputMultiplier: 2, fullRequestOutputMultiplier: 1.5),
        "gpt-6.1-terra": ModelPricing(inputPerMTok: 1, outputPerMTok: 5, cacheWritePerMTok: 1.25, cacheReadPerMTok: 0.05,
                                     fullRequestThreshold: 272000, fullRequestInputMultiplier: 2, fullRequestOutputMultiplier: 1.5),
        "claude-sonnet-5-5": ModelPricing(inputPerMTok: 2, outputPerMTok: 10, cacheWritePerMTok: 2.5,
                                          cacheReadPerMTok: 0.1, cacheWrite1hPerMTok: 4),
        "claude-haiku-5-5": ModelPricing(inputPerMTok: 0.1, outputPerMTok: 0.5, cacheWritePerMTok: 0.125,
                                         cacheReadPerMTok: 0.01, cacheWrite1hPerMTok: 0.2,
                                         fullRequestThreshold: 100000, fullRequestInputMultiplier: 5, fullRequestOutputMultiplier: 5),
        "deepseek-flash": ModelPricing(inputPerMTok: 0.3, outputPerMTok: 1.2, cacheWritePerMTok: 0, cacheReadPerMTok: 0.006),
        "kimi-k3.1-pro": ModelPricing(inputPerMTok: 2, outputPerMTok: 10, cacheWritePerMTok: 2,
                                      cacheReadPerMTok: 0.2, cacheWrite1hPerMTok: 4),
        "kimi-k3.1-pro-highspeed": ModelPricing(inputPerMTok: 4, outputPerMTok: 20, cacheWritePerMTok: 4,
                                                cacheReadPerMTok: 0.2, cacheWrite1hPerMTok: 8),
        // Official standard rates verified 2026-09-23:
        // https://developers.openai.com/api/docs/pricing
        // https://platform.claude.com/docs/en/models/opus-5-5/whats-new-opus-5-5
        "gpt-6-sol": ModelPricing(inputPerMTok: 2, outputPerMTok: 10, cacheWritePerMTok: 2.5, cacheReadPerMTok: 0.2,
                                   fullRequestThreshold: 272000, fullRequestInputMultiplier: 2, fullRequestOutputMultiplier: 1.5),
        "gpt-6-luna": ModelPricing(inputPerMTok: 0.1, outputPerMTok: 0.5, cacheWritePerMTok: 0.125, cacheReadPerMTok: 0.01,
                                    fullRequestThreshold: 272000, fullRequestInputMultiplier: 2, fullRequestOutputMultiplier: 1.5),
        "claude-opus-5-5": ModelPricing(inputPerMTok: 4, outputPerMTok: 20, cacheWritePerMTok: 5,
                                        cacheReadPerMTok: 0.2, cacheWrite1hPerMTok: 8),
        // Official peak baseline. Off-peak discounts and historical tariffs are not estimated.
        "deepseek-v4-flash": ModelPricing(inputPerMTok: 0.3, outputPerMTok: 1.2, cacheWritePerMTok: 0, cacheReadPerMTok: 0.006),
        "deepseek-v4.1-flash": ModelPricing(inputPerMTok: 0.3, outputPerMTok: 1.2, cacheWritePerMTok: 0, cacheReadPerMTok: 0.006),
        "deepseek-v4-pro": ModelPricing(inputPerMTok: 1.32, outputPerMTok: 3.96, cacheWritePerMTok: 0, cacheReadPerMTok: 0.044),
        "gpt-6-astra": ModelPricing(inputPerMTok: 10, outputPerMTok: 50, cacheWritePerMTok: 12.5, cacheReadPerMTok: 1, fullRequestThreshold: 272000, fullRequestInputMultiplier: 2, fullRequestOutputMultiplier: 1.5),
        "gpt-5.6-luna": ModelPricing(inputPerMTok: 0.2, outputPerMTok: 1.2, cacheWritePerMTok: 0.25, cacheReadPerMTok: 0.02, fullRequestThreshold: 272000, fullRequestInputMultiplier: 2, fullRequestOutputMultiplier: 1.5),
        "claude-fable-5-1": ModelPricing(inputPerMTok: 10, outputPerMTok: 50, cacheWritePerMTok: 12.5, cacheReadPerMTok: 0.25, cacheWrite1hPerMTok: 20),
        "claude-mythos-5-1": ModelPricing(inputPerMTok: 10, outputPerMTok: 50, cacheWritePerMTok: 12.5, cacheReadPerMTok: 0.25, cacheWrite1hPerMTok: 20),
        "claude-opus-4-5": ModelPricing(inputPerMTok: 5, outputPerMTok: 25, cacheWritePerMTok: 6.25, cacheReadPerMTok: 0.5, cacheWrite1hPerMTok: 10),
        "kimi-k3": ModelPricing(inputPerMTok: 3, outputPerMTok: 15, cacheWritePerMTok: 3, cacheReadPerMTok: 0.3, cacheWrite1hPerMTok: 6),
        "kimi-k2.7-code": ModelPricing(inputPerMTok: 0.95, outputPerMTok: 4, cacheWritePerMTok: 0, cacheReadPerMTok: 0.19),
        "kimi-k2.7-code-highspeed": ModelPricing(inputPerMTok: 1.9, outputPerMTok: 8, cacheWritePerMTok: 0, cacheReadPerMTok: 0.38),
        "kimi-k2.6": ModelPricing(inputPerMTok: 0.95, outputPerMTok: 4, cacheWritePerMTok: 0, cacheReadPerMTok: 0.16),
        "minimax-m2.7": ModelPricing(inputPerMTok: 0.3, outputPerMTok: 1.2, cacheWritePerMTok: 0.375, cacheReadPerMTok: 0.06),
        "minimax-m2.7-highspeed": ModelPricing(inputPerMTok: 0.6, outputPerMTok: 2.4, cacheWritePerMTok: 0.375, cacheReadPerMTok: 0.06),
        "minimax-m3": ModelPricing(inputPerMTok: 0.3, outputPerMTok: 1.2, cacheWritePerMTok: 0, cacheReadPerMTok: 0.06, fullRequestThreshold: 512000, fullRequestInputMultiplier: 2, fullRequestOutputMultiplier: 2),
        // Verified 2026-12-19, official MiniMax-M3.1-Flash standard USD / MTok (https://platform.minimax.io).
        "minimax-m3.1-flash": ModelPricing(inputPerMTok: 0.15, outputPerMTok: 0.6, cacheWritePerMTok: 0, cacheReadPerMTok: 0.015),
        // Verified 2026-12-05, official standard USD / MTok. 官方只公布缓存读取价,没有缓存写入价。
        // https://platform.minimax.io/docs/pricing/overview
        "minimax-m4": ModelPricing(inputPerMTok: 0.8, outputPerMTok: 3.1, cacheWritePerMTok: 0, cacheReadPerMTok: 0.05),
        "gemini-3.8-flash": ModelPricing(inputPerMTok: 0.75, outputPerMTok: 3.75, cacheWritePerMTok: 0, cacheReadPerMTok: 0.075),
        "gemini-3.7-flash": ModelPricing(inputPerMTok: 0.75, outputPerMTok: 3.75, cacheWritePerMTok: 0, cacheReadPerMTok: 0.075),
        "gemini-3.6-flash": ModelPricing(inputPerMTok: 0.75, outputPerMTok: 3.75, cacheWritePerMTok: 0, cacheReadPerMTok: 0.075),
        "glm-5.3": ModelPricing(inputPerMTok: 1.4, outputPerMTok: 4.4, cacheWritePerMTok: 0, cacheReadPerMTok: 0.26),
        "glm-5.2": ModelPricing(inputPerMTok: 1.4, outputPerMTok: 4.4, cacheWritePerMTok: 0, cacheReadPerMTok: 0.26),
        "glm-5.1": ModelPricing(inputPerMTok: 1.4, outputPerMTok: 4.4, cacheWritePerMTok: 0, cacheReadPerMTok: 0.26),
        "glm-5": ModelPricing(inputPerMTok: 1, outputPerMTok: 3.2, cacheWritePerMTok: 0, cacheReadPerMTok: 0.2),
        "glm-5.3-flash": ModelPricing(inputPerMTok: 0.15, outputPerMTok: 0.5, cacheWritePerMTok: 0, cacheReadPerMTok: 0.03),
        "glm-5.3-flashx": ModelPricing(inputPerMTok: 0.37, outputPerMTok: 1.25, cacheWritePerMTok: 0, cacheReadPerMTok: 0.075),
        "glm-4.7": ModelPricing(inputPerMTok: 0.6, outputPerMTok: 2.2, cacheWritePerMTok: 0, cacheReadPerMTok: 0.11),
        "glm-4.6": ModelPricing(inputPerMTok: 0.6, outputPerMTok: 2.2, cacheWritePerMTok: 0, cacheReadPerMTok: 0.11),

        // ---- Anthropic ----
        "claude-fable-5": ModelPricing(
            inputPerMTok: 10.00, outputPerMTok: 50.00,
            cacheWritePerMTok: 12.50, cacheReadPerMTok: 1.00,
            cacheWrite1hPerMTok: 20.00),
        // mythos-5 仅见于 Anthropic 官方页(LiteLLM 无此 key),与 fable-5 同价
        "claude-mythos-5": ModelPricing(
            inputPerMTok: 10.00, outputPerMTok: 50.00,
            cacheWritePerMTok: 12.50, cacheReadPerMTok: 1.00,
            cacheWrite1hPerMTok: 20.00),
        "claude-opus-5": ModelPricing(
            inputPerMTok: 5.00, outputPerMTok: 25.00,
            cacheWritePerMTok: 6.25, cacheReadPerMTok: 0.50,
            cacheWrite1hPerMTok: 10.00),
        "claude-opus-4-8": ModelPricing(
            inputPerMTok: 5.00, outputPerMTok: 25.00,
            cacheWritePerMTok: 6.25, cacheReadPerMTok: 0.50,
            cacheWrite1hPerMTok: 10.00),
        "claude-opus-4-7": ModelPricing(
            inputPerMTok: 5.00, outputPerMTok: 25.00,
            cacheWritePerMTok: 6.25, cacheReadPerMTok: 0.50,
            cacheWrite1hPerMTok: 10.00),
        "claude-opus-4-6": ModelPricing(
            inputPerMTok: 5.00, outputPerMTok: 25.00,
            cacheWritePerMTok: 6.25, cacheReadPerMTok: 0.50,
            cacheWrite1hPerMTok: 10.00),
        // 原介绍价已转为永久价格；2026-09-22 官方页核实。
        "claude-sonnet-5": ModelPricing(
            inputPerMTok: 2.00, outputPerMTok: 10.00,
            cacheWritePerMTok: 2.50, cacheReadPerMTok: 0.20,
            cacheWrite1hPerMTok: 4.00),
        "claude-sonnet-4-6": ModelPricing(
            inputPerMTok: 3.00, outputPerMTok: 15.00,
            cacheWritePerMTok: 3.75, cacheReadPerMTok: 0.30,
            cacheWrite1hPerMTok: 6.00),
        "claude-sonnet-4-5": ModelPricing(
            inputPerMTok: 3.00, outputPerMTok: 15.00,
            cacheWritePerMTok: 3.75, cacheReadPerMTok: 0.30,
            cacheWrite1hPerMTok: 6.00,
            above200kInputPerMTok: 6.00, above200kOutputPerMTok: 22.50),
        "claude-haiku-4-5": ModelPricing(
            inputPerMTok: 1.00, outputPerMTok: 5.00,
            cacheWritePerMTok: 1.25, cacheReadPerMTok: 0.10,
            cacheWrite1hPerMTok: 2.00),
        // 已 deprecated,2026-08-05 退役,留着算历史账
        "claude-opus-4-1": ModelPricing(
            inputPerMTok: 15.00, outputPerMTok: 75.00,
            cacheWritePerMTok: 18.75, cacheReadPerMTok: 1.50,
            cacheWrite1hPerMTok: 30.00),
        "claude-sonnet-4": ModelPricing(
            inputPerMTok: 3.00, outputPerMTok: 15.00,
            cacheWritePerMTok: 3.75, cacheReadPerMTok: 0.30,
            cacheWrite1hPerMTok: 6.00,
            above200kInputPerMTok: 6.00, above200kOutputPerMTok: 22.50),

        // ---- OpenAI(含 Codex CLI 实际用到的 5.x / codex 系列)----
        // GPT-5.6:官方定价页;输入超过 272K 时整次请求 input 2x / output 1.5x。
        "gpt-5.6-sol": ModelPricing(
            inputPerMTok: 4, outputPerMTok: 20,
            cacheWritePerMTok: 5, cacheReadPerMTok: 0.4,
            fullRequestThreshold: 272_000,
            fullRequestInputMultiplier: 2, fullRequestOutputMultiplier: 1.5),
        // 官方说明 gpt-5.6 别名路由到 Sol,显式列出以保持精确匹配。
        "gpt-5.6": ModelPricing(
            inputPerMTok: 4, outputPerMTok: 20,
            cacheWritePerMTok: 5, cacheReadPerMTok: 0.4,
            fullRequestThreshold: 272_000,
            fullRequestInputMultiplier: 2, fullRequestOutputMultiplier: 1.5),
        "gpt-5.6-terra": ModelPricing(
            inputPerMTok: 2, outputPerMTok: 12,
            cacheWritePerMTok: 2.5, cacheReadPerMTok: 0.2,
            fullRequestThreshold: 272_000,
            fullRequestInputMultiplier: 2, fullRequestOutputMultiplier: 1.5),
        "gpt-5.5": ModelPricing(
            inputPerMTok: 5.00, outputPerMTok: 30.00,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.50),
        "gpt-5.4": ModelPricing(
            inputPerMTok: 2.50, outputPerMTok: 15.00,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.25),
        "gpt-5.3-codex": ModelPricing(
            inputPerMTok: 1.75, outputPerMTok: 14.00,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.175),
        "gpt-5.2-codex": ModelPricing(
            inputPerMTok: 1.75, outputPerMTok: 14.00,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.175),
        "gpt-5-codex": ModelPricing(
            inputPerMTok: 1.25, outputPerMTok: 10.00,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.125),
        // OpenAI Codex Auto Review（自动化代码审查模型标准 API 估价）
        "codex-auto-review": ModelPricing(
            inputPerMTok: 0.20, outputPerMTok: 1.20,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.02),
        "gpt-5.2": ModelPricing(
            inputPerMTok: 1.75, outputPerMTok: 14.00,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.175),
        "gpt-5.1": ModelPricing(
            inputPerMTok: 1.25, outputPerMTok: 10.00,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.125),
        "gpt-5-mini": ModelPricing(
            inputPerMTok: 0.25, outputPerMTok: 2.00,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.025),
        "gpt-5-nano": ModelPricing(
            inputPerMTok: 0.05, outputPerMTok: 0.40,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.005),
        "gpt-5": ModelPricing(
            inputPerMTok: 1.25, outputPerMTok: 10.00,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.125),
        // o3-mini 的 cacheRead(0.55)高于 o4-mini(0.275),原始数据如此,不是笔误
        "o3-mini": ModelPricing(
            inputPerMTok: 1.10, outputPerMTok: 4.40,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.55),
        // o3-pro 无 cache 读取价(mode=responses)
        "o3-pro": ModelPricing(
            inputPerMTok: 20.00, outputPerMTok: 80.00,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0),
        "o4-mini": ModelPricing(
            inputPerMTok: 1.10, outputPerMTok: 4.40,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.275),
        "o3": ModelPricing(
            inputPerMTok: 2.00, outputPerMTok: 8.00,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.50),

        // ---- Google Gemini(LiteLLM 里 gemini-3 系只有 -preview key,归一化会剥掉后缀落到这里)----
        // Gemini 4 系列：官方 Global 标准付费价，仅隐式缓存（95% 折扣，无缓存写费用）。
        // Carbon / Argon 使用标准价 $4/$20（首发优惠 $2/$10 于 2026-11-30 结束）。
        "gemini-4-carbon": ModelPricing(
            inputPerMTok: 4.00, outputPerMTok: 20.00,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.20),
        "gemini-4-argon": ModelPricing(
            inputPerMTok: 4.00, outputPerMTok: 20.00,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.20),
        "gemini-4-neon": ModelPricing(
            inputPerMTok: 3.00, outputPerMTok: 15.00,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.15),
        "gemini-4-hydrogen": ModelPricing(
            inputPerMTok: 1.50, outputPerMTok: 7.50,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.075),
        // Gemini Helium（2026-12-18 发布，继任 Gemini 4 Hydrogen；官方 Global 标准付费价，隐式缓存 95% 折扣）
        "gemini-helium": ModelPricing(
            inputPerMTok: 1.50, outputPerMTok: 7.50,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.075),
        "gemini-4-helium": ModelPricing(
            inputPerMTok: 1.50, outputPerMTok: 7.50,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.075),
        // Gemini 3.x / 2.5 上一代主力模型（Gemini CLI / Antigravity 通用）
        "gemini-3.5-flash": ModelPricing(
            inputPerMTok: 1.50, outputPerMTok: 9.00,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.15),
        "gemini-3.5-flash-lite": ModelPricing(
            inputPerMTok: 0.30, outputPerMTok: 2.50,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.03),
        "gemini-3.1-pro": ModelPricing(
            inputPerMTok: 2.00, outputPerMTok: 12.00,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.20,
            above200kInputPerMTok: 4.00, above200kOutputPerMTok: 18.00,
            above200kCacheReadPerMTok: 0.40),
        "gemini-3.1-flash-lite": ModelPricing(
            inputPerMTok: 0.25, outputPerMTok: 1.50,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.025),
        "gemini-3-pro": ModelPricing(
            inputPerMTok: 2.00, outputPerMTok: 12.00,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.20,
            above200kInputPerMTok: 4.00, above200kOutputPerMTok: 18.00,
            above200kCacheReadPerMTok: 0.40),
        "gemini-3-flash": ModelPricing(
            inputPerMTok: 0.50, outputPerMTok: 3.00,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.05),
        "gemini-2.5-pro": ModelPricing(
            inputPerMTok: 1.25, outputPerMTok: 10.00,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.125,
            above200kInputPerMTok: 2.50, above200kOutputPerMTok: 15.00,
            above200kCacheReadPerMTok: 0.25),
        "gemini-2.5-flash": ModelPricing(
            inputPerMTok: 0.30, outputPerMTok: 2.50,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.03),
        "gemini-2.5-flash-lite": ModelPricing(
            inputPerMTok: 0.10, outputPerMTok: 0.40,
            cacheWritePerMTok: 0, cacheReadPerMTok: 0.01),
    ]
}

// Official sources, verified 2026-09-22. Standard USD API equivalent only.
// https://developers.openai.com/api/docs/pricing
// https://platform.claude.com/docs/en/about-claude/pricing
// https://platform.kimi.ai/docs/pricing/chat
// https://docs.z.ai/guides/overview/pricing
// https://platform.minimax.io/subscribe/token-plan
// https://ai.google.dev/gemini-api/docs/pricing
// Sonnet 5 launch price became permanent. Gemini 3.6–3.8 Flash promo ends 2026-12-31.
// MiniMax-M4 verified 2026-12-05: https://platform.minimax.io/docs/pricing/overview
