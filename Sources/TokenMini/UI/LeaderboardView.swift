import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct LeaderboardView: View {
    var embedded: Bool = false
    @EnvironmentObject private var leaderboard: LeaderboardStore
    @ObservedObject private var settings = DisplaySettings.shared
    @State private var showLoginSheet = false
    @State private var showProfileEditor = false
    @State private var showPrivacySheet = false
    @State private var confirmLeave = false

    private var loadKey: String { "\(leaderboard.metric.rawValue)-\(leaderboard.period.rawValue)" }

    var body: some View {
        Group {
            if embedded {
                pageContent
            } else {
                VStack(spacing: 0) {
                    header
                    divider
                    Group {
                        if settings.isPrism {
                            HUDScrollView(accent: Prism.mint) { pageContent }
                        } else if settings.isKlein {
                            HUDScrollView(accent: Klein.ice) { pageContent }
                        } else {
                            ScrollView { pageContent }
                        }
                    }.background(contentBackground)
                }
                .frame(minWidth: 600, minHeight: 640)
                .background(baseBackground)
                .preferredColorScheme(settings.forcedColorScheme)
                .tint(accent)
                .onAppear { bringToFront() }
                .onDisappear { DisplaySettings.shared.applyDockVisibility() }
            }
        }
        .task(id: loadKey) {
            await leaderboard.load()
            while !Task.isCancelled {
                let interval = max(60, leaderboard.ranking?.refreshIntervalSeconds ?? 900)
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled else { break }
                await leaderboard.load()
            }
        }
        .sheet(isPresented: $showLoginSheet) {
            ZopcLoginSheet(
                accent: accent, primary: primary, muted: muted, faint: faint,
                sheetBackground: sheetBackground, inputBackground: subCardFill,
                lineColor: cardLineColor, controlRadius: controlRadius
            )
            .environmentObject(leaderboard)
            .preferredColorScheme(settings.forcedColorScheme)
            .tint(accent)
        }
        .sheet(isPresented: $showProfileEditor) {
            ZopcProfileEditorSheet(
                accent: accent, memberAccent: memberAccent, primary: primary, muted: muted, faint: faint,
                sheetBackground: sheetBackground, inputBackground: subCardFill,
                lineColor: cardLineColor, controlRadius: controlRadius, cardRadius: subCardRadius
            )
            .environmentObject(leaderboard)
            .preferredColorScheme(settings.forcedColorScheme)
            .tint(accent)
        }
        .sheet(isPresented: $showPrivacySheet) {
            ZopcPrivacySheet(
                accent: accent, memberAccent: memberAccent, primary: primary, muted: muted, faint: faint, danger: danger,
                sheetBackground: sheetBackground, cardBackground: subCardFill,
                lineColor: cardLineColor, controlRadius: controlRadius, cardRadius: subCardRadius,
                onRequestLeave: {
                    showPrivacySheet = false
                    confirmLeave = true
                }
            )
            .environmentObject(leaderboard)
            .preferredColorScheme(settings.forcedColorScheme)
            .tint(accent)
        }
        .alert(L10n.text("退出排行榜？"), isPresented: $confirmLeave) {
            Button(L10n.text("取消"), role: .cancel) {}
            Button(L10n.text("退出并删除榜单数据"), role: .destructive) {
                Task { await leaderboard.leave() }
            }
        } message: {
            Text(L10n.text("退出后会停止同步并删除公开排行榜数据，账号本身与 TokenMini 的本地监控功能不受影响。"))
        }
    }

    private var pageContent: some View {
        VStack(spacing: 14) {
            if let message = leaderboard.message { messageBar(message) }
            membershipCard
            rankingCard
        }
        .padding(embedded ? 0 : 18)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Circle().fill(leaderboard.isJoined ? success : muted).frame(width: 7, height: 7)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.text("消耗排行"))
                    .font(titleFont)
                    .foregroundStyle(primary)
                Text(leaderboard.isJoined
                     ? L10n.text("已登录 · 每日汇总自动同步")
                     : L10n.text("查看你的 Token 消耗排在第几 · 无需登录也可浏览"))
                    .font(captionFont)
                    .foregroundStyle(muted)
            }
            Spacer()
            Button { NSWorkspace.shared.open(AppInfo.rankings) } label: {
                Label(L10n.text("网页榜单"), systemImage: "arrow.up.right")
            }
            .modifier(PrismSecondaryAction())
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
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(L10n.text("登录参与排行"))
                    .font(sectionFont)
                    .foregroundStyle(primary)
                Text(L10n.text("仅同步每日总量 · 默认公开可随时打码"))
                    .font(captionFont)
                    .foregroundStyle(muted)
            }
            Spacer(minLength: 8)
            if leaderboard.signingIn { ProgressView().controlSize(.small) }
            primaryJoinButton
        }
    }

    @ViewBuilder
    private var primaryJoinButton: some View {
        if settings.isPrism {
            Button(L10n.text("登录并加入")) { showLoginSheet = true }
                .buttonStyle(PrismButtonStyle(prominent: true, size: 12))
                .disabled(leaderboard.signingIn)
        } else if settings.isKlein {
            Button(L10n.text("登录并加入")) { showLoginSheet = true }
                .buttonStyle(KleinButtonStyle(prominent: true, size: 12))
                .disabled(leaderboard.signingIn)
        } else if settings.isGameBoy {
            Button(L10n.text("登录并加入")) { showLoginSheet = true }
                .buttonStyle(GameBoyButtonStyle(prominent: true, size: 11.5))
                .disabled(leaderboard.signingIn)
        } else if settings.isWalkman {
            Button(L10n.text("登录并加入")) { showLoginSheet = true }
                .buttonStyle(WalkmanButtonStyle(prominent: true, size: 12))
                .disabled(leaderboard.signingIn)
        } else if settings.isPopArt {
            Button(L10n.text("登录并加入")) { showLoginSheet = true }
                .buttonStyle(PopArtButtonStyle(fill: PopArt.vermilion, foreground: PopArt.cardWhite, size: 12))
                .disabled(leaderboard.signingIn)
        } else if settings.isHUD {
            Button(L10n.text("登录并加入")) { showLoginSheet = true }
                .buttonStyle(HUDButtonStyle(size: 11))
                .disabled(leaderboard.signingIn)
        } else if settings.isLED {
            Button(L10n.text("登录并加入")) { showLoginSheet = true }
                .buttonStyle(LEDGhostButtonStyle(size: 11, prominent: true))
                .disabled(leaderboard.signingIn)
        } else {
            Button(L10n.text("登录并加入")) { showLoginSheet = true }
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
                    accent: memberAccent,
                    border: cardLineColor
                )
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(profile?.nickname ?? L10n.text("已登录"))
                            .font(sectionFont)
                            .foregroundStyle(primary)
                            .lineLimit(1)
                        if let displayId = profile?.displayId, !displayId.isEmpty {
                            Text(profile?.isMember == true ? displayId : "ID \(displayId)")
                                .font(.system(size: 10.5, weight: .semibold, design: settings.isGameBoy || settings.isWalkman ? .monospaced : .default))
                                .monospacedDigit()
                                .foregroundStyle(profile?.isMember == true ? memberAccent : muted)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    RoundedRectangle(cornerRadius: badgeRadius)
                                        .fill(profile?.isMember == true ? memberAccent.opacity(0.11) : Color.clear)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: badgeRadius)
                                        .strokeBorder(profile?.isMember == true ? memberAccent.opacity(settings.isGameBoy || settings.isPopArt ? 0.85 : 0.5) : cardLineColor, lineWidth: settings.isGameBoy ? 1.5 : 1)
                                )
                        }
                    }
                    HStack(spacing: 6) {
                        Text(L10n.text("已登录 · 每日汇总自动同步"))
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
                Button(L10n.text("编辑资料")) { showProfileEditor = true }
                    .modifier(PrismSecondaryAction())
            }

            HStack(spacing: 10) {
                standing(L10n.text("Token 消耗榜名次") + " · " + leaderboard.period.label, leaderboard.me?.tokens, metric: .tokens)
                standing(L10n.text("预估消费榜名次") + " · " + leaderboard.period.label, leaderboard.me?.cost, metric: .cost)
            }

            Rectangle().fill(cardLineColor).frame(height: settings.isGameBoy ? 2 : 1)

            HStack(spacing: 12) {
                Toggle(isOn: Binding(
                    get: { leaderboard.profile?.publicProfile ?? true },
                    set: { value in Task { await leaderboard.setPublicProfile(value) } }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.text("公开展示头像、昵称与 ID")).font(bodyFont).foregroundStyle(primary)
                        Text((leaderboard.profile?.publicProfile ?? true)
                             ? L10n.text("默认公开 · 榜单展示头像与昵称")
                             : L10n.text("已开启隐私保护 · 他人看到：") + RankingProfile.masked(profile?.nickname ?? ""))
                            .font(captionFont).foregroundStyle(faint)
                    }
                }
                .toggleStyle(PrismSecondaryToggleStyle(isSwitch: true, expand: false))
                Spacer(minLength: 8)
                Button(L10n.text("隐私与退出")) { showPrivacySheet = true }
                    .modifier(PrismSecondaryAction())
            }
        }
    }

    private func standing(
        _ title: String,
        _ value: RankingStanding?,
        metric: RankingMetric
    ) -> some View {
        let standingAccent = metric == .cost && settings.isPopArt ? PopArt.cobalt : accent
        let pendingVal: Int64? = {
            guard value?.rank == nil, let pending = leaderboard.pendingDaySnapshotAggregate else { return nil }
            let raw = metric == .tokens ? pending.totalTokens : pending.estimatedCostMicroUSD
            return raw > 0 ? raw : nil
        }()
        let displayValue = value?.rank == nil ? (pendingVal ?? value?.value ?? 0) : (value?.value ?? 0)
        return VStack(alignment: .leading, spacing: 5) {
            Text(title).font(captionFont).foregroundStyle(muted)
            HStack(alignment: .firstTextBaseline) {
                Text(value?.rank.map { String(format: "#%02d", $0) }
                     ?? (pendingVal != nil ? L10n.text("已同步 · 待下轮刷新") : L10n.text("暂未上榜")))
                    .font(pendingVal != nil && value?.rank == nil ? .system(size: 14, weight: .semibold) : rankHeadlineFont)
                    .monospacedDigit()
                    .foregroundStyle(value?.rank == nil ? (pendingVal != nil ? standingAccent : muted) : standingAccent)
                Spacer()
                Text(format(displayValue, metric: metric))
                    .font(valueHeadlineFont)
                    .monospacedDigit()
                    .foregroundStyle(primary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(subCardFill)
        .overlay(
            RoundedRectangle(cornerRadius: subCardRadius)
                .strokeBorder(subCardStroke, lineWidth: subCardStrokeWidth)
        )
        .clipShape(RoundedRectangle(cornerRadius: subCardRadius))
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
                                .font(periodFont(active: active))
                                .foregroundStyle(periodForeground(active: active))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: controlRadius)
                                        .fill(periodFill(active: active))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: controlRadius)
                                        .strokeBorder(periodStroke(active: active), lineWidth: settings.isGameBoy || settings.isPopArt ? 1.4 : 1)
                                )
                        }
                    }
                }
                .padding(.horizontal, 15)
                .padding(.vertical, 12)

                Rectangle().fill(cardLineColor).frame(height: settings.isGameBoy ? 2 : 1)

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
                .font(captionFont)
                .foregroundStyle(faint)
                .padding(.horizontal, 15)
                .padding(.vertical, 8)
                .background(tableHeaderFill)

                Rectangle().fill(cardLineColor.opacity(0.75)).frame(height: 1)

                if leaderboard.loading {
                    stateView(L10n.text("正在读取榜单…"), progress: true)
                } else if let error = leaderboard.rankingError {
                    rankingErrorView(error)
                } else if let entries = leaderboard.ranking?.entries, !entries.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(entries) { entry in
                            rankingRow(entry)
                            if entry.id != entries.last?.id {
                                Rectangle().fill(cardLineColor.opacity(0.65)).frame(height: 1)
                            }
                        }
                    }
                    if let meEntry = leaderboard.ranking?.meEntry {
                        VStack(alignment: .leading, spacing: 0) {
                            Rectangle().fill(accent.opacity(0.45)).frame(height: 1)
                            Text(L10n.text("我的当前位置"))
                                .font(captionFont)
                                .foregroundStyle(accent)
                                .padding(.horizontal, 15)
                                .padding(.top, 8)
                            rankingRow(meEntry)
                        }
                        .background(rowHighlightFill(isMe: true, isTop3: false))
                    }
                } else {
                    stateView(L10n.text("当前周期暂无上榜数据，登录即可成为第 1 位"), progress: false)
                }

                Rectangle().fill(cardLineColor).frame(height: settings.isGameBoy ? 2 : 1)

                HStack {
                    if let updated = leaderboard.snapshotUpdatedAt {
                        Text(L10n.text("每 \(leaderboard.refreshIntervalMinutes) 分钟更新 · 更新于 \(updated.formatted(date: .omitted, time: .shortened))"))
                            .monospacedDigit()
                    } else {
                        Text(leaderboard.metric == .cost
                             ? L10n.text("费用为按公开模型价格计算的 API 等价预估，不代表订阅实际扣款。")
                             : L10n.text("榜单每 15 分钟自动更新 · 仅上报每日总量"))
                    }
                    Spacer()
                    Text(L10n.text("价格表 ") + PricingTable.snapshotVersion)
                        .monospacedDigit()
                }
                .font(captionFont)
                .foregroundStyle(faint)
                .padding(.horizontal, 15)
                .padding(.vertical, 10)
                .background(tableHeaderFill)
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
                .font(rowRankFont)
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
                accent: memberAccent,
                border: cardLineColor
            )

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(entry.name)
                        .font(.system(size: 13, weight: isTop3 || entry.isMe ? .semibold : .medium, design: settings.isGameBoy ? .monospaced : .default))
                        .foregroundStyle(primary)
                        .lineLimit(1)
                    if entry.isMe {
                        Text(L10n.text("你"))
                            .font(.system(size: 10, weight: .bold, design: settings.isGameBoy || settings.isWalkman ? .monospaced : .default))
                            .foregroundStyle(onAccentForeground)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(RoundedRectangle(cornerRadius: badgeRadius).fill(accent))
                    }
                    if entry.isMember {
                        Text("ZOPC")
                            .font(.system(size: 10, weight: .semibold, design: settings.isGameBoy || settings.isWalkman ? .monospaced : .default))
                            .foregroundStyle(memberAccent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(RoundedRectangle(cornerRadius: badgeRadius).fill(memberAccent.opacity(0.08)))
                            .overlay(RoundedRectangle(cornerRadius: badgeRadius).strokeBorder(memberAccent.opacity(settings.isGameBoy || settings.isPopArt ? 0.8 : 0.45)))
                    }
                    if entry.isMe && entry.isMasked {
                        Text(L10n.text("（对外打码）"))
                            .font(captionFont)
                            .foregroundStyle(faint)
                    }
                }
                if let displayId = entry.displayId, !displayId.isEmpty {
                    Text(displayId)
                        .font(captionFont)
                        .monospacedDigit()
                        .foregroundStyle(faint)
                        .lineLimit(1)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(primaryVal)
                    .font(rowValueFont)
                    .monospacedDigit()
                    .foregroundStyle(entry.rank == 1 || entry.isMe ? accent : primary)
                if !secondaryVal.isEmpty {
                    Text(secondaryVal)
                        .font(captionFont)
                        .monospacedDigit()
                        .foregroundStyle(faint)
                }
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 10)
        .background(rowHighlightFill(isMe: entry.isMe, isTop3: isTop3))
        .overlay(alignment: .leading) {
            if entry.isMe {
                Rectangle().fill(accent).frame(width: settings.isGameBoy || settings.isPopArt ? 3 : 2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("第 \(entry.rank) 名，\(entry.name)，\(primaryVal)"))
    }

    private func stateView(_ text: String, progress: Bool) -> some View {
        VStack(spacing: 10) {
            if progress {
                ProgressView().controlSize(.small)
            } else {
                ThemeRankingIcon(theme: settings.theme, size: 36)
            }
            Text(text).font(bodyFont).foregroundStyle(muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
    }

    private func rankingErrorView(_ text: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 20, weight: .light))
                .foregroundStyle(faint)
            Text(text).font(bodyFont).foregroundStyle(muted)
            Button(L10n.text("重新加载")) { Task { await leaderboard.load() } }
                .modifier(PrismSecondaryAction())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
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
        .overlay(RoundedRectangle(cornerRadius: subCardRadius).stroke(warning.opacity(0.35), lineWidth: subCardStrokeWidth))
        .clipShape(RoundedRectangle(cornerRadius: subCardRadius))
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

    private var accent: Color {
        switch settings.theme {
        case .prism: return Prism.mint
        case .klein: return Klein.ice
        case .gameboy: return GameBoy.lcdInk
        case .walkman: return Walkman.orange
        case .popart: return PopArt.vermilion
        case .led: return LED.amber
        case .hud: return HUD.cyan
        case .classic: return .accentColor
        }
    }

    /// ZOPC 成员身份副强调色（波普用群青蓝与朱红双色印刷节奏，随身听用荧光青，8-bit 严格单色墨绿）
    private var memberAccent: Color {
        switch settings.theme {
        case .popart: return PopArt.cobalt
        case .walkman: return Walkman.tealLCD
        default: return accent
        }
    }

    private var onAccentForeground: Color {
        switch settings.theme {
        case .prism: return Prism.bg
        case .gameboy: return GameBoy.lcdLightest
        case .walkman, .led, .hud: return .black
        case .popart: return PopArt.cardWhite
        case .klein, .classic: return .white
        }
    }

    private var badgeRadius: CGFloat {
        settings.isGameBoy ? 0 : 4
    }

    private var controlRadius: CGFloat {
        switch settings.theme {
        case .gameboy: return 0
        case .klein: return Klein.controlRadius
        case .popart: return 7
        case .walkman: return 7
        default: return Prism.controlRadius
        }
    }

    private var subCardRadius: CGFloat {
        switch settings.theme {
        case .gameboy: return 0
        case .prism: return Prism.radius
        case .klein: return 10
        case .walkman: return 10
        case .popart: return 8
        default: return 8
        }
    }

    private var subCardStrokeWidth: CGFloat {
        switch settings.theme {
        case .gameboy: return 1.8
        case .popart: return 1.3
        default: return 1
        }
    }

    private var cardLineColor: Color {
        switch settings.theme {
        case .prism: return Prism.line
        case .klein: return Klein.line
        case .gameboy: return GameBoy.lcdInk.opacity(0.65)
        case .walkman: return Color.white.opacity(0.16)
        case .popart: return PopArt.ink.opacity(0.22)
        case .hud: return HUD.cyan.opacity(0.25)
        case .led: return LED.amber.opacity(0.25)
        case .classic: return Color.primary.opacity(0.14)
        }
    }

    private var subCardFill: Color {
        switch settings.theme {
        case .prism: return Prism.panelHi
        case .klein: return Klein.glassFill
        case .gameboy: return GameBoy.lcdLight.opacity(0.65)
        case .walkman: return Color.black.opacity(0.28)
        case .popart: return PopArt.paper
        case .hud: return HUD.panel
        case .led: return Color.white.opacity(0.04)
        case .classic: return accent.opacity(0.06)
        }
    }

    private var subCardStroke: Color {
        switch settings.theme {
        case .prism: return Prism.line
        case .klein: return Klein.line
        case .gameboy: return GameBoy.lcdInk
        case .walkman: return Color.white.opacity(0.18)
        case .popart: return PopArt.ink.opacity(0.75)
        case .hud: return HUD.cyan.opacity(0.35)
        case .led: return LED.amber.opacity(0.30)
        case .classic: return accent.opacity(0.18)
        }
    }

    private var tableHeaderFill: Color {
        switch settings.theme {
        case .gameboy: return GameBoy.lcdLight.opacity(0.75)
        case .walkman: return Color.black.opacity(0.24)
        case .popart: return PopArt.paper.opacity(0.85)
        case .klein: return Color.black.opacity(0.18)
        default: return baseBackground.opacity(0.7)
        }
    }

    private func rowHighlightFill(isMe: Bool, isTop3: Bool) -> Color {
        if isMe {
            switch settings.theme {
            case .gameboy: return GameBoy.lcdLight.opacity(0.85)
            case .popart: return PopArt.vermilion.opacity(0.08)
            case .walkman: return Walkman.orange.opacity(0.12)
            case .klein: return Klein.klein.opacity(0.22)
            default: return accent.opacity(0.08)
            }
        }
        return isTop3 && settings.isPrism ? Prism.panelHi.opacity(0.45) : Color.clear
    }

    private func periodFont(active: Bool) -> Font {
        switch settings.theme {
        case .gameboy: return GameBoy.pixelFont(10.5, .bold)
        case .walkman: return .system(size: 11, weight: active ? .bold : .medium, design: .monospaced)
        case .popart: return .system(size: 11, weight: active ? .bold : .medium)
        case .hud: return HUD.mono(10.5, active ? .bold : .medium)
        case .led: return LED.display(10.5, active ? .bold : .medium)
        default: return .system(size: 11, weight: active ? .semibold : .medium)
        }
    }

    private func periodForeground(active: Bool) -> Color {
        if !active { return muted }
        switch settings.theme {
        case .gameboy: return GameBoy.lcdLightest
        case .walkman: return .black
        case .popart: return PopArt.cardWhite
        case .klein: return Klein.text
        case .led: return LED.bg
        default: return accent
        }
    }

    private func periodFill(active: Bool) -> Color {
        if !active {
            return settings.isGameBoy ? GameBoy.lcdLightest : (settings.isPopArt ? PopArt.cardWhite : Color.clear)
        }
        switch settings.theme {
        case .gameboy: return GameBoy.lcdInk
        case .walkman: return Walkman.orange
        case .popart: return PopArt.vermilion
        case .klein: return Klein.kleinBright
        case .led: return LED.amber
        case .prism: return Prism.panelHi
        default: return accent.opacity(0.12)
        }
    }

    private func periodStroke(active: Bool) -> Color {
        switch settings.theme {
        case .gameboy: return GameBoy.lcdInk
        case .popart: return active ? PopArt.ink : PopArt.ink.opacity(0.35)
        case .walkman: return active ? Color.white.opacity(0.35) : Color.white.opacity(0.14)
        case .klein: return active ? Klein.iceLight.opacity(0.55) : Color.clear
        case .prism: return active ? accent.opacity(0.55) : Prism.line
        default: return active ? accent.opacity(0.55) : Color.clear
        }
    }

    private var rankHeadlineFont: Font {
        switch settings.theme {
        case .gameboy: return GameBoy.pixelFont(22, .black)
        case .walkman: return .system(size: 22, weight: .bold, design: .monospaced)
        case .popart: return .system(size: 24, weight: .black, design: .serif)
        case .led: return LED.display(22, .bold)
        case .hud: return HUD.mono(21, .bold)
        default: return .system(size: 22, weight: .bold)
        }
    }

    private var valueHeadlineFont: Font {
        switch settings.theme {
        case .gameboy: return GameBoy.pixelFont(13, .bold)
        case .walkman: return .system(size: 13.5, weight: .bold, design: .monospaced)
        case .popart: return .system(size: 15, weight: .black, design: .serif)
        default: return .system(size: 13, weight: .semibold)
        }
    }

    private var rowRankFont: Font {
        switch settings.theme {
        case .gameboy: return GameBoy.pixelFont(12.5, .black)
        case .walkman: return .system(size: 13, weight: .bold, design: .monospaced)
        case .popart: return .system(size: 14, weight: .black, design: .serif)
        default: return .system(size: 13, weight: .bold)
        }
    }

    private var rowValueFont: Font {
        switch settings.theme {
        case .gameboy: return GameBoy.pixelFont(12.5, .bold)
        case .walkman: return .system(size: 13, weight: .bold, design: .monospaced)
        case .popart: return .system(size: 14, weight: .black, design: .serif)
        default: return .system(size: 13, weight: .bold)
        }
    }
    private var success: Color {
        switch settings.theme {
        case .klein: return Klein.good
        case .gameboy: return GameBoy.lcdInk
        case .walkman: return Walkman.tealLCD
        case .popart: return PopArt.turquoise
        case .led: return LED.green
        case .hud, .prism: return HUD.green
        case .classic: return .green
        }
    }
    private var danger: Color {
        switch settings.theme {
        case .klein: return Klein.danger
        case .gameboy: return GameBoy.batteryRed
        case .walkman: return Walkman.orange
        case .popart: return PopArt.magenta
        case .led: return LED.red
        case .hud, .prism: return HUD.red
        case .classic: return .red
        }
    }
    private var warning: Color {
        switch settings.theme {
        case .klein: return Klein.warn
        case .gameboy: return GameBoy.lcdDark
        case .walkman: return Walkman.orangeSoft
        case .popart: return PopArt.tangerine
        case .led: return LED.amber
        case .hud, .prism: return HUD.amber
        case .classic: return .orange
        }
    }
    private var primary: Color {
        switch settings.theme {
        case .prism: return Prism.silver
        case .klein: return Klein.text
        case .gameboy: return GameBoy.lcdInk
        case .walkman: return Walkman.chrome
        case .popart: return PopArt.ink
        case .led: return LED.text
        case .hud: return HUD.text
        case .classic: return .primary
        }
    }
    private var muted: Color {
        switch settings.theme {
        case .prism: return Prism.secondary
        case .klein: return Klein.secondary
        case .gameboy: return GameBoy.lcdDark
        case .walkman: return Walkman.secondary
        case .popart: return PopArt.muted
        case .led: return LED.dim
        case .hud: return HUD.dim
        case .classic: return .secondary
        }
    }
    private var faint: Color {
        switch settings.theme {
        case .prism: return Prism.faint
        case .klein: return Klein.muted
        case .gameboy: return GameBoy.lcdDark.opacity(0.75)
        case .walkman: return Walkman.secondary.opacity(0.7)
        case .popart: return PopArt.muted.opacity(0.75)
        case .led: return LED.faint
        case .hud: return HUD.faint
        case .classic: return .secondary.opacity(0.75)
        }
    }
    private var baseBackground: Color {
        switch settings.theme {
        case .prism: return Prism.bg
        case .klein: return Klein.bgTop
        case .gameboy: return GameBoy.lcdLightest
        case .walkman: return Walkman.bg
        case .popart: return PopArt.paper
        case .led: return LED.bg
        case .hud: return HUD.bg
        case .classic: return Color(nsColor: .windowBackgroundColor)
        }
    }
    private var sheetBackground: Color {
        switch settings.theme {
        case .prism: return Prism.panel
        case .klein: return Klein.bgTop
        case .gameboy: return GameBoy.lcdLightest
        case .walkman: return Walkman.bg
        case .popart: return PopArt.cardWhite
        case .led: return LED.bg
        case .hud: return HUD.bg
        case .classic: return Color(nsColor: .windowBackgroundColor)
        }
    }
    private var titleFont: Font {
        switch settings.theme {
        case .prism, .klein: return Prism.label(18, .bold)
        case .gameboy: return GameBoy.pixelFont(16, .black)
        case .walkman: return .system(size: 17, weight: .bold, design: .monospaced)
        case .popart: return .system(size: 19, weight: .black, design: .serif)
        case .led: return LED.display(18, .bold)
        case .hud: return HUD.mono(17, .bold)
        case .classic: return .title2.bold()
        }
    }
    private var sectionFont: Font {
        switch settings.theme {
        case .prism, .klein: return Prism.label(13, .semibold)
        case .gameboy: return GameBoy.pixelFont(13, .bold)
        case .walkman: return .system(size: 13.5, weight: .bold, design: .monospaced)
        case .popart: return .system(size: 14.5, weight: .bold)
        case .led: return LED.display(13, .bold)
        case .hud: return HUD.mono(12, .bold)
        case .classic: return .headline
        }
    }
    private var bodyFont: Font {
        switch settings.theme {
        case .prism, .klein: return Prism.label(12)
        case .gameboy: return GameBoy.pixelFont(11, .bold)
        case .walkman: return .system(size: 12, design: .monospaced)
        case .popart: return .system(size: 12.5, weight: .medium)
        case .led: return LED.display(11, .medium)
        case .hud: return HUD.mono(10)
        case .classic: return .body
        }
    }
    private var captionFont: Font {
        switch settings.theme {
        case .prism, .klein: return Prism.label(11)
        case .gameboy: return GameBoy.pixelFont(9.5, .medium)
        case .walkman: return .system(size: 10.5, design: .monospaced)
        case .popart: return .system(size: 11, weight: .medium)
        case .led: return LED.mono(9)
        case .hud: return HUD.mono(8.5)
        case .classic: return .caption
        }
    }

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
        else if settings.isKlein {
            KleinBackdrop()
        } else if settings.isGameBoy {
            GameBoyBackdrop()
        } else if settings.isWalkman {
            WalkmanBackdrop()
        } else if settings.isPopArt {
            PopArtBackdrop()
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
    let sheetBackground: Color
    let inputBackground: Color
    let lineColor: Color
    let controlRadius: CGFloat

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
                    Text(L10n.text("登录账号"))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(primary)
                    Text(L10n.text("手机号验证码登录，加入消耗排行"))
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
                    .background(Color.red.opacity(0.10), in: RoundedRectangle(cornerRadius: controlRadius))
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
                        .background(inputBackground, in: RoundedRectangle(cornerRadius: controlRadius))
                        .overlay(RoundedRectangle(cornerRadius: controlRadius).strokeBorder(lineColor))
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
                                .background(inputBackground, in: RoundedRectangle(cornerRadius: controlRadius))
                                .overlay(RoundedRectangle(cornerRadius: controlRadius).strokeBorder(lineColor))

                            Button(countdown > 0 ? "\(countdown)s" : L10n.text("获取验证码")) {
                                sendCode()
                            }
                            .modifier(PrismSecondaryAction())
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
                    .modifier(PrismSecondaryAction(prominent: true))
                    .disabled(leaderboard.signingIn || phone.filter(\.isNumber).count < 11 || otpCode.trimmingCharacters(in: .whitespaces).count < 4)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("• " + L10n.text("未注册手机号验证后将自动创建账号"))
                        Text("• " + L10n.text("排行榜默认公开展示资料，可随时在 App 内切换隐私打码"))
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(faint)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(inputBackground, in: RoundedRectangle(cornerRadius: controlRadius))
                    .overlay(RoundedRectangle(cornerRadius: controlRadius).strokeBorder(lineColor.opacity(0.6)))

                    HStack {
                        Spacer()
                        Button(L10n.text("使用访问码登录")) {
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
                        Text(L10n.text("访问码")).font(.system(size: 11, weight: .medium)).foregroundStyle(muted)
                        TextField(L10n.text("请输入访问码"), text: $specialCode)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .foregroundStyle(primary)
                            .padding(.horizontal, 10)
                            .frame(height: 32)
                            .background(inputBackground, in: RoundedRectangle(cornerRadius: controlRadius))
                            .overlay(RoundedRectangle(cornerRadius: controlRadius).strokeBorder(lineColor))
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
                    .modifier(PrismSecondaryAction(prominent: true))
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
        .background(sheetBackground)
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
    let memberAccent: Color
    let primary: Color
    let muted: Color
    let faint: Color
    let sheetBackground: Color
    let inputBackground: Color
    let lineColor: Color
    let controlRadius: CGFloat
    let cardRadius: CGFloat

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
                    Text(L10n.text("修改后的昵称与头像将实时同步到排行榜"))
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
                    .background((isError ? Color.red : accent).opacity(0.10), in: RoundedRectangle(cornerRadius: controlRadius))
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
                    accent: memberAccent,
                    border: lineColor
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
                            .background(inputBackground, in: RoundedRectangle(cornerRadius: controlRadius))
                            .overlay(RoundedRectangle(cornerRadius: controlRadius).strokeBorder(lineColor))

                        Button(L10n.text("保存昵称")) { saveNickname() }
                            .modifier(PrismSecondaryAction(prominent: true))
                            .disabled(leaderboard.savingProfile || nicknameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }

            Rectangle().fill(lineColor).frame(height: 1)

            // 16 款内置像素符号头像选择器
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L10n.text("内置像素头像（16 款）"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(primary)
                    Spacer()
                    Button { pickAndUploadImage() } label: {
                        Label(L10n.text("上传本地图片"), systemImage: "photo.badge.plus")
                    }
                    .modifier(PrismSecondaryAction())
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
                                            Circle().strokeBorder(selected ? accent : lineColor, lineWidth: selected ? 2 : 1)
                                        )
                                    Text(spec.label)
                                        .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                        .foregroundStyle(selected ? accent : muted)
                                        .lineLimit(1)
                                }
                                .padding(.vertical, 6)
                                .frame(maxWidth: .infinity)
                                .background(
                                    RoundedRectangle(cornerRadius: cardRadius)
                                        .fill(selected ? accent.opacity(0.10) : inputBackground)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: cardRadius)
                                        .strokeBorder(selected ? accent.opacity(0.7) : lineColor.opacity(0.65))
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
                    Text(L10n.text("正在保存…")).font(.system(size: 11)).foregroundStyle(muted)
                } else {
                    Text(L10n.text("上传图片会自动居中裁切为 512×512 PNG")).font(.system(size: 11)).foregroundStyle(faint)
                }
                Spacer()
                Button(L10n.text("完成")) { dismiss() }
                    .modifier(PrismSecondaryAction())
            }
        }
        .padding(20)
        .frame(width: 440)
        .background(sheetBackground)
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
                statusMessage = L10n.text("昵称已更新")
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
                statusMessage = L10n.text("头像已更新")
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
                statusMessage = L10n.text("自定义头像已上传")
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
    let memberAccent: Color
    let primary: Color
    let muted: Color
    let faint: Color
    let danger: Color
    let sheetBackground: Color
    let cardBackground: Color
    let lineColor: Color
    let controlRadius: CGFloat
    let cardRadius: CGFloat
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
            .background(cardBackground, in: RoundedRectangle(cornerRadius: cardRadius))
            .overlay(RoundedRectangle(cornerRadius: cardRadius).strokeBorder(lineColor))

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
                        accent: memberAccent,
                        border: lineColor
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isPublic ? (profile?.nickname ?? "") : RankingProfile.masked(profile?.nickname ?? ""))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(primary)
                        Text(isPublic
                             ? (profile?.displayId ?? "")
                             : L10n.text("已隐藏 ID"))
                            .font(.system(size: 11))
                            .monospacedDigit()
                            .foregroundStyle(faint)
                    }
                    Spacer()
                }
            }
            .padding(12)
            .background(cardBackground, in: RoundedRectangle(cornerRadius: controlRadius))
            .overlay(RoundedRectangle(cornerRadius: controlRadius).strokeBorder(lineColor))

            Rectangle().fill(lineColor).frame(height: 1)

            HStack {
                Button(L10n.text("退出并删除榜单数据"), role: .destructive) {
                    onRequestLeave()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(danger)
                Spacer()
                Button(L10n.text("完成")) { dismiss() }
                    .modifier(PrismSecondaryAction(prominent: true))
            }
        }
        .padding(20)
        .frame(width: 400)
        .background(sheetBackground)
    }
}
