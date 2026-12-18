import AppKit
import Foundation
import Combine
import SwiftUI

/// Token 计量单位模式
enum TokenUnitMode: String, CaseIterable, Identifiable {
    case chinese        // 万 / 亿
    case international   // K / M / B
    case auto           // 跟随系统语言
    var id: String { rawValue }
    var label: String {
        switch self {
        case .chinese: return L10n.text("中文单位")
        case .international: return "M / K"
        case .auto: return L10n.text("自动")
        }
    }
}

/// 货币模式
enum CurrencyMode: String, CaseIterable, Identifiable {
    case cny            // ¥ 人民币
    case usd            // $ 美金
    var id: String { rawValue }
    var label: String { self == .cny ? L10n.text("¥ 人民币") : L10n.text("$ 美金") }
}

/// UI 主题:经典(系统原生风)/ HUD(影视包装 FUI 风)/ LED(复古健身器材仪表风)。
/// 切换必须覆盖所有界面:弹窗及其二三级页面、监控台、灵动岛。
enum AppTheme: String, CaseIterable, Identifiable {
    case prism
    case klein
    case gameboy
    case walkman
    case popart
    case classic
    case hud
    case led
    var id: String { rawValue }
    var label: String {
        switch self {
        case .prism: return L10n.text("Prism 光核 · 官网同款")
        case .klein: return L10n.text("克莱因 · 极光玻璃")
        case .gameboy: return L10n.text("掌机点阵 · Game Boy")
        case .walkman: return L10n.text("透明随身听 · Walkman")
        case .popart: return L10n.text("波普嬉皮 · Pop Art")
        case .classic: return L10n.text("经典")
        case .hud: return L10n.text("HUD 科幻")
        case .led: return L10n.text("LED 仪表")
        }
    }
}

enum DashboardMode: String, CaseIterable, Identifiable {
    case overview
    case analysis
    case rankings
    var id: String { rawValue }
    var label: String {
        switch self {
        case .overview: return L10n.text("一眼看懂")
        case .analysis: return L10n.text("分析模式")
        case .rankings: return L10n.text("消耗排行")
        }
    }
}

/// 全局显示设置(计量单位 / 货币 / 汇率),UserDefaults 持久化。
/// 用 @Published + didSet 手动落盘,保证任何视图 @ObservedObject 后能可靠收到变更。
@MainActor
final class DisplaySettings: ObservableObject {
    static let shared = DisplaySettings()

    @Published var tokenUnit: TokenUnitMode { didSet { d.set(tokenUnit.rawValue, forKey: kUnit) } }
    @Published var currency: CurrencyMode { didSet { d.set(currency.rawValue, forKey: kCurrency) } }
    @Published var usdToCny: Double { didSet { d.set(usdToCny, forKey: kRate) } }
    @Published var showTokensInMenuBar: Bool { didSet { d.set(showTokensInMenuBar, forKey: "macpulse.menuBar.tokens") } }
    @Published var showCPUInMenuBar: Bool { didSet { d.set(showCPUInMenuBar, forKey: "macpulse.menuBar.cpu") } }
    @Published var showMemoryInMenuBar: Bool { didSet { d.set(showMemoryInMenuBar, forKey: "macpulse.menuBar.memory") } }
    @Published var showCostInMenuBar: Bool { didSet { d.set(showCostInMenuBar, forKey: "macpulse.menuBar.cost") } }
    @Published var showQuotaInMenuBar: Bool { didSet { d.set(showQuotaInMenuBar, forKey: kQuotaBar) } }
    @Published var theme: AppTheme { didSet { d.set(theme.rawValue, forKey: kTheme) } }
    @Published var dashboardMode: DashboardMode { didSet { d.set(dashboardMode.rawValue, forKey: kDashboardMode) } }
    @Published var privacyMode: Bool { didSet { d.set(privacyMode, forKey: kPrivacyMode) } }
    /// 默认在 macOS 底部程序坞（Dock）显示图标，避免菜单栏图标被刘海屏遮挡时找不到入口。
    @Published var showInDock: Bool {
        didSet {
            d.set(showInDock, forKey: kShowInDock)
            applyDockVisibility()
        }
    }

    /// 便捷判断(视图分支用)
    var isPrism: Bool { theme == .prism }
    var isKlein: Bool { theme == .klein }
    var isGameBoy: Bool { theme == .gameboy }
    var isWalkman: Bool { theme == .walkman }
    var isPopArt: Bool { theme == .popart }
    /// Prism 复用 HUD 数据视图，材质和排版由独立皮肤组件提供。
    var isHUD: Bool { theme == .hud || theme == .prism }
    var isLED: Bool { theme == .led }
    /// 深色系主题(Prism/Klein/Walkman/HUD/LED):需要强制暗色 + 自绘滚动条
    var isDarkSkin: Bool { theme != .classic && theme != .gameboy && theme != .popart }
    /// 强制外观模式:深色主题锁 .dark，浅色特化主题(Game Boy / Pop Art)锁 .light，经典跟随系统
    var forcedColorScheme: ColorScheme? {
        if isDarkSkin { return .dark }
        if isGameBoy || isPopArt { return .light }
        return nil
    }

