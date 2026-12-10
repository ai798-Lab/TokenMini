import Foundation
import CryptoKit

/// A measurement in its provider's native units. Separate currencies, plan windows and seats stay separate.
struct ProductQuotaMeter: Codable, Equatable, Sendable {
    let label: String
    var unit: String = "%"
    var remaining: Double?
    var total: Double?
    var percentLeft: Double?
    var resetsAt: Date?
    var periodStart: Date?
    var periodEnd: Date?
    /// Exact IDs reported by the provider or supplied explicitly in the local file. Case and version are significant.
    var modelIDs: [String]?
    /// A named pool whose membership was not reported. It can be shown for the product, but not assigned to a model.
    var modelGroup: String?

    func matches(models: Set<String>) -> Bool {
        if models.isEmpty { return true }
        if let modelIDs { return !models.isDisjoint(with: modelIDs) }
        return modelGroup == nil
    }

    var scopeText: String {
        if let modelIDs { return modelIDs.count == 1 ? L10n.text("模型专属") : L10n.text("指定模型共享") }
        return modelGroup == nil ? L10n.text("账户共享") : L10n.text("模型组额度")
    }

    var ratioLeft: Double? {
        if let percentLeft { return percentLeft / 100 }
        if let remaining, let total, total > 0 { return remaining / total }
        return nil
    }

    var valueText: String? {
        if let remaining {
            if let total {
                return "\(Self.number(remaining)) / \(Self.number(total)) \(unit)"
            }
            return "\(Self.number(remaining)) \(unit)"
        }
        if let percentLeft { return "\(Self.number(percentLeft))%" }
        return nil
    }

    static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...4)))
    }
}

struct ProductQuotaSnapshot: Codable, Equatable, Sendable {
    let asOf: Date
    let validUntil: Date
    var meters: [ProductQuotaMeter]
    var available: Bool? = nil

    func expired(_ meter: ProductQuotaMeter, now: Date) -> Bool {
        asOf > now.addingTimeInterval(60) || now >= validUntil || meter.resetsAt.map { $0 <= now } == true || meter.periodEnd.map { $0 <= now } == true
            || meter.periodStart.map { $0 > now } == true
    }
}

enum ProductQuotaSource: String, Codable, CaseIterable {
    case openCodeGo, kimi, kimiGlobal, mimo, miniMaxCN, miniMaxGlobal, zaiCN, zaiGlobal, deepSeek, antigravity, ark, tencent, file

    func supports(_ tool: ToolKind) -> Bool {
        switch self {
        case .openCodeGo: return tool == .openCodeGo
        case .kimi, .kimiGlobal: return tool == .kimi
        case .mimo: return tool == .mimo
        case .miniMaxCN, .miniMaxGlobal: return tool == .minimaxCode
        case .zaiCN, .zaiGlobal: return tool == .zai
        case .deepSeek: return [.deepseekAPI, .deepseekHarness].contains(tool)
        case .antigravity: return tool == .antigravity
        case .ark: return tool == .volcengine
        case .tencent: return tool == .tencentTokenHub
        case .file: return true
        }
    }

    var endpoint: URL? {
        let address: String
        switch self {
        case .openCodeGo: address = "https://opencode.ai/inference/go/v1/usage"
        case .kimi: address = "https://api.kimi.com/coding/v1/usages"
        case .kimiGlobal: address = "https://api.kimi.ai/coding/v1/usages"
        case .mimo: address = "https://token-plan-cn.xiaomimimo.com/v1/platform/token_plan"
        case .miniMaxCN: address = "https://www.minimaxi.com/v1/token_plan/remains"
        case .miniMaxGlobal: address = "https://www.minimax.io/v1/token_plan/remains"
        case .zaiCN: address = "https://open.bigmodel.cn/api/monitor/usage/quota/limit"
        case .zaiGlobal: address = "https://api.z.ai/api/monitor/usage/quota/limit"
        case .deepSeek: address = "https://api.deepseek.com/user/balance"
        case .tencent: address = "https://tokenhub.tencentcloudapi.com/"
        default: return nil
        }
        return URL(string: address)
    }

