import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ProductQuotaConnectionsView: View {
    @EnvironmentObject private var quota: QuotaStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var settings = DisplaySettings.shared
    @State private var tool: ToolKind
    @State private var source: ProductQuotaSource
    @State private var account = ""
    @State private var key = ""
    @State private var plan = ArkQuotaPlan.coding
    @State private var tencentID = ""
    @State private var tencentToken = ""
    @State private var tencentRegion = TencentQuotaRegion.guangzhou
    @State private var tencentPlan = TencentQuotaPlan.personal
    @State private var feedback = ""
    @State private var recording = false
    @State private var removal: ProductQuotaConnection?

    init(initialTool: ToolKind? = nil) {
        let tool = initialTool ?? .openCodeGo
        _tool = State(initialValue: tool)
        _source = State(initialValue: ProductQuotaSource.allCases.first { $0.supports(tool) } ?? .file)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label(L10n.text("额度账户接入"), systemImage: "creditcard")
                    .font(.title3.weight(.semibold)).foregroundStyle(settings.historyInk)
                Spacer()
                Button(L10n.text("完成")) { dismiss() }.modifier(PrismSecondaryAction()).keyboardShortcut(.cancelAction)
            }
            .padding(18)
            Divider()
            ScrollView { connectionForm.padding(18) }
        }
        .frame(minWidth: 480, idealWidth: 550, maxWidth: 660, minHeight: 350, idealHeight: 470, maxHeight: 610)
        .preferredColorScheme(settings.isDarkSkin ? .dark : nil)
    }

    private var connectionForm: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Picker(L10n.text("产品"), selection: $tool) {
                        ForEach(ToolKind.allCases) { Text($0.label).tag($0) }
                    }
                    Picker(L10n.text("来源"), selection: $source) {
                        ForEach(ProductQuotaSource.allCases.filter { $0.supports(tool) }, id: \.self) { Text($0.title).tag($0) }
                    }
                }
                .pickerStyle(.menu)
                sourceForm
                if !feedback.isEmpty { Text(feedback).font(.caption).textSelection(.enabled) }
                ForEach(quota.productConnections.accounts) { connection in
                    Divider()
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(connection.tool.label + " · " + connection.account).fontWeight(.medium)
                            Text(sourceLabel(connection))
                                .font(.caption).foregroundStyle(settings.historySecondary)
                            if let error = connection.failure?.errorDescription {
                                Text(error).font(.caption).foregroundStyle(.orange)
                            } else if let date = connection.lastSuccess {
                                Text(L10n.text("上次读取成功") + " · " + date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption).foregroundStyle(settings.historySecondary)
                            }
                        }
                        Spacer()
                        Button(L10n.text("刷新")) { quota.productConnections.refresh(connection.id) }
                            .modifier(PrismSecondaryAction()).disabled(quota.productConnections.refreshing.contains(connection.id))
                        Button(L10n.text("断开")) { removal = connection }.modifier(PrismSecondaryAction())
                    }
                }
            }
            .font(.callout)
            .onChange(of: tool) { _, value in
                source = ProductQuotaSource.allCases.first { $0.supports(value) } ?? .file
                clearDraft()
            }
            .onChange(of: source) { _, _ in clearDraft() }
            .alert(L10n.text("断开此额度账户？"), isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } }),
                   presenting: removal) { connection in
                Button(L10n.text("取消"), role: .cancel) {}
                Button(L10n.text("断开"), role: .destructive) { perform { try quota.productConnections.remove(connection.id) } }
            } message: { _ in Text(L10n.text("移除本机连接、已保存的额度读数及专用钥匙串条目。")) }
            .sheet(isPresented: $recording) {
                ProductQuotaRecordView(tool: tool) { file, data in
                    let existing = quota.productConnections.accounts.first { $0.filePath == file.standardizedFileURL.path }
                    let target = existing ?? ProductQuotaConnection(id: UUID(), tool: tool, account: "", source: .file)
                    let reading = try ProductQuotaReceipts.read(data, for: target, now: Date())
                    guard target.tool == tool else { throw ProductQuotaFailure.identity }
                    guard existing?.snapshot.map({ $0.asOf <= reading.snapshot.asOf }) != false else { throw ProductQuotaFailure.malformed }
                    try data.write(to: file, options: .atomic)
                    try connectFile(file)
                    recording = false
                }
            }
        }
        .accessibilityIdentifier("product-quota-connections")
    }

    @ViewBuilder private var sourceForm: some View {
        if source == .file {
            hint(L10n.text("连接指定的 JSON 文件后，每分钟重读一次。也可手动记录官网显示的余量及有效时间。"))
            HStack {
                Button(L10n.text("选择额度文件")) { chooseFile() }.modifier(PrismSecondaryAction(prominent: true))
                Button(L10n.text("手动记录")) { recording = true }.modifier(PrismSecondaryAction())
                Button(L10n.text("保存空白模板")) { saveTemplate() }.modifier(PrismSecondaryAction())
            }
        } else {
            if let endpoint = source.endpoint {
                hint(L10n.text("每 5 分钟从 \(endpoint.host ?? "") 读取额度。所填密钥仅保存到本机钥匙串。"))
                TextField(L10n.text("账户备注"), text: $account).textFieldStyle(.roundedBorder)
                if source == .tencent {
                    hint(L10n.text("使用仅授权查询个人套餐的腾讯云 CAM 凭证，权限动作为 tokenhub:DescribeTokenPlanPersonalPackage。"))
                    HStack {
                        Picker(L10n.text("地区"), selection: $tencentRegion) {
                            ForEach(TencentQuotaRegion.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        Picker(L10n.text("套餐"), selection: $tencentPlan) {
                            ForEach(TencentQuotaPlan.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                    }.pickerStyle(.menu)
                    SecureField("SecretId", text: $tencentID).textFieldStyle(.roundedBorder)
                    SecureField("SecretKey", text: $key).textFieldStyle(.roundedBorder)
                    SecureField(L10n.text("临时凭证 Token（可选）"), text: $tencentToken).textFieldStyle(.roundedBorder)
                } else {
                    SecureField(L10n.text("此账户的 API 密钥"), text: $key).textFieldStyle(.roundedBorder)
                }
                if tool == .deepseekHarness { hint(L10n.text("仅绑定你已确认供此 Harness 使用的 DeepSeek 官方账户。")) }
            } else if source == .ark {
                hint(L10n.text("使用已登录的原厂 arkcli，仅读取指定配置与套餐的额度。"))
                TextField("ArkCLI profile", text: $account).textFieldStyle(.roundedBorder)
                Picker(L10n.text("套餐"), selection: $plan) {
                    ForEach(ArkQuotaPlan.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.menu)
            } else {
                hint(L10n.text("使用本机已登录的 agy 1.5.22 或更新版，每 5 分钟读取当前身份的额度。Gemini API 密钥登录不提供这个读数。"))
            }
            Button(L10n.text("连接并读取额度")) {
                perform {
                    let credential = source == .tencent
                        ? try TencentProductQuota.Credentials(secretID: tencentID, secretKey: key, temporaryToken: tencentToken).packed() : key
                    try quota.productConnections.add(tool: tool, source: source,
                        account: account.trimmingCharacters(in: .whitespacesAndNewlines), key: credential,
                        plan: source == .ark ? plan : nil, tencentRegion: source == .tencent ? tencentRegion : nil,
                        tencentPlan: source == .tencent ? tencentPlan : nil)
                    key = ""
                    tencentID = ""
                    tencentToken = ""
                    feedback = L10n.text("连接已保存，正在读取额度。")
                }
            }
            .modifier(PrismSecondaryAction(prominent: true))
            .disabled(source.endpoint != nil && (key.isEmpty || account.isEmpty) || source == .ark && account.isEmpty
                || source == .tencent && tencentID.isEmpty)
        }
    }

    private func clearDraft() { key = ""; tencentID = ""; tencentToken = ""; account = ""; feedback = "" }
    private func sourceLabel(_ connection: ProductQuotaConnection) -> String {
        let name = connection.source.endpoint?.host ?? connection.source.title
        if let plan = connection.arkPlan { return name + " · " + plan.rawValue }
        if let plan = connection.tencentPlan, let region = connection.tencentRegion { return name + " · " + region.rawValue + " / " + plan.rawValue }
        return name
    }
    private func hint(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(settings.historySecondary).fixedSize(horizontal: false, vertical: true)
    }
    private func perform(_ work: () throws -> Void) {
        feedback = ""
        do { try work() } catch { feedback = error.localizedDescription }
    }
    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        perform { try connectFile(url) }
    }
    private func connectFile(_ file: URL) throws {
        if let existing = quota.productConnections.accounts.first(where: { $0.filePath == file.standardizedFileURL.path }) {
            _ = try ProductQuotaReceipts.read(ProductQuotaTransport.localData(at: file), for: existing, now: Date())
            guard existing.tool == tool else { throw ProductQuotaFailure.identity }
            quota.productConnections.refresh(existing.id)
        } else {
            try quota.productConnections.add(tool: tool, source: .file, account: "", file: file)
        }
        feedback = L10n.text("已连接本地额度文件。")
    }
    private func saveTemplate() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "quota-" + tool.rawValue + "-template.json"
        guard panel.runModal() == .OK, let file = panel.url else { return }
        perform {
            let object: [String: Any] = ["version": 1, "product": tool.rawValue, "account": "",
                "asOf": "", "validUntil": "", "meters": [["label": "", "unit": "%", "remaining": NSNull()]]]
            try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]).write(to: file, options: .atomic)
            feedback = L10n.text("填入账户、含时区的 ISO 日期和实际余量后，选择该文件连接。")
        }
    }
}