    private let d = UserDefaults.standard
    private let kUnit = "macpulse.tokenUnit"
    private let kCurrency = "macpulse.currency"
    private let kRate = "macpulse.usdToCny"
    private let kQuotaBar = "macpulse.showQuotaInMenuBar"
    private let kTheme = "macpulse.theme"
    private let kDashboardMode = "macpulse.dashboardMode"
    private let kPrivacyMode = "macpulse.privacyMode"
    private let kShowInDock = "tokenmini.showInDock"

    private init() {
        tokenUnit = TokenUnitMode(rawValue: d.string(forKey: kUnit) ?? "") ?? .auto
        currency = CurrencyMode(rawValue: d.string(forKey: kCurrency) ?? "") ?? .cny
        usdToCny = d.object(forKey: kRate) != nil ? d.double(forKey: kRate) : 7.2
        showTokensInMenuBar = d.object(forKey: "macpulse.menuBar.tokens") as? Bool ?? true
        showCPUInMenuBar = d.bool(forKey: "macpulse.menuBar.cpu")
        showMemoryInMenuBar = d.bool(forKey: "macpulse.menuBar.memory")
        showCostInMenuBar = d.bool(forKey: "macpulse.menuBar.cost")
        showQuotaInMenuBar = d.bool(forKey: kQuotaBar)   // 默认 false
        theme = AppTheme(rawValue: d.string(forKey: kTheme) ?? "") ?? .prism
        dashboardMode = DashboardMode(rawValue: d.string(forKey: kDashboardMode) ?? "") ?? .overview
        // Fresh installs show real project names; preserve an existing opt-in to hide them.
        privacyMode = d.object(forKey: kPrivacyMode) as? Bool ?? false
        showInDock = d.object(forKey: kShowInDock) as? Bool ?? true
    }

    func applyDockVisibility(windowOpen: Bool = false) {
        let shouldShow = showInDock || windowOpen
        DispatchQueue.main.async {
            let target: NSApplication.ActivationPolicy = shouldShow ? .regular : .accessory
            if NSApp != nil && NSApp.activationPolicy() != target {
                NSApp.setActivationPolicy(target)
            }
        }
    }

    func projectName(_ raw: String) -> String {
        ProjectName.display(raw, privacy: privacyMode)
    }

    // MARK: - Token 格式化

    /// 12_345_678 → 中文「1234.6万」/ 国际「12.3M」
    func tokens(_ n: Int) -> String {
        switch effectiveUnit {
        case .chinese:
            let value = Self.chineseTokens(n)
            return AppLanguage.current == .traditionalChinese
                ? value.replacingOccurrences(of: "万", with: "萬").replacingOccurrences(of: "亿", with: "億") : value
        default: return Self.intlTokens(n)
        }
    }

    private var effectiveUnit: TokenUnitMode {
        guard tokenUnit == .auto else { return tokenUnit }
        return AppLanguage.current.rawValue.hasPrefix("zh") ? .chinese : .international
    }

    /// 中文大数单位:万(1e4)/ 亿(1e8)
    static func chineseTokens(_ n: Int) -> String {
        let v = Double(n)
        if v >= 1e8 { return String(format: "%.2f亿", v / 1e8) }
        if v >= 1e4 { return String(format: "%.1f万", v / 1e4) }
        return "\(n)"
    }

    static func intlTokens(_ n: Int) -> String {
        let v = Double(n)
        if v >= 1e9 { return String(format: "%.2fB", v / 1e9) }
        if v >= 1e6 { return String(format: "%.1fM", v / 1e6) }
        if v >= 1e3 { return String(format: "%.1fK", v / 1e3) }
        return "\(n)"
    }

    // MARK: - 货币格式化

    /// 传入原始美元金额,按当前货币设置输出("¥61.2" / "$8.50")
    func currencyStr(_ usd: Double) -> String {
        if !AppLanguage.current.rawValue.hasPrefix("zh") {
            let amount = currency == .cny ? usd * usdToCny : usd
            let formatter = NumberFormatter()
            formatter.locale = AppLanguage.current.locale
            formatter.numberStyle = .decimal
            formatter.minimumFractionDigits = amount >= 100 ? 0 : (amount >= 10 ? 1 : 2)
            formatter.maximumFractionDigits = formatter.minimumFractionDigits
            let number = formatter.string(from: NSNumber(value: amount)) ?? String(format: "%.2f", amount)
            return "\u{2066}\(currency == .cny ? "CNY" : "USD") \(number)\u{2069}"
        }
        switch currency {
        case .usd:
            return usd >= 100 ? "$" + Self.groupedWhole(usd)
                : (usd >= 10 ? String(format: "$%.1f", usd) : String(format: "$%.2f", usd))
        case .cny:
            let v = usd * usdToCny
            return v >= 100 ? "¥" + Self.groupedWhole(v)
                : (v >= 10 ? String(format: "¥%.1f", v) : String(format: "¥%.2f", v))
        }
    }

    private static func groupedWhole(_ value: Double) -> String {
        value.formatted(.number.locale(Locale(identifier: "en_US"))
            .grouping(.automatic).precision(.fractionLength(0)))
    }

    /// 紧凑版(菜单栏用):¥61 / $8.5
    func currencyCompact(_ usd: Double) -> String {
        switch currency {
        case .usd:
            return usd >= 100 ? String(format: "$%.0f", usd) : String(format: "$%.1f", usd)
        case .cny:
            let v = usd * usdToCny
            return v >= 100 ? String(format: "¥%.0f", v) : String(format: "¥%.1f", v)
        }
    }
}