    var title: String {
        switch self {
        case .miniMaxCN, .zaiCN, .kimi, .mimo: return L10n.text("官方 API（中国）")
        case .miniMaxGlobal, .zaiGlobal, .kimiGlobal: return L10n.text("官方 API（国际）")
        case .antigravity: return "Antigravity CLI"
        case .ark: return "ArkCLI"
        case .file: return L10n.text("本地额度文件")
        default: return L10n.text("官方 API")
        }
    }

    var command: String? {
        switch self {
        case .ark: return "arkcli"
        case .antigravity: return "agy"
        default: return nil
        }
    }
}

enum ArkQuotaPlan: String, Codable, CaseIterable {
    case coding = "coding-plan", agent = "agent-plan", codingTeam = "coding-plan-team", agentTeam = "agent-plan-team"
}

struct ProductQuotaConnection: Codable, Identifiable, Equatable {
    let id: UUID
    let tool: ToolKind
    let account: String
    let source: ProductQuotaSource
    var filePath: String?
    var accountID: String?
    var walletKeyID: String?
    var arkPlan: ArkQuotaPlan?
    var tencentPlan: TencentQuotaPlan?
    var tencentRegion: TencentQuotaRegion?
    var snapshot: ProductQuotaSnapshot?
    var lastSuccess: Date?
    var lastResultAt: Date?
    var failure: ProductQuotaFailure?
}

enum ProductQuotaFailure: String, LocalizedError, Codable {
    case credential, claudeCredentials, denied, rateLimit, connection, malformed, file, identity, cli, duplicate, account, noPlan

    var errorDescription: String? {
        switch self {
        case .credential: return L10n.text("请提供此账户的套餐密钥，并允许存入本机钥匙串。")
        case .claudeCredentials: return L10n.text("请在 Claude Code 登录，并允许 TokenMini 读取其本机钥匙串凭证。")
        case .denied: return L10n.text("服务拒绝了此凭证，请核对套餐、账户与地区。")
        case .rateLimit: return L10n.text("服务暂时限流，请稍后刷新。")
        case .connection: return L10n.text("暂时无法连接额度服务。")
        case .malformed: return L10n.text("额度回执缺少有效字段，当前余量未知。")
        case .file: return L10n.text("无法读取所选额度文件，请核对位置与读取权限。")
        case .identity: return L10n.text("回执的产品或账户已变更，请为新账户单独连接。")
        case .cli: return L10n.text("原厂命令未能返回额度，请核对版本、登录方式与文件位置。")
        case .duplicate: return L10n.text("此账户或文件已连接，请刷新原有连接。")
        case .account: return L10n.text("请输入可区分账户的名称。")
        case .noPlan: return L10n.text("当前身份下没有所选套餐的可读额度。")
        }
    }
}

struct ProductQuotaAccount: Identifiable {
    let id: String
    let tool: ToolKind
    let name: String
    let source: String
    var snapshot: ProductQuotaSnapshot?
    let lastSuccess: Date?
    let error: String?
    var linkedTools: Set<ToolKind> = []
    var walletKeyID: String?
    var lastResultAt: Date?

    var products: Set<ToolKind> { linkedTools.union([tool]) }
    var productLabel: String { products.map(\.label).sorted().joined(separator: " / ") }

    /// A one-way equality marker for two explicitly authorized reads of exactly the same provider key.
    /// Different keys can still fund the same account. No account balances are ever summed.
    static func deepSeekWalletID(_ key: String) -> String {
        SHA256.hash(data: Data(("TokenMini.DeepSeekWallet.v1\u{0}" + key).utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func compactText(now: Date) -> String? {
        guard let snapshot else { return nil }
        let active = snapshot.meters.filter { !snapshot.expired($0, now: now) && $0.valueText != nil }
        guard let chosen = active.min(by: { ($0.ratioLeft ?? .infinity) < ($1.ratioLeft ?? .infinity) }),
              let value = chosen.valueText else { return L10n.text("当前余量未知") }
        if snapshot.available == false { return L10n.text("账号当前不可用") }
        return chosen.scopeText + " · \(chosen.label) · " + L10n.text("剩余 \(value)")
    }
}
