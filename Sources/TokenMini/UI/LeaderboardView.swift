import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct LeaderboardView: View {
    @EnvironmentObject private var leaderboard: LeaderboardStore
    @ObservedObject private var settings = DisplaySettings.shared
    @State private var showLoginSheet = false
    @State private var showProfileEditor = false
    @State private var showPrivacySheet = false
    @State private var confirmLeave = false

    private var loadKey: String { "\(leaderboard.metric.rawValue)-\(leaderboard.period.rawValue)" }

    var body: some View {
        VStack(spacing: 0) {
            if settings.isCine {
                CineSprocketBar(edgeLabel: "RANKINGS · KODAK 5219 · 35MM")
                Rectangle().fill(Cine.line).frame(height: 1)
            }
            header
            divider
            Group {
                if settings.isPrism {
                    HUDScrollView(accent: Prism.mint) { pageContent }
                } else if settings.isCine {
                    HUDScrollView(accent: Cine.amber) { pageContent }
                } else {
                    ScrollView { pageContent }
                }
            }.background(contentBackground)
        }
        .frame(minWidth: 600, minHeight: 640)
        .background(baseBackground)
        .preferredColorScheme(settings.isDarkSkin ? .dark : nil)
        .tint(accent)
        .task(id: loadKey) { await leaderboard.load() }
        .onAppear { bringToFront() }
        .onDisappear { DisplaySettings.shared.applyDockVisibility() }
        .sheet(isPresented: $showLoginSheet) {
            ZopcLoginSheet(accent: accent, primary: primary, muted: muted, faint: faint, baseBackground: baseBackground)
                .environmentObject(leaderboard)
        }
        .sheet(isPresented: $showProfileEditor) {
            ZopcProfileEditorSheet(accent: accent, primary: primary, muted: muted, faint: faint, baseBackground: baseBackground)
                .environmentObject(leaderboard)
        }
        .sheet(isPresented: $showPrivacySheet) {
            ZopcPrivacySheet(
                accent: accent, primary: primary, muted: muted, faint: faint, danger: danger,
                baseBackground: baseBackground,
                onRequestLeave: {
                    showPrivacySheet = false
                    confirmLeave = true
                }
            )
            .environmentObject(leaderboard)
        }
        .alert(L10n.text("退出排行榜？"), isPresented: $confirmLeave) {
            Button(L10n.text("取消"), role: .cancel) {}
            Button(L10n.text("退出并删除榜单数据"), role: .destructive) {
                Task { await leaderboard.leave() }
            }
        } message: {
            Text(L10n.text("退出后会停止同步并删除公开排行榜数据，你在 ZOPC 官网的账号与资料不受影响；TokenMini 的全部本地监控功能仍可正常使用。"))
        }
    }

    private var pageContent: some View {
        VStack(spacing: 14) {
            if let message = leaderboard.message { messageBar(message) }
            membershipCard
            rankingCard
        }.padding(18)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Circle().fill(leaderboard.isJoined ? success : muted).frame(width: 7, height: 7)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.text("消耗排行"))
                    .font(titleFont)
                    .foregroundStyle(primary)
                Text(leaderboard.isJoined
                     ? L10n.text("已接入 ZOPC 官网账号 · 每日汇总自动同步")
                     : L10n.text("查看你的 Token 消耗排在第几 · 无需登录也可浏览"))
                    .font(captionFont)
                    .foregroundStyle(muted)
            }
            Spacer()
            Button { NSWorkspace.shared.open(AppInfo.rankings) } label: {
                Label(L10n.text("网页榜单"), systemImage: "arrow.up.right")
            }
            .modifier(PrismSecondaryAction())
            .font(captionFont).foregroundStyle(accent)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(baseBackground.opacity(0.97))
    }

    private var membershipCard: some View {
        GlassCard {
            if leaderboard.isJoined {
                joinedContent
            } else {
                joinContent
            }
        }
    }

    private var joinContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L10n.text("登录 ZOPC 账号，自动加入排行榜"))
                    .font(sectionFont)
                    .foregroundStyle(primary)
                Spacer()
                Text(L10n.text("默认公开 · 可随时打码"))
                    .font(captionFont)
                    .foregroundStyle(accent)
            }
            Text(L10n.text("App 内直接输入手机号验证码登录，无需跳浏览器。新手机号将自动注册成为 ZOPC 官网用户；ZOPC 会员自动同步官网头像、昵称与会员编号。仅上传上海时区每日总 Token 与预估消费，不上传对话、代码路径或凭证。"))
                .font(bodyFont)
                .foregroundStyle(muted)
                .lineSpacing(3)
            HStack {
                primaryJoinButton
                if leaderboard.signingIn { ProgressView().controlSize(.small) }
                Spacer()
                Text(L10n.text("不登录不影响本地监控"))
                    .font(captionFont)
                    .foregroundStyle(faint)
            }
        }
    }

    @ViewBuilder
    private var primaryJoinButton: some View {
        if settings.isPrism {
            Button(L10n.text("手机号验证码登录并加入")) { showLoginSheet = true }
                .buttonStyle(PrismButtonStyle(prominent: true, size: 12))
                .disabled(leaderboard.signingIn)
        } else if settings.isCine {
            Button(L10n.text("手机号验证码登录并加入")) { showLoginSheet = true }
                .buttonStyle(CineButtonStyle(prominent: true, size: 12))
                .disabled(leaderboard.signingIn)
        } else if settings.isHUD {
            Button(L10n.text("手机号验证码登录并加入")) { showLoginSheet = true }
                .buttonStyle(HUDButtonStyle(size: 11))
                .disabled(leaderboard.signingIn)
        } else if settings.isLED {
            Button(L10n.text("手机号验证码登录并加入")) { showLoginSheet = true }
                .buttonStyle(LEDGhostButtonStyle(size: 11, prominent: true))
                .disabled(leaderboard.signingIn)
        } else {
            Button(L10n.text("手机号验证码登录并加入")) { showLoginSheet = true }
                .buttonStyle(.borderedProminent)
                .disabled(leaderboard.signingIn)
        }
    }

    private var joinedContent: some View {
        let profile = leaderboard.profile
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                ZopcAvatarView(
                    avatarRef: profile?.avatarRef,
                    avatarUrl: profile?.avatarUrl,
                    fallbackText: profile?.nickname ?? "Z",
                    isMember: profile?.isMember ?? false,
                    masked: false,
                    size: 42,
                    accent: accent,
                    border: settings.isPrism ? Prism.line : accent.opacity(0.25)
                )
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(profile?.nickname ?? L10n.text("已登录"))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(primary)
                            .lineLimit(1)
                        if let displayId = profile?.displayId, !displayId.isEmpty {
                            Text(profile?.isMember == true ? displayId : "ID \(displayId)")
                                .font(.system(size: 11, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(profile?.isMember == true ? accent : muted)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(profile?.isMember == true ? accent.opacity(0.10) : Color.clear)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4)
                                        .strokeBorder(profile?.isMember == true ? accent.opacity(0.5) : (settings.isPrism ? Prism.line : accent.opacity(0.25)))
                                )
                        }
                    }
                    HStack(spacing: 6) {
                        Text(profile?.isMember == true
                             ? L10n.text("ZOPC 官网会员 · 资料双向同步")
                             : L10n.text("ZOPC 官网注册用户"))
                            .font(captionFont).foregroundStyle(faint)
                        if leaderboard.syncing {
                            Text(L10n.text("· 同步中")).font(captionFont).foregroundStyle(accent)
                        } else if let date = leaderboard.lastSyncAt {
                            Text("· " + date.formatted(date: .omitted, time: .shortened))
                                .font(captionFont).foregroundStyle(faint)
                        }
                    }
                }
                Spacer()
                HStack(spacing: 6) {
                    Button(L10n.text("编辑资料")) { showProfileEditor = true }
                        .modifier(PrismSecondaryAction())
                        .font(captionFont).foregroundStyle(primary)
                    Button(L10n.text("立即同步")) { Task { await leaderboard.syncIfNeeded(force: true) } }
                        .modifier(PrismSecondaryAction())
                        .font(captionFont).foregroundStyle(accent)
                }
            }

            HStack(spacing: 10) {
                standing(L10n.text("Token 消耗榜名次") + " · " + leaderboard.period.label, leaderboard.me?.tokens, metric: .tokens)
                standing(L10n.text("预估消费榜名次") + " · " + leaderboard.period.label, leaderboard.me?.cost, metric: .cost)
            }

            Divider().opacity(settings.isDarkSkin ? 0.2 : 0.8)

            HStack(spacing: 12) {
                Toggle(isOn: Binding(
                    get: { leaderboard.profile?.publicProfile ?? true },
                    set: { value in Task { await leaderboard.setPublicProfile(value) } }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.text("公开展示头像、昵称与 ID")).font(bodyFont).foregroundStyle(primary)
                        Text((leaderboard.profile?.publicProfile ?? true)
                             ? L10n.text("默认公开 · 与 ZOPC 官网身份保持一致")
                             : L10n.text("已开启隐私保护 · 他人看到：") + RankingProfile.masked(profile?.nickname ?? ""))
                            .font(captionFont).foregroundStyle(faint)
                    }
                }
                .toggleStyle(PrismSecondaryToggleStyle(isSwitch: true))
                Spacer(minLength: 8)
                Button(L10n.text("隐私与退出")) { showPrivacySheet = true }
                    .modifier(PrismSecondaryAction())
                    .font(captionFont).foregroundStyle(muted)
            }
        }
    }

    private func standing(
        _ title: String,
        _ value: RankingStanding?,
        metric: RankingMetric
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(captionFont).foregroundStyle(muted)
            HStack(alignment: .firstTextBaseline) {
                Text(value?.rank.map { String(format: "#%02d", $0) } ?? L10n.text("暂未上榜"))
                    .font(.system(size: 22, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(value?.rank == nil ? muted : accent)
                Spacer()
                Text(format(value?.value ?? 0, metric: metric))
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(primary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(settings.isPrism ? Prism.panelHi : accent.opacity(0.06))
        .overlay(RoundedRectangle(cornerRadius: settings.isPrism ? Prism.radius : 8)
            .stroke(settings.isPrism ? Prism.line : accent.opacity(0.18)))
        .clipShape(RoundedRectangle(cornerRadius: settings.isPrism ? Prism.radius : 8))
    }

    private var rankingCard: some View {
        GlassCard(padding: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    ThemedSegmented(
                        items: RankingMetric.allCases.map { ($0, $0.label) },
                        selection: $leaderboard.metric,
                        size: 11
                    )
                    Spacer()
                    HStack(spacing: 4) {
                        ForEach(RankingPeriod.allCases) { p in
                            let active = leaderboard.period == p
                            Button(p.label) { leaderboard.period = p }
                                .buttonStyle(.plain)
                                .font(.system(size: 11, weight: active ? .semibold : .medium))
                                .foregroundStyle(active ? accent : muted)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: Prism.controlRadius)
                                        .fill(active ? (settings.isPrism ? Prism.panelHi : accent.opacity(0.12)) : Color.clear)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: Prism.controlRadius)
                                        .strokeBorder(active ? accent.opacity(0.55) : (settings.isPrism ? Prism.line : Color.clear), lineWidth: 1)
                                )
                        }
                    }
                }
                .padding(.horizontal, 15)
                .padding(.vertical, 12)

                Divider().opacity(settings.isDarkSkin ? 0.2 : 1)

                HStack {
                    HStack(spacing: 12) {
                        Text(L10n.text("名次")).frame(width: 28, alignment: .leading)
                        Text(L10n.text("成员 / ID"))
                    }
                    Spacer()
                    Text(leaderboard.metric == .tokens
                         ? L10n.text("Token 消耗（含估算费用）")
                         : L10n.text("预估消费（含 Token）"))
                }
                .font(.system(size: 11))
                .foregroundStyle(faint)
                .padding(.horizontal, 15)
                .padding(.vertical, 8)
                .background(baseBackground.opacity(0.7))

                Divider().opacity(settings.isDarkSkin ? 0.16 : 0.8)

                if leaderboard.loading {
                    stateView(L10n.text("正在读取榜单…"), progress: true)
                } else if let error = leaderboard.rankingError {
                    rankingErrorView(error)
                } else if let entries = leaderboard.ranking?.entries, !entries.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(entries) { entry in
                            rankingRow(entry)
                            if entry.id != entries.last?.id {
                                Divider().opacity(settings.isDarkSkin ? 0.12 : 0.55)
                            }
                        }
                    }
                    if let meEntry = leaderboard.ranking?.meEntry {
                        VStack(alignment: .leading, spacing: 0) {
                            Rectangle().fill(accent.opacity(0.45)).frame(height: 1)
                            Text(L10n.text("我的当前位置"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(accent)
                                .padding(.horizontal, 15)
                                .padding(.top, 8)
                            rankingRow(meEntry)
                        }
                        .background(settings.isPrism ? Prism.panelHi : accent.opacity(0.06))
                    }
                } else {
                    stateView(L10n.text("当前周期还没有人上榜。登录后你可以成为第一位。"), progress: false)
                }

                Divider().opacity(settings.isDarkSkin ? 0.16 : 0.8)

                HStack {
                    Text(leaderboard.metric == .cost
                         ? L10n.text("费用为按公开模型价格计算的 API 等价预估，不代表订阅实际扣款。")
                         : L10n.text("按上海时区（UTC+8）按日汇总统计，仅上报总量。"))
                    Spacer()
                    Text(L10n.text("价格表 ") + PricingTable.snapshotVersion)
                        .monospacedDigit()
                }
                .font(.system(size: 11))
                .foregroundStyle(faint)
                .padding(.horizontal, 15)
                .padding(.vertical, 10)
                .background(baseBackground.opacity(0.7))
            }
        }
    }

    private func rankingRow(_ entry: RankingEntry) -> some View {
        let hideToOthers = entry.isMasked && !entry.isMe
        let isTop3 = entry.rank <= 3
        let primaryVal = format(entry.value, metric: leaderboard.metric)
        let secondaryVal: String = {
            if leaderboard.metric == .tokens {
                return entry.costMicroUsd > 0 ? L10n.text("约 ") + settings.currencyStr(Double(entry.costMicroUsd) / 1_000_000) : ""
            } else {
                return entry.tokens > 0 ? settings.tokens(Int(clamping: entry.tokens)) : ""
            }
        }()

        return HStack(spacing: 12) {
            Text(String(format: "%02d", entry.rank))
                .font(.system(size: 13, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(entry.rank == 1 || entry.isMe ? accent : (isTop3 ? primary : faint))
                .frame(width: 28, alignment: .leading)

            ZopcAvatarView(
                avatarRef: entry.avatarRef,
                avatarUrl: entry.avatarUrl,
                fallbackText: entry.name,
                isMember: entry.isMember,
                masked: hideToOthers,
                size: 30,
                accent: accent,
                border: settings.isPrism ? Prism.line : accent.opacity(0.25)
            )

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(entry.name)
                        .font(.system(size: 13, weight: isTop3 || entry.isMe ? .semibold : .medium))
                        .foregroundStyle(primary)
                        .lineLimit(1)
                    if entry.isMe {
                        Text(L10n.text("你"))
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(settings.isPrism ? Prism.bg : .white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(RoundedRectangle(cornerRadius: 3).fill(accent))
                    }
                    if entry.isMember {
                        Text("ZOPC")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(accent.opacity(0.45)))
                    }
                    if entry.isMe && entry.isMasked {
                        Text(L10n.text("（对外打码）"))
                            .font(.system(size: 11))
                            .foregroundStyle(faint)
                    }
                }
                if let displayId = entry.displayId, !displayId.isEmpty {
                    Text(displayId)
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(faint)
                        .lineLimit(1)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(primaryVal)
                    .font(.system(size: 13, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(entry.rank == 1 || entry.isMe ? accent : primary)
                if !secondaryVal.isEmpty {
                    Text(secondaryVal)
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(faint)
                }
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 10)
        .background(
            entry.isMe
                ? accent.opacity(0.08)
                : (isTop3 && settings.isPrism ? Prism.panelHi.opacity(0.45) : Color.clear)
        )
        .overlay(alignment: .leading) {
            if entry.isMe {
                Rectangle().fill(accent).frame(width: 2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("第 \(entry.rank) 名，\(entry.name)，\(primaryVal)"))
    }

    private func stateView(_ text: String, progress: Bool) -> some View {
        HStack(spacing: 9) {
            if progress { ProgressView().controlSize(.small) }
            Text(text).font(bodyFont).foregroundStyle(muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private func rankingErrorView(_ text: String) -> some View {
        VStack(spacing: 10) {
            Text(text).font(bodyFont).foregroundStyle(muted)
            Button(L10n.text("重新加载")) { Task { await leaderboard.load() } }
                .modifier(PrismSecondaryAction()).font(captionFont).foregroundStyle(accent)
            Text(L10n.text("本地监控不受影响"))
                .font(captionFont).foregroundStyle(faint)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
    }

    private func messageBar(_ text: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(warning)
            Text(text).font(bodyFont).foregroundStyle(primary)
            Spacer()
            Button { leaderboard.message = nil } label: { Image(systemName: "xmark") }
                .buttonStyle(.plain).foregroundStyle(muted)
        }
        .padding(11)
        .background(warning.opacity(0.10))
        .overlay(RoundedRectangle(cornerRadius: Prism.radius).stroke(warning.opacity(0.28)))
        .clipShape(RoundedRectangle(cornerRadius: Prism.radius))
    }

    private func format(_ value: Int64, metric: RankingMetric) -> String {
        metric == .tokens
            ? settings.tokens(Int(clamping: value))
            : settings.currencyStr(Double(value) / 1_000_000)
    }

    private func bringToFront() {
        NSApp.setActivationPolicy(.regular)
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            let window = NSApp.windows.first {
                $0.identifier?.rawValue == "leaderboard" || $0.title == L10n.text("社区排行") || $0.title == L10n.text("消耗排行")
            }
            window?.makeKeyAndOrderFront(nil)
            window?.orderFrontRegardless()
        }
    }

    private var accent: Color { settings.isPrism ? Prism.mint : settings.isCine ? Cine.amber : settings.isLED ? LED.amber : (settings.isHUD ? HUD.cyan : .accentColor) }
    private var success: Color { settings.isCine ? Cine.teal : settings.isLED ? LED.green : (settings.isHUD ? HUD.green : .green) }
    private var danger: Color { settings.isCine ? Cine.recRed : settings.isLED ? LED.red : (settings.isHUD ? HUD.red : .red) }
    private var warning: Color { settings.isCine ? Cine.amber : settings.isLED ? LED.amber : (settings.isHUD ? HUD.amber : .orange) }
    private var primary: Color { settings.isPrism ? Prism.silver : settings.isCine ? Cine.silver : settings.isLED ? LED.text : (settings.isHUD ? HUD.text : .primary) }
    private var muted: Color { settings.isPrism ? Prism.secondary : settings.isCine ? Cine.secondary : settings.isLED ? LED.dim : (settings.isHUD ? HUD.dim : .secondary) }
    private var faint: Color { settings.isPrism ? Prism.faint : settings.isCine ? Cine.muted : settings.isLED ? LED.faint : (settings.isHUD ? HUD.faint : .secondary.opacity(0.75)) }
    private var baseBackground: Color { settings.isPrism ? Prism.bg : settings.isCine ? Cine.headerBg : settings.isLED ? LED.bg : (settings.isHUD ? HUD.bg : Color(nsColor: .windowBackgroundColor)) }
    private var titleFont: Font { settings.isPrism || settings.isCine ? Prism.label(18, .bold) : settings.isLED ? LED.display(18, .bold) : (settings.isHUD ? HUD.mono(17, .bold) : .title2.bold()) }
    private var sectionFont: Font { settings.isPrism || settings.isCine ? Prism.label(13, .semibold) : settings.isLED ? LED.display(13, .bold) : (settings.isHUD ? HUD.mono(12, .bold) : .headline) }
    private var bodyFont: Font { settings.isPrism || settings.isCine ? Prism.label(12) : settings.isLED ? LED.display(11, .medium) : (settings.isHUD ? HUD.mono(10) : .body) }
    private var captionFont: Font { settings.isPrism || settings.isCine ? Prism.label(11) : settings.isLED ? LED.mono(9) : (settings.isHUD ? HUD.mono(8.5) : .caption) }

    @ViewBuilder private var divider: some View {
        if settings.isDarkSkin {
            ZStack(alignment: .leading) {
                Rectangle().fill(accent.opacity(0.14)).frame(height: 1)
                Rectangle().fill(accent.opacity(0.85)).frame(width: 96, height: 1)
            }
        } else { Divider() }
    }

    @ViewBuilder private var contentBackground: some View {
        if settings.isPrism { Prism.bg }
        else if settings.isCine {
            ZStack { Cine.bg; CineGrainOverlay(opacity: 0.03) }
        } else if settings.isLED {
            ZStack { LED.bg; LEDDotMatrix(tint: LED.amber, pitch: 6, alpha: 0.04) }
        } else if settings.isHUD {
            ZStack { HUD.bg; if !settings.isPrism { HUDGridBackground() } }
        } else {
            Color(nsColor: .windowBackgroundColor)
        }
    }
}

// MARK: - Sheet 1: App 内嵌 ZOPC 手机号验证码登录（含海外访问码）

private struct ZopcLoginSheet: View {
    @EnvironmentObject private var leaderboard: LeaderboardStore
    @Environment(\.dismiss) private var dismiss
    let accent: Color
    let primary: Color
    let muted: Color
    let faint: Color
    let baseBackground: Color

    @State private var useSpecialCode = false
    @State private var phone = ""
    @State private var otpCode = ""
    @State private var specialCode = ""
    @State private var countdown = 0
    @State private var errorText: String?
    @State private var timerTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.text("登录 ZOPC 账号"))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(primary)
                    Text(L10n.text("App 内直接验证 · 自动同步官网资料并加入消耗排行"))
                        .font(.system(size: 11))
                        .foregroundStyle(muted)
                }
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain)
                    .foregroundStyle(muted)
            }

            if let errorText {
                Text(errorText)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.red.opacity(0.10), in: RoundedRectangle(cornerRadius: 4))
            }

            if !useSpecialCode {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(L10n.text("中国大陆手机号")).font(.system(size: 11, weight: .medium)).foregroundStyle(muted)
                        HStack(spacing: 8) {
                            Text("+86").font(.system(size: 12)).monospacedDigit().foregroundStyle(faint)
                            TextField(L10n.text("请输入 11 位手机号"), text: $phone)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12))
                                .monospacedDigit()
                                .foregroundStyle(primary)
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .background(baseBackground, in: RoundedRectangle(cornerRadius: Prism.controlRadius))
                        .overlay(RoundedRectangle(cornerRadius: Prism.controlRadius).strokeBorder(Prism.line))
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        Text(L10n.text("短信验证码")).font(.system(size: 11, weight: .medium)).foregroundStyle(muted)
                        HStack(spacing: 8) {
                            TextField(L10n.text("6 位验证码"), text: $otpCode)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12))
                                .monospacedDigit()
                                .foregroundStyle(primary)
                                .padding(.horizontal, 10)
                                .frame(height: 32)
                                .background(baseBackground, in: RoundedRectangle(cornerRadius: Prism.controlRadius))
                                .overlay(RoundedRectangle(cornerRadius: Prism.controlRadius).strokeBorder(Prism.line))

                            Button(countdown > 0 ? "\(countdown)s" : L10n.text("获取验证码")) {
                                sendCode()
                            }
                            .buttonStyle(PrismButtonStyle(prominent: false, accent: accent, size: 11))
                            .disabled(countdown > 0 || leaderboard.sendingOtp || phone.filter(\.isNumber).count < 11)
                        }
                    }

                    Button {
                        submitOTP()
                    } label: {
                        HStack(spacing: 6) {
                            if leaderboard.signingIn { ProgressView().controlSize(.small) }
                            Text(L10n.text("登录并加入排行榜"))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrismButtonStyle(prominent: true, accent: accent, size: 12))
                    .disabled(leaderboard.signingIn || phone.filter(\.isNumber).count < 11 || otpCode.trimmingCharacters(in: .whitespaces).count < 4)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("• " + L10n.text("未注册手机号验证后将自动注册成为 ZOPC 官网用户"))
                        Text("• " + L10n.text("ZOPC 会员将自动同步官网头像、昵称与会员编号"))
                        Text("• " + L10n.text("排行榜默认公开展示资料，可随时在 App 内切换隐私打码"))
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(faint)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(baseBackground, in: RoundedRectangle(cornerRadius: Prism.controlRadius))
                    .overlay(RoundedRectangle(cornerRadius: Prism.controlRadius).strokeBorder(Prism.line.opacity(0.6)))

                    HStack {
                        Spacer()
                        Button(L10n.text("海外会员？使用访问码登录")) {
                            errorText = nil
                            useSpecialCode = true
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(muted)
                        Spacer()
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(L10n.text("海外会员专属访问码")).font(.system(size: 11, weight: .medium)).foregroundStyle(muted)
                        TextField(L10n.text("请输入 ZOPC 发放的访问码"), text: $specialCode)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .foregroundStyle(primary)
                            .padding(.horizontal, 10)
                            .frame(height: 32)
                            .background(baseBackground, in: RoundedRectangle(cornerRadius: Prism.controlRadius))
                            .overlay(RoundedRectangle(cornerRadius: Prism.controlRadius).strokeBorder(Prism.line))
                    }

                    Button {
                        submitSpecial()
                    } label: {
                        HStack(spacing: 6) {
                            if leaderboard.signingIn { ProgressView().controlSize(.small) }
                            Text(L10n.text("验证访问码并登录"))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrismButtonStyle(prominent: true, accent: accent, size: 12))
                    .disabled(leaderboard.signingIn || specialCode.trimmingCharacters(in: .whitespaces).isEmpty)

                    HStack {
                        Spacer()
                        Button(L10n.text("返回手机号验证码登录")) {
                            errorText = nil
                            useSpecialCode = false
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(muted)
                        Spacer()
                    }
                }
            }
        }
        .padding(20)
        .frame(width: 400)
        .background(Prism.panel)
        .onDisappear { timerTask?.cancel() }
    }

    private func sendCode() {
        errorText = nil
        Task {
            do {
                let wait = try await leaderboard.sendOTP(phone: phone)
                startCountdown(seconds: max(wait, 30))
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    private func submitOTP() {
        errorText = nil
        Task {
            do {
                try await leaderboard.loginWithOTP(phone: phone, code: otpCode)
                dismiss()
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    private func submitSpecial() {
        errorText = nil
        Task {
            do {
                try await leaderboard.loginWithSpecialCode(specialCode)
                dismiss()
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    private func startCountdown(seconds: Int) {
        timerTask?.cancel()
        countdown = seconds
        timerTask = Task {
            while countdown > 0 && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if !Task.isCancelled { countdown -= 1 }
            }
        }
    }
}

// MARK: - Sheet 2: 编辑资料（昵称 + 16 款内置像素头像 + 自定义上传，直接同步回 ZOPC 官网）

private struct ZopcProfileEditorSheet: View {
    @EnvironmentObject private var leaderboard: LeaderboardStore
    @Environment(\.dismiss) private var dismiss
    let accent: Color
    let primary: Color
    let muted: Color
    let faint: Color
    let baseBackground: Color

    @State private var nicknameDraft = ""
    @State private var statusMessage: String?
    @State private var isError = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.text("编辑个人资料"))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(primary)
                    Text(L10n.text("修改后的昵称与头像会同步写回 ZOPC 官网用户资料体系"))
                        .font(.system(size: 11))
                        .foregroundStyle(muted)
                }
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain)
                    .foregroundStyle(muted)
            }

            if let statusMessage {
                Text(statusMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(isError ? Color.red : accent)
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background((isError ? Color.red : accent).opacity(0.10), in: RoundedRectangle(cornerRadius: 4))
            }

            // 当前预览 + 昵称编辑
            HStack(spacing: 12) {
                ZopcAvatarView(
                    avatarRef: leaderboard.profile?.avatarRef,
                    avatarUrl: leaderboard.profile?.avatarUrl,
                    fallbackText: nicknameDraft.isEmpty ? (leaderboard.profile?.nickname ?? "Z") : nicknameDraft,
                    isMember: leaderboard.profile?.isMember ?? false,
                    masked: false,
                    size: 48,
                    accent: accent
                )
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.text("昵称（1–24 字）"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(muted)
                    HStack(spacing: 8) {
                        TextField(L10n.text("输入新昵称"), text: $nicknameDraft)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .foregroundStyle(primary)
                            .padding(.horizontal, 10)
                            .frame(height: 30)
                            .background(baseBackground, in: RoundedRectangle(cornerRadius: Prism.controlRadius))
                            .overlay(RoundedRectangle(cornerRadius: Prism.controlRadius).strokeBorder(Prism.line))

                        Button(L10n.text("保存昵称")) { saveNickname() }
                            .buttonStyle(PrismButtonStyle(prominent: true, accent: accent, size: 11))
                            .disabled(leaderboard.savingProfile || nicknameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }

            Divider().opacity(0.25)

            // 16 款内置像素符号头像选择器
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L10n.text("官网内置像素头像（16 款）"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(primary)
                    Spacer()
                    Button { pickAndUploadImage() } label: {
                        Label(L10n.text("上传本地图片"), systemImage: "photo.badge.plus")
                    }
                    .buttonStyle(PrismButtonStyle(prominent: false, accent: accent, size: 11))
                    .disabled(leaderboard.savingProfile)
                }

                ScrollView {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(ZopcBuiltinAvatars.all) { spec in
                            let selected = leaderboard.profile?.avatarRef == spec.id
                            Button {
                                pickBuiltin(spec.id)
                            } label: {
                                VStack(spacing: 5) {
                                    ZopcPixelAvatarCanvas(spec: spec)
                                        .frame(width: 44, height: 44)
                                        .clipShape(Circle())
                                        .overlay(
                                            Circle().strokeBorder(selected ? accent : Prism.line, lineWidth: selected ? 2 : 1)
                                        )
                                    Text(spec.label)
                                        .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                        .foregroundStyle(selected ? accent : muted)
                                        .lineLimit(1)
                                }
                                .padding(.vertical, 6)
                                .frame(maxWidth: .infinity)
                                .background(
                                    RoundedRectangle(cornerRadius: Prism.radius)
                                        .fill(selected ? accent.opacity(0.08) : baseBackground)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: Prism.radius)
                                        .strokeBorder(selected ? accent.opacity(0.6) : Prism.line.opacity(0.6))
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(leaderboard.savingProfile)
                        }
                    }
                }
                .frame(height: 240)
            }

            HStack {
                if leaderboard.savingProfile {
                    ProgressView().controlSize(.small)
                    Text(L10n.text("正在同步至 ZOPC 官网…")).font(.system(size: 11)).foregroundStyle(muted)
                } else {
                    Text(L10n.text("上传图片会自动居中裁切为 512×512 PNG")).font(.system(size: 11)).foregroundStyle(faint)
                }
                Spacer()
                Button(L10n.text("完成")) { dismiss() }
                    .buttonStyle(PrismButtonStyle(prominent: false, accent: accent, size: 11))
            }
        }
        .padding(20)
        .frame(width: 440)
        .background(Prism.panel)
        .onAppear {
            nicknameDraft = leaderboard.profile?.nickname ?? ""
        }
    }

    private func saveNickname() {
        statusMessage = nil
        Task {
            do {
                try await leaderboard.updateNickname(nicknameDraft)
                isError = false
                statusMessage = L10n.text("昵称已更新并同步到 ZOPC 官网")
            } catch {
                isError = true
                statusMessage = error.localizedDescription
            }
        }
    }

    private func pickBuiltin(_ id: String) {
        statusMessage = nil
        Task {
            do {
                try await leaderboard.selectBuiltinAvatar(id)
                isError = false
                statusMessage = L10n.text("头像已切换并同步到 ZOPC 官网")
            } catch {
                isError = true
                statusMessage = error.localizedDescription
            }
        }
    }

    private func pickAndUploadImage() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.png, .jpeg, .webP, .heic]
        panel.title = L10n.text("选择自定义头像图片")
        guard panel.runModal() == .OK, let url = panel.url else { return }

        statusMessage = nil
        Task {
            do {
                try await leaderboard.uploadCustomAvatar(from: url)
                isError = false
                statusMessage = L10n.text("自定义头像已上传并同步到 ZOPC 官网")
            } catch {
                isError = true
                statusMessage = error.localizedDescription
            }
        }
    }
}

// MARK: - Sheet 3: 隐私设置与退出排行榜

private struct ZopcPrivacySheet: View {
    @EnvironmentObject private var leaderboard: LeaderboardStore
    @Environment(\.dismiss) private var dismiss
    let accent: Color
    let primary: Color
    let muted: Color
    let faint: Color
    let danger: Color
    let baseBackground: Color
    let onRequestLeave: () -> Void

    var body: some View {
        let profile = leaderboard.profile
        let isPublic = profile?.publicProfile ?? true

        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(L10n.text("隐私设置与退出"))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(primary)
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain)
                    .foregroundStyle(muted)
            }

            Toggle(isOn: Binding(
                get: { isPublic },
                set: { value in Task { await leaderboard.setPublicProfile(value) } }
            )) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.text("公开展示头像、昵称与 ID")).font(.system(size: 12, weight: .semibold)).foregroundStyle(primary)
                    Text(L10n.text("关闭后，其他用户在排行榜里看不到你的真实头像与编号，昵称仅保留末位字。"))
                        .font(.system(size: 11)).foregroundStyle(muted)
                }
            }
            .toggleStyle(PrismSecondaryToggleStyle(isSwitch: true))
            .padding(12)
            .background(Prism.panelHi, in: RoundedRectangle(cornerRadius: Prism.radius))
            .overlay(RoundedRectangle(cornerRadius: Prism.radius).strokeBorder(Prism.line))

            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.text("其他用户在榜单里看到的你："))
                    .font(.system(size: 11))
                    .foregroundStyle(faint)
                HStack(spacing: 10) {
                    ZopcAvatarView(
                        avatarRef: profile?.avatarRef,
                        avatarUrl: profile?.avatarUrl,
                        fallbackText: profile?.nickname ?? "Z",
                        isMember: profile?.isMember ?? false,
                        masked: !isPublic,
                        size: 28,
                        accent: accent
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isPublic ? (profile?.nickname ?? "") : RankingProfile.masked(profile?.nickname ?? ""))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(primary)
                        Text(isPublic
                             ? (profile?.displayId ?? "")
                             : (profile?.isMember == true ? L10n.text("ZOPC 会员") : L10n.text("已隐藏 ID")))
                            .font(.system(size: 11))
                            .monospacedDigit()
                            .foregroundStyle(faint)
                    }
                    Spacer()
                }
            }
            .padding(12)
            .background(baseBackground, in: RoundedRectangle(cornerRadius: Prism.controlRadius))
            .overlay(RoundedRectangle(cornerRadius: Prism.controlRadius).strokeBorder(Prism.line))

            Divider().opacity(0.25)

            HStack {
                Button(L10n.text("退出并删除榜单数据"), role: .destructive) {
                    onRequestLeave()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(danger)
                Spacer()
                Button(L10n.text("完成")) { dismiss() }
                    .buttonStyle(PrismButtonStyle(prominent: true, accent: accent, size: 11))
            }
        }
        .padding(20)
        .frame(width: 400)
        .background(Prism.panel)
    }
}
