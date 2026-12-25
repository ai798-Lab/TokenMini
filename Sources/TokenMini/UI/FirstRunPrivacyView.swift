import SwiftUI

struct FirstRunPrivacyView: View {
    @EnvironmentObject private var quota: QuotaStore
    let onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                HUDStatusDot(color: HUD.cyan, size: 7)
                Text(verbatim: "TokenMini")
                    .font(HUD.mono(10, .bold))
                    .foregroundStyle(HUD.cyan)
                Spacer()
                Text(AppInfo.version).font(HUD.mono(8)).foregroundStyle(HUD.faint)
            }
            .padding(.bottom, 17)

            Text(L10n.text("数据先留在你的 Mac。"))
                .font(.system(size: 27, weight: .bold, design: .rounded))
                .foregroundStyle(HUD.text)
            Text(L10n.text("继续前，请先了解 TokenMini 会读取什么、不会做什么。"))
                .font(.system(size: 12.5))
                .foregroundStyle(HUD.dim)
                .lineSpacing(4)
                .padding(.top, 8)

            VStack(spacing: 10) {
                notice("doc.text.magnifyingglass", L10n.text("本地会话统计"),
                       L10n.text("在本机读取支持的 AI 工具用量及你提供的计量文件。"))
                notice("hand.raised", L10n.text("默认不上传"),
                       L10n.text("不含广告。产品统计默认关闭，经你同意才发送；登录排行榜后才同步每日汇总。"))
                notice("dollarsign.circle", L10n.text("费用按数据来源标注"),
                       L10n.text("实际扣费、工具报告的费用和按模型价格计算的预估分别展示。"))
                notice("trash.slash", L10n.text("清理需要再次确认"),
                       L10n.text("可清理废纸篓、缓存和日志。确认后会永久删除所选项目，无法恢复。"))
            }
            .padding(.top, 20)

            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: Binding(
                    get: { quota.claudeAccessEnabled },
                    set: { quota.setClaudeAccessEnabled($0) })) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L10n.text("启用 Claude 额度（5 小时 / 每周）"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(HUD.text)
                        Text(L10n.text("默认关闭；开启前会确认读取钥匙串凭证并查询 5 小时与每周额度"))
                            .font(.system(size: 9.5))
                            .foregroundStyle(HUD.faint)
                    }
                }
                .toggleStyle(ThemedCheckToggleStyle())
                Text(L10n.text("通知默认关闭，可稍后在设置中主动开启。"))
                    .font(HUD.mono(8))
                    .foregroundStyle(HUD.faint)
            }
            .padding(13)
            .background(HUD.panel)
            .overlay(CutCorner(cut: 7).stroke(HUD.gridline, lineWidth: 1))
            .clipShape(CutCorner(cut: 7))
            .padding(.top, 18)

            Spacer()

            HStack {
                Button(L10n.text("隐私说明")) { NSWorkspace.shared.open(AppInfo.privacy) }
                    .buttonStyle(.plain)
                    .font(HUD.mono(9))
                    .foregroundStyle(HUD.dim)
                Spacer()
                Button(L10n.text("开始使用")) { onContinue() }
                    .buttonStyle(HUDButtonStyle(size: 11))
            }
        }
        .padding(20)
        .frame(width: 340, height: 560)
        .background(HUD.bg)
        .preferredColorScheme(.dark).tint(themeAccent())
    }

    private func notice(_ icon: String, _ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundStyle(HUD.cyan)
                .frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(HUD.text)
                Text(body).font(.system(size: 10)).foregroundStyle(HUD.dim).lineSpacing(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
