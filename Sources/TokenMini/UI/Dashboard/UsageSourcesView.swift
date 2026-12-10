import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct UsageSourcesView: View {
    private let initialTool: ToolKind?
    @EnvironmentObject var usage: UsageStore
    @EnvironmentObject var quota: QuotaStore
    @ObservedObject private var settings = DisplaySettings.shared
    @Environment(\.dismiss) private var dismiss
    @State private var showToolPicker = false
    @State private var showQuotaConnections = false
    @State private var toolSearch = ""
    @State private var selectedTool: ToolKind
    @State private var status = ""
    @State private var busy = false
    @State private var model = ""
    @State private var input = ""
    @State private var output = ""
    @State private var read = ""
    @State private var write = ""
    @AppStorage("traeUsageSyncEnabled") private var traeEnabled = false
    @State private var syncingTrae = false
    @State private var traeStatus = ""

    init(initialTool: ToolKind? = nil) {
        self.initialTool = initialTool
        _selectedTool = State(initialValue: initialTool ?? .cursor)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "externaldrive.badge.plus").foregroundStyle(themeAccent())
                    Text(initialTool.map { $0.product.canImport ? L10n.text("导入 \($0.label) 用量") : $0.label }
                         ?? L10n.text("工具与模型接入")).font(.system(size: 20, weight: .bold))
                    Spacer()
                    Button(L10n.text("完成")) { dismiss() }
                        .modifier(SourceActionChrome()).keyboardShortcut(.cancelAction)
                }
                Text(initialTool?.product.meteringDetail ??
                     L10n.text("本地记录每 60 秒自动更新；导入数据截至文件所覆盖时间。以下为近一年内可读取的记录数。"))
                    .font(.system(size: 11)).foregroundStyle(secondaryColor)
                    .fixedSize(horizontal: false, vertical: true)
                if let initialTool, let source = usage.sourceStatuses.first(where: { $0.tool == initialTool }) {
                    HStack(spacing: 7) {
                        Text(L10n.text("\(source.count) 条")).monospacedDigit()
                        Text(source.detail)
                    }.font(.caption).foregroundStyle(secondaryColor).accessibilityElement(children: .combine)
                }
                if !status.isEmpty {
                    Text(status).font(.callout).textSelection(.enabled)
                        .accessibilityIdentifier("source-result")
                }
            }
            .padding(24)
            Rectangle().fill(themeAccent().opacity(0.35)).frame(height: 1)
            Group {
                if settings.isDarkSkin {
                    HUDScrollView(accent: themeAccent()) { sections }
                } else {
                    ScrollView { sections }
                }
            }
        }
        .frame(width: initialTool == nil ? 720 : 640, height: initialTool == nil ? 680 : 450)
        .foregroundStyle(primaryColor)
        .background(backgroundColor)
        .tint(themeAccent())
        .preferredColorScheme(settings.isDarkSkin ? .dark : nil)
        .sheet(isPresented: $showQuotaConnections) { ProductQuotaConnectionsView().environmentObject(quota) }
    }

    private var sections: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let initialTool {
                if initialTool.product.canImport { importSection }
                if initialTool == .traeWork { traeSyncSection }
                if !initialTool.product.canImport, let url = initialTool.product.officialURL {
                    sourceSection(L10n.text("用量来源"), icon: "link") {
                        productIDLine
                        Link(L10n.text("打开官网"), destination: url)
                    }
                }
            } else {
                HStack(spacing: 12) {
                    Button(L10n.text("打开产品用量目录")) { openProductUsageDirectory() }.modifier(SourceActionChrome())
                    Button(L10n.text("查看文件格式")) { openProductUsageGuide() }.modifier(SourceActionChrome())
                    Button(L10n.text("连接产品额度")) { showQuotaConnections = true }.modifier(SourceActionChrome())
                }
                importSection
                allSourceSections
            }
        }
        .padding(24)
    }

    @ViewBuilder private var allSourceSections: some View {
        sourceSection(L10n.text("DeepSeek 官方余额与模型"), icon: "creditcard") {
            Toggle(L10n.text("读取本机 DeepSeek API 密钥并查询余额"), isOn: Binding(
                get: { quota.deepSeekAccessEnabled }, set: { quota.setDeepSeekAccessEnabled($0) }))
                .toggleStyle(PrismSecondaryToggleStyle(isSwitch: true)).font(.system(size: 12))
            description(L10n.text("仅向 api.deepseek.com 查询余额和可用模型，每 5 分钟更新。使用已有密钥，不另存凭证，不传输聊天正文。"))
            DeepSeekBalanceContent()
            description(L10n.text("余额由官方返回；历史 Token 需要调用日志。项目或 Agent 可写入本机用量接入目录，监控台每 60 秒自动读取。"))
            HStack {
                Button(L10n.text("打开用量接入目录")) { openAPIUsageDirectory() }.modifier(SourceActionChrome())
                Link(L10n.text("DeepSeek 官方用量"), destination: URL(string: "https://platform.deepseek.com/usage")!)
            }
        }
        sourceSection(L10n.text("用量来源"), icon: "externaldrive") {
            ForEach(usage.sourceStatuses) { source in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: source.count > 0 ? "checkmark.circle.fill" : "circle.dashed")
                        .foregroundStyle(source.count > 0 ? themeAccent() : secondaryColor)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(source.tool.label).font(.system(size: 12, weight: .semibold))
                        Text(source.detail).font(.system(size: 10)).foregroundStyle(secondaryColor)
                    }
                    Spacer()
                    Text(L10n.text("\(source.count) 条")).font(.system(size: 11, weight: .medium))
                        .monospacedDigit().foregroundStyle(secondaryColor)
                }
                .padding(.vertical, 3)
            }
        }
        traeSyncSection
        sourceSection(L10n.text("模型目录"), icon: "arrow.triangle.2.circlepath") {
            ModelCatalogStatusView()
        }
        sourceSection(L10n.text("模型价格"), icon: "dollarsign.circle") {
            description(L10n.text("官方核价 \(PricingTable.table.count) 项 + 社区参考目录 \(PricingTable.communityPrices.count) 项（含渠道与版本，可能重叠），快照 \(PricingTable.snapshotVersion)。优先自定义价格，其次官方，最后社区参考。任何模型都可记录用量；未匹配或未适配的阶梯价格显示“待定价”。"))
            description(L10n.text("金额优先采用导入文件的费用；其余按当前标准 API 价格估算，包含社区参考价格，不代表订阅套餐扣款或历史账单。DeepSeek 采用高峰基准价，未计低谷优惠。"))
            if !usage.dashboard.quality.unknownModels.isEmpty {
                Text(L10n.text("当前待定价：") + usage.dashboard.quality.unknownModels.joined(separator: "、"))
                    .font(.caption).foregroundStyle(.orange).textSelection(.enabled)
            }
            sourceTextField(L10n.text("完整模型 ID（与用量记录一致）"), text: $model)
            HStack(spacing: 12) {
                rateField(L10n.text("输入"), text: $input)
                rateField(L10n.text("输出"), text: $output)
                rateField(L10n.text("缓存读"), text: $read)
                rateField(L10n.text("缓存写"), text: $write)
            }
            HStack {
                description(L10n.text("单位：美元 / 百万 Token；保存后优先使用自定义价格。"))
                Spacer()
                Button(L10n.text("保存价格")) { savePrice() }.modifier(SourceActionChrome())
            }
        }
    }

    private var traeSyncSection: some View {
        sourceSection(L10n.text("Trae Work 官方同步"), icon: "arrow.triangle.2.circlepath") {
            Toggle(L10n.text("允许读取本机 Trae Work CN 登录状态并查询官方用量"), isOn: $traeEnabled)
                .toggleStyle(PrismSecondaryToggleStyle(isSwitch: true)).font(.system(size: 12))
            description(L10n.text("仅向 api.trae.cn 查询近 30 天 Token 用量，凭证不落盘，不传输聊天正文。同步结果只保存在本机；关闭后保留已同步用量。"))
            HStack {
                Button(syncingTrae ? L10n.text("正在同步…") : L10n.text("同步 Trae Work 用量")) { syncTrae() }
                    .modifier(SourceActionChrome()).disabled(!traeEnabled || syncingTrae)
                Text(traeStatus).font(.caption).foregroundStyle(secondaryColor)
            }
        }
    }

    private var importSection: some View {
        sourceSection(L10n.text("导入工具用量"), icon: "square.and.arrow.down") {
            if initialTool == nil { importToolPicker.frame(maxWidth: 265) }
            productIDLine
            description(L10n.text("从账单、调用响应中的 usage 字段或本机日志填写模板。写明产品标识、明细 ID 和时间，模型未披露时留空。可填输入和输出 Token，也可仅填账单实际扣取的美元金额。"))
            description(L10n.text("请只导入能归属于此产品的记录。积分、余额、消息条数和套餐金额不能换算为 Token。同一调用请只记在一个产品下。"))
            if selectedTool.localScanner {
                description(L10n.text("若导入时段和本机记录重叠，请参照文件格式核对明细 ID。无法对齐时，只导入本机记录未覆盖的时段。"))
            }
            HStack(spacing: 10) {
                Button(busy ? L10n.text("正在导入…") : L10n.text("选择用量文件")) { importFile() }
                    .modifier(SourceActionChrome()).disabled(busy)
                    .accessibilityIdentifier("usage-file-select-" + selectedTool.rawValue)
                Button(L10n.text("保存模板")) { saveTemplate() }.modifier(SourceActionChrome())
            }
            if initialTool != nil {
                HStack(spacing: 10) {
                    Button(L10n.text("打开产品用量目录")) { openProductUsageDirectory() }.modifier(SourceActionChrome())
                    Button(L10n.text("查看文件格式")) { openProductUsageGuide() }.modifier(SourceActionChrome())
                }
            }
            if selectedTool == .cursor {
                Link(L10n.text("打开 Cursor 用量页面"), destination: URL(string: "https://cursor.com/dashboard?tab=usage")!)
                    .font(.system(size: 11)).foregroundStyle(themeAccent())
            } else if let url = selectedTool.product.officialURL {
                Link(L10n.text("打开 \(selectedTool.label) 官网"), destination: url)
                    .font(.system(size: 11)).foregroundStyle(themeAccent())
            }
        }
    }

    private var productIDLine: some View {
        HStack(spacing: 6) {
            Text(L10n.text("产品标识")).foregroundStyle(secondaryColor)
            Text(selectedTool.rawValue).textSelection(.enabled).monospaced()
        }.font(.caption)
    }

    private func sourceSection<Content: View>(_ title: String, icon: String,
                                              @ViewBuilder content: @escaping () -> Content) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Label(title, systemImage: icon)
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(themeAccent())
                content()
            }
        }
    }

    private func description(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).foregroundStyle(secondaryColor)
            .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
    }

    private var primaryColor: Color {
        settings.isPrism ? Prism.silver : settings.isHUD ? HUD.text : settings.isLED ? LED.text : .primary
    }
    private var secondaryColor: Color {
        settings.isPrism ? Prism.secondary : settings.isHUD ? HUD.dim : settings.isLED ? LED.dim : .secondary
    }
    private var backgroundColor: Color {
        settings.isPrism ? Prism.bg : settings.isHUD ? HUD.bg : settings.isLED ? LED.bg : Color(nsColor: .windowBackgroundColor)
    }

    @ViewBuilder
    private func sourceTextField(_ placeholder: String, text: Binding<String>) -> some View {
        if settings.isPrism {
            PrismSourceTextField(placeholder: placeholder, text: text)
                .accessibilityLabel(placeholder)
        } else {
            TextField(placeholder, text: text).textFieldStyle(.roundedBorder)
        }
    }

    private var importToolPicker: some View {
        Button { toolSearch = ""; showToolPicker.toggle() } label: {
            HStack(spacing: 8) {
                Text(selectedTool.label)
                Spacer(minLength: 8)
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .medium))
            }
        }
        .modifier(SourceActionChrome()).disabled(busy)
        .accessibilityLabel(L10n.text("导入工具：") + selectedTool.label)
        .popover(isPresented: $showToolPicker, arrowEdge: .bottom) {
            let products = toolSearch.isEmpty ? ProductDirectory.importable : ProductDirectory.search(toolSearch).filter(\.canImport)
            VStack(alignment: .leading, spacing: 9) {
                Text(L10n.text("选择导入工具")).font(.headline)
                ThemedSearchField(title: L10n.text("搜索产品名称或别名"), text: $toolSearch)
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(products) { product in
                            ThemedChoiceRow(title: product.name, selected: selectedTool == product.tool) {
                                selectedTool = product.tool
                                showToolPicker = false
                            }
                        }
                        if products.isEmpty { Text(L10n.text("没有找到匹配的产品")).foregroundStyle(secondaryColor) }
                    }
                }.frame(height: 245)
            }
            .padding(14).frame(width: 290).background(backgroundColor)
            .foregroundStyle(primaryColor)
            .preferredColorScheme(settings.isDarkSkin ? .dark : nil)
        }
    }

    private func rateField(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.caption).foregroundStyle(secondaryColor)
            sourceTextField("0.00", text: text).accessibilityLabel(label + L10n.text("价格"))
        }
    }

    private func importFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText, .json, .plainText, .data]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        busy = true; status = L10n.text("正在校验文件…")
        let tool = selectedTool
        let target = initialTool
        Task {
            do {
                let (count, total) = try await Task.detached(priority: .utility) {
                    let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                    guard size <= 32 * 1_048_576 else { throw CocoaError(.fileReadTooLarge) }
                    let data = try Data(contentsOf: url)
                    let rows = try Self.records(in: data, format: url.pathExtension, selectedTool: tool, target: target)
                    return (try UsageImport.save(rows), rows.count)
                }.value
                status = L10n.text("已处理 \(total) 条明细，新增 \(count) 条。已有明细按标识核对。")
                usage.refresh()
            } catch { status = L10n.text("导入失败：") + error.localizedDescription }
            busy = false
        }
    }

    nonisolated static func records(in data: Data, format: String, selectedTool: ToolKind,
                                    target: ToolKind?) throws -> [UsageRecord] {
        let rows = try UsageImport.parse(data, format: format, tool: selectedTool)
        if let target, rows.contains(where: { $0.tool != target }) {
            throw UsageImport.ImportError(message: L10n.text("文件含有其他产品标识。请在用量来源中导入多产品文件，或仅保留当前产品的记录。"))
        }
        return rows
    }
    private func syncTrae() {
        syncingTrae = true; traeStatus = L10n.text("正在查询官方用量…")
        Task {
            do {
                let count = try await TraeUsageClient.fetchAndSave()
                traeStatus = L10n.text("已同步近 30 天 \(count) 个会话")
                usage.refresh()
            } catch { traeStatus = error.localizedDescription }
            syncingTrae = false
        }
    }
    private func openAPIUsageDirectory() {
        openMeteringDirectory(APIUsageScanner.directory(), guides: ["README.md", "tokenmini_deepseek.py"])
    }
    private func openProductUsageDirectory() {
        openMeteringDirectory(APIUsageScanner.productDirectory(), guides: ["PRODUCT-USAGE.md"])
    }
    private func openProductUsageGuide() {
        guard let file = Bundle.main.resourceURL?.appendingPathComponent("Integrations/PRODUCT-USAGE.md"),
              FileManager.default.isReadableFile(atPath: file.path) else {
            status = L10n.text("安装包中缺少用量文件格式说明。")
            return
        }
        if !NSWorkspace.shared.open(file) { NSWorkspace.shared.activateFileViewerSelecting([file]) }
    }
    private func openMeteringDirectory(_ directory: URL, guides: [String]) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            for name in guides {
                if let source = Bundle.main.resourceURL?.appendingPathComponent("Integrations/" + name),
                   FileManager.default.fileExists(atPath: source.path),
                   !FileManager.default.fileExists(atPath: directory.appendingPathComponent(name).path) {
                    try FileManager.default.copyItem(at: source, to: directory.appendingPathComponent(name))
                }
            }
            if !NSWorkspace.shared.open(directory) { status = L10n.text("无法打开用量接入目录。") }
        } catch { status = L10n.text("无法打开用量接入目录。") }
    }
    private func saveTemplate() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "TokenMini-" + selectedTool.rawValue + "-usage.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let template = "productID,id,timestamp,model,input,output,cacheRead,cacheWrite,billedCostUSD,costUSD,project,session\n"
        do { try template.write(to: url, atomically: true, encoding: .utf8); status = L10n.text("空模板已保存。请填写产品标识、明细 ID、实际时间和来源提供的用量或账单金额，再选择此文件。") }
        catch { status = error.localizedDescription }
    }
    private func savePrice() {
        guard let i = Double(input), let o = Double(output), let r = Double(read), let w = Double(write),
              !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            status = L10n.text("请填写完整模型 ID 和四项非负价格；免费项填 0。"); return
        }
        do {
            try PricingTable.saveCustomPrice(model: model, rate: .init(input: i, output: o, cacheWrite: w, cacheRead: r))
            status = L10n.text("已保存自定义价格，正在重新计算。")
            usage.refresh()
        } catch { status = L10n.text("价格无效：请填写有限的非负数字。") }
    }
}

/// Reuse the same Prism controls as the dashboard; keep native controls in Classic.
private struct SourceActionChrome: ViewModifier {
    @ObservedObject private var settings = DisplaySettings.shared
    func body(content: Content) -> some View {
        if settings.isPrism {
            content.buttonStyle(PrismButtonStyle())
        } else if settings.isHUD {
            content.buttonStyle(HUDButtonStyle(accent: HUD.cyan, size: 11))
        } else {
            content.buttonStyle(.bordered).tint(themeAccent())
        }
    }
}
