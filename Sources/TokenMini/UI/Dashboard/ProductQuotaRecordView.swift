import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ProductQuotaRecordView: View {
    let tool: ToolKind
    let save: (URL, Data) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var account = ""
    @State private var asOf = Date()
    @State private var validUntil = Date().addingTimeInterval(86_400)
    @State private var meters = [Draft()]
    @State private var error = ""

    private struct Draft: Identifiable {
        let id = UUID()
        var name = ""
        var unit = "%"
        var left = ""
        var total = ""
        var models = ""
        var hasReset = false
        var reset = Date().addingTimeInterval(86_400)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.text("手动记录")).font(.title3.weight(.semibold))
            Text(tool.label).font(.headline)
            TextField(L10n.text("账户备注"), text: $account)
            DatePicker(L10n.text("数据时间"), selection: $asOf)
            DatePicker(L10n.text("有效至"), selection: $validUntil)
            Text(L10n.text("超过有效时间或已到重置点的读数将显示为过期。")).font(.caption).foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach($meters) { $meter in
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                TextField(L10n.text("额度名称"), text: $meter.name)
                                if meters.count > 1 {
                                    Button { meters.removeAll { $0.id == meter.id } } label: {
                                        Image(systemName: "minus.circle")
                                    }.accessibilityLabel(L10n.text("移除此项"))
                                }
                            }
                            HStack {
                                TextField(L10n.text("剩余额度"), text: $meter.left)
                                TextField(L10n.text("总额（可选）"), text: $meter.total)
                                TextField(L10n.text("单位"), text: $meter.unit).help("% / CNY / USD / credits / tokens")
                            }
                            TextField(L10n.text("适用模型 ID（账户共享时留空）"), text: $meter.models)
                                .help(L10n.text("按来源填写准确的模型 ID，多个模型以逗号分隔。"))
                            Toggle(L10n.text("提供重置时间"), isOn: $meter.hasReset)
                            if meter.hasReset { DatePicker(L10n.text("重置时间"), selection: $meter.reset) }
                        }
                        Divider()
                    }
                    Button(L10n.text("添加另一项额度")) { meters.append(Draft()) }.disabled(meters.count >= 64)
                }
            }.frame(minHeight: 118, maxHeight: 250)
            if !error.isEmpty { Text(error).font(.caption).foregroundStyle(.orange) }
            HStack {
                Spacer()
                Button(L10n.text("取消")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L10n.text("保存并连接")) { write() }.keyboardShortcut(.defaultAction)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(22)
        .frame(width: 465)
    }

    private func write() {
        do {
            let iso = ISO8601DateFormatter()
            let rows = try meters.map { meter -> [String: Any] in
                guard let name = ProductQuotaReceipts.text(meter.name), let unit = ProductQuotaReceipts.text(meter.unit, limit: 20),
                      let left = ProductQuotaReceipts.number(meter.left) else { throw ProductQuotaFailure.malformed }
                var row: [String: Any] = ["label": name, "unit": unit, "remaining": left]
                if !meter.models.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    row["models"] = meter.models.components(separatedBy: CharacterSet(charactersIn: ",，、"))
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                }
                if !meter.total.isEmpty {
                    guard let total = ProductQuotaReceipts.number(meter.total) else { throw ProductQuotaFailure.malformed }
                    row["total"] = total
                }
                if meter.hasReset { row["resetsAt"] = iso.string(from: meter.reset) }
                return row
            }
            guard let name = ProductQuotaReceipts.text(account) else { throw ProductQuotaFailure.account }
            let root: [String: Any] = ["version": 1, "product": tool.rawValue, "account": name, "asOf": iso.string(from: asOf),
                                        "validUntil": iso.string(from: validUntil), "meters": rows]
            let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
            let draft = ProductQuotaConnection(id: UUID(), tool: tool, account: name, source: .file)
            _ = try ProductQuotaReceipts.read(data, for: draft, now: Date())
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.json]
            panel.nameFieldStringValue = "quota-" + tool.rawValue + ".json"
            guard panel.runModal() == .OK, let file = panel.url else { return }
            try save(file, data)
        } catch { self.error = error.localizedDescription }
    }
}
