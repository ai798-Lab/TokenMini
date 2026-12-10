import SwiftUI

struct ProductDirectoryView: View {
    let onSelect: (ToolKind) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var usage: UsageStore
    @EnvironmentObject private var quota: QuotaStore
    @ObservedObject private var settings = DisplaySettings.shared
    @ObservedObject private var pins = ProductPins.shared
    @State private var query = ""
    @State private var region: ProductRegion?
    @State private var category: ProductCategory?
    @State private var importing: ToolKind?

    init(onSelect: @escaping (ToolKind) -> Void) {
        self.onSelect = onSelect
    }

    var body: some View {
        let matches = ProductDirectory.search(query, region: region, category: category)
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(L10n.text("产品目录")).font(.system(size: 21, weight: .bold))
                    Spacer()
                    Button(L10n.text("完成")) { dismiss() }
                        .modifier(PrismSecondaryAction()).keyboardShortcut(.cancelAction)
                }
                Text(L10n.text("加入「我的产品」后，即使本期没有用量，也能在看板上找到它。"))
                    .font(.callout).foregroundStyle(secondaryColor)
                ThemedSearchField(title: L10n.text("搜索产品名称或别名"), text: $query)
                    .accessibilityIdentifier("product-directory-search")
                HStack(spacing: 12) {
                    ThemedActionMenu(title: region?.label ?? L10n.text("全部地区"), actions:
                        [(L10n.text("全部地区"), { region = nil })] +
                        ProductRegion.allCases.map { value in (value.label, { region = value }) })
                    ThemedActionMenu(title: category?.label ?? L10n.text("全部类别"), actions:
                        [(L10n.text("全部类别"), { category = nil })] +
                        ProductCategory.allCases.map { value in (value.label, { category = value }) })
                    if !query.isEmpty || region != nil || category != nil {
                        Button(L10n.text("重置筛选")) { query = ""; region = nil; category = nil }
                            .modifier(PrismSecondaryAction())
                    }
                    Spacer()
                    Text(L10n.text("\(matches.count) 个产品")).font(.caption).monospacedDigit()
                        .foregroundStyle(secondaryColor)
                }
            }
            .padding(.horizontal, 22).padding(.vertical, 18)
            Divider()
            if matches.isEmpty {
                ContentUnavailableView(L10n.text("没有找到匹配的产品"), systemImage: "magnifyingglass")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if settings.isDarkSkin {
                HUDScrollView(accent: themeAccent()) { rows(matches) }
            } else {
                ScrollView { rows(matches) }
            }
        }
        .frame(width: 700, height: 580)
        .foregroundStyle(settings.isPrism ? Prism.silver : settings.isHUD ? HUD.text : settings.isLED ? LED.text : .primary)
        .background(settings.isPrism ? Prism.bg : settings.isHUD ? HUD.bg : settings.isLED ? LED.bg : Color(nsColor: .windowBackgroundColor))
        .tint(themeAccent())
        .preferredColorScheme(settings.isDarkSkin ? .dark : nil)
        .sheet(item: $importing) { tool in
            UsageSourcesView(initialTool: tool).environmentObject(usage).environmentObject(quota)
        }
    }

    private var secondaryColor: Color {
        settings.isPrism ? Prism.secondary : settings.isHUD ? HUD.dim : settings.isLED ? LED.dim : .secondary
    }

    private func rows(_ products: [DirectoryProduct]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(products) { product in
                HStack(spacing: 12) {
                    Button {
                        dismiss()
                        onSelect(product.tool)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(product.name).font(.system(size: 14, weight: .semibold))
                            HStack(spacing: 6) {
                                Text(product.category.label)
                                Text("·").accessibilityHidden(true)
                                Text(product.access.label)
                            }.font(.system(size: 11)).foregroundStyle(secondaryColor)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(product.meteringDetail)
                    .accessibilityLabel(L10n.text("查看 \(product.name) 详情"))
                    .accessibilityValue(product.access.label)
                    .accessibilityIdentifier("product-directory-detail-" + product.tool.rawValue)
                    .contextMenu {
                        Button(L10n.text("复制产品标识 \(product.tool.rawValue)")) {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(product.tool.rawValue, forType: .string)
                        }
                    }
                    if product.canImport {
                        Button(L10n.text("导入用量")) { importing = product.tool }
                            .modifier(PrismSecondaryAction())
                            .accessibilityLabel(L10n.text("导入 \(product.name) 用量"))
                            .accessibilityIdentifier("product-directory-import-" + product.tool.rawValue)
                    }
                    if let destination = product.officialURL {
                        Link(destination: destination) {
                            Image(systemName: "arrow.up.right.square").font(.system(size: 14))
                                .frame(width: 24, height: 25)
                        }
                        .foregroundStyle(themeAccent()).help(L10n.text("打开官网"))
                        .accessibilityLabel(L10n.text("打开 \(product.name) 官网"))
                    }
                    let pinned = pins.tools.contains(product.tool)
                    Button { pins.toggle(product.tool) } label: {
                        Label(pinned ? L10n.text("已加入") : L10n.text("加入"), systemImage: pinned ? "checkmark" : "plus")
                    }
                    .modifier(PrismSecondaryAction(prominent: pinned))
                    .accessibilityLabel(pinned ? L10n.text("从我的产品移除 \(product.name)") : L10n.text("将 \(product.name) 加入我的产品"))
                    .accessibilityAddTraits(pinned ? .isSelected : [])
                    .accessibilityIdentifier("product-directory-pin-" + product.tool.rawValue)
                }
                .padding(.vertical, 9)
                Divider()
            }
        }
        .padding(.horizontal, 22)
    }
}
