import SwiftUI
import Charts

/// 经典主题·系统页签:监控(CPU/内存/网络/磁盘/传感器/电池/进程)+ 清理优化。
/// (Sparkline 与 HUD 主题共享,定义在 SystemPanelView.swift)
struct ClassicSystemPanelView: View {
    @EnvironmentObject var system: SystemMonitor
    @EnvironmentObject var cleanup: CleanupStore
    @EnvironmentObject var actions: ProcessActionStore
    @ObservedObject private var settings = DisplaySettings.shared
    @Environment(\.openWindow) private var openWindow
    @State private var procToKill: TopProcess?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            cpuSection
            memorySection
            ratesSection
            diskSpaceSection
            sensorSection
            batterySection
            processSection
            if let message = actions.message {
                Text(message).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }

            Divider().padding(.vertical, 2)
            junkSection
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .onAppear {
            if !cleanup.hasScanned && !cleanup.scanning { cleanup.scan() }
        }
        .alert(L10n.text("结束进程"), isPresented: Binding(
            get: { procToKill != nil },
            set: { if !$0 { procToKill = nil } })
        ) {
            Button(L10n.text("取消"), role: .cancel) { procToKill = nil }
            Button(L10n.text("结束"), role: .destructive) {
                if let p = procToKill { actions.terminate(p, system: system) }
                procToKill = nil
            }
        } message: {
            if let p = procToKill {
                Text(L10n.text("将请求「\(p.name)」退出。请先保存工作；后台进程可能立即结束，不能保证自动保存。"))
            }
        }
    }

    // MARK: CPU

    private var cpuSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                sectionTitle("CPU", icon: "cpu")
                Spacer()
                if let t = system.sensors.cpuTemp {
                    Text(String(format: "%.0f°C", t))
                        .font(.caption)
                        .foregroundStyle(t > 85 ? dangerColor : .secondary)
                }
                Text(String(format: "%.1f%%", system.cpu.totalUsage * 100))
                    .font(.system(.body, design: AppLanguage.monospacedDesign).weight(.semibold))
            }
            Sparkline(values: system.cpuHistory, color: primaryAccent)
                .frame(height: 36)
            HStack(spacing: 12) {
                legend(L10n.text("系统"), String(format: "%.1f%%", system.cpu.systemUsage * 100), dangerColor)
                legend(L10n.text("用户"), String(format: "%.1f%%", system.cpu.userUsage * 100), primaryAccent)
                Spacer()
            }
        }
    }

    // MARK: 内存(含管理入口)

    private var memorySection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                sectionTitle(L10n.text("内存"), icon: "memorychip")
                Spacer()
                Text("\(ByteFormat.memory(system.memory.used)) / \(ByteFormat.memory(system.memory.total))")
                    .font(.system(.body, design: AppLanguage.monospacedDesign).weight(.semibold))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3).fill(.quaternary)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(memColor)
                        .frame(width: max(4, geo.size.width * system.memory.usageRatio))
                }
            }
            .frame(height: 6)
            HStack(spacing: 12) {
                legend(L10n.text("系统保留"), ByteFormat.memory(system.memory.wired), warnColor)
                legend(L10n.text("已压缩"), ByteFormat.memory(system.memory.compressed), secondaryAccent)
                Spacer()
                Button(L10n.text("管理内存")) {
                    cleanup.page = .memory
                    AppWindowRouter.open("maintenance")
                }
                .controlSize(.mini)
            }
        }
    }

    private var primaryAccent: Color {
        switch settings.theme {
        case .gameboy: return GameBoy.lcdInk
        case .walkman: return Walkman.orange
        case .popart: return PopArt.cobalt
        case .klein: return Klein.ice
        default: return .blue
        }
    }

    private var secondaryAccent: Color {
        switch settings.theme {
        case .gameboy: return GameBoy.lcdDark
        case .walkman: return Walkman.tealLCD
        case .popart: return PopArt.ochre
        case .klein: return Klein.periwinkle
        default: return .purple
        }
    }

    private var goodColor: Color {
        switch settings.theme {
        case .gameboy: return GameBoy.lcdInk
        case .walkman: return Walkman.tealLCD
        case .popart: return PopArt.cobalt
        case .klein: return Klein.good
        default: return .green
        }
    }

    private var warnColor: Color {
        switch settings.theme {
        case .gameboy: return GameBoy.lcdDark
        case .walkman: return Walkman.orangeSoft
        case .popart: return PopArt.ochre
        case .klein: return Klein.warn
        default: return .orange
        }
    }

    private var dangerColor: Color {
        switch settings.theme {
        case .gameboy: return GameBoy.lcdInk
        case .walkman: return Walkman.orange
        case .popart: return PopArt.vermilion
        case .klein: return Klein.danger
        default: return .red
        }
    }

    private var memColor: Color {
        let r = system.memory.usageRatio
        return r > 0.9 ? dangerColor : (r > 0.75 ? warnColor : goodColor)
    }

    // MARK: 网络 + 磁盘速率

    private var ratesSection: some View {
        HStack(spacing: 0) {
            rateCell(icon: "network", title: L10n.text("网络"),
                     l1: "↓ \(ByteFormat.string(system.network.rxPerSec))/s",
                     l2: "↑ \(ByteFormat.string(system.network.txPerSec))/s")
            Divider().frame(height: 28)
            rateCell(icon: "internaldrive", title: L10n.text("磁盘"),
                     l1: L10n.text("读 \(ByteFormat.string(system.disk.readPerSec))/s"),
                     l2: L10n.text("写 \(ByteFormat.string(system.disk.writePerSec))/s"))
        }
    }

    private func rateCell(icon: String, title: String, l1: String, l2: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).foregroundStyle(.secondary).frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(l1).font(.system(.caption, design: AppLanguage.monospacedDesign))
                Text(l2).font(.system(.caption, design: AppLanguage.monospacedDesign)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }

    // MARK: 磁盘容量

    private var diskSpaceSection: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                sectionTitle(L10n.text("磁盘空间"), icon: "externaldrive")
                Spacer()
                Text(L10n.text("可用 \(ByteFormat.memory(system.diskSpace.free)) / \(ByteFormat.memory(system.diskSpace.total))"))
                    .font(.caption2).foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3).fill(.quaternary)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(system.diskSpace.usedRatio > 0.9 ? dangerColor : primaryAccent)
                        .frame(width: max(4, geo.size.width * system.diskSpace.usedRatio))
                }
            }
            .frame(height: 6)
        }
    }

    // MARK: 传感器

    @ViewBuilder
    private var sensorSection: some View {
        if system.sensors.gpuTemp != nil || !system.sensors.fans.isEmpty {
            FlowLayout(spacing: 10, lineSpacing: 5) {
                if let g = system.sensors.gpuTemp {
                    legend("GPU", String(format: "%.0f°C", g), secondaryAccent)
                }
                ForEach(system.sensors.fans) { fan in
                    legend(L10n.text("风扇\(fan.index + 1)"), String(format: "%.0f rpm", fan.currentRPM), settings.isGameBoy ? GameBoy.lcdDark : .gray)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: 电池

    @ViewBuilder
    private var batterySection: some View {
        if system.battery.present {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    sectionTitle(L10n.text("电池"), icon: batteryIcon)
                    Spacer()
                    if let p = system.battery.currentPercent {
                        Text("\(p)%")
                            .font(.system(.caption, design: AppLanguage.monospacedDesign).weight(.semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                if system.battery.healthPercent != nil || system.battery.cycleCount != nil || system.battery.temperatureC != nil {
                    FlowLayout(spacing: 12, lineSpacing: 5) {
                        if let h = system.battery.healthPercent {
                            legend(L10n.text("健康"), "\(h)%", h >= 80 ? goodColor : warnColor)
                        }
                        if let c = system.battery.cycleCount {
                            legend(L10n.text("循环"), "\(c)", .secondary)
                        }
                        if let t = system.battery.temperatureC {
                            legend(L10n.text("温度"), String(format: "%.0f°C", t), .secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var batteryIcon: String {
        if system.battery.charging { return "battery.100.bolt" }
        return system.battery.externalPower ? "powerplug" : "battery.100"
    }

    // MARK: 进程(含结束)

    private var processSection: some View {
        VStack(alignment: .leading, spacing: 3) {
            sectionTitle(L10n.text("占用最高"), icon: "list.number")
            ForEach(system.topProcesses) { p in
                HStack(spacing: 6) {
                    Text(p.name).font(.caption).lineLimit(1)
                    Spacer()
                    Text(ByteFormat.memory(p.memoryBytes))
                        .font(.system(.caption2, design: AppLanguage.monospacedDesign))
                        .foregroundStyle(.tertiary)
                        .frame(width: 62, alignment: .trailing)
                    Text(String(format: "%.1f%%", p.cpuPercent))
                        .font(.system(.caption, design: AppLanguage.monospacedDesign))
                        .foregroundStyle(.secondary)
                        .frame(width: 48, alignment: .trailing)
                    Button {
                        procToKill = p
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .help(L10n.text("请求退出该进程，请先保存工作"))
                    .disabled(actions.pendingPID != nil || ProcessKiller.isProtected(pid: p.pid, name: p.name))
                }
            }
        }
    }

    // MARK: 垃圾清理

    private var junkSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                sectionTitle(L10n.text("垃圾清理"), icon: "trash")
                Spacer()
                if cleanup.scanning {
                    HStack(spacing: 4) {
                        ProgressView().controlSize(.mini)
                        Text(cleanup.scanStatus).font(.caption2).foregroundStyle(.secondary)
                    }
                } else {
                    Button(L10n.text("重新扫描")) { cleanup.scan() }
                        .controlSize(.mini)
                        .disabled(cleanup.cleaning)
                }
            }

            CleanupStatusView()
            ForEach(cleanup.results) { result in
                Button {
                    cleanup.toggle(result.category)
                } label: {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: cleanup.selected.contains(result.category)
                              ? "checkmark.square.fill" : "square")
                            .foregroundStyle(cleanup.selected.contains(result.category) ? primaryAccent : .secondary)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack {
                                Text(result.category.title).font(.caption.weight(.medium))
                                Spacer()
                                Text(result.sizeLabel)
                                    .font(.system(.caption2, design: AppLanguage.monospacedDesign))
                                    .foregroundStyle(.secondary)
                            }
                            Text(result.category.subtitle)
                                .font(.caption2).foregroundStyle(.tertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            HStack {
                if let r = cleanup.lastReport {
                    Text(r.summary)
                        .font(.caption2).foregroundStyle(goodColor)
                } else {
                    Text(cleanup.selectionSummary)
                        .font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    cleanup.page = .cleanup
                    AppWindowRouter.open("maintenance")
                } label: {
                    HStack(spacing: 4) {
                        if cleanup.cleaning { ProgressView().controlSize(.mini) }
                        Text(cleanup.cleaning ? L10n.text("清理中…") : L10n.text("预览清理"))
                    }
                }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)
                .disabled(!cleanup.canClean)
            }
        }
    }

    // MARK: 小组件

    private func sectionTitle(_ t: String, icon: String) -> some View {
        Label(t, systemImage: icon)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
    }

    private func legend(_ name: String, _ value: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(name).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            Text(value).font(.system(.caption2, design: AppLanguage.monospacedDesign)).lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}
