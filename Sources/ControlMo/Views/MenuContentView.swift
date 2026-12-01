import AppKit
import ControlMoCore
import SwiftUI

struct MenuContentView: View {
    @ObservedObject var coordinator: DisplayCoordinator
    @ObservedObject var settings: SettingsStore
    @ObservedObject var launchAtLogin: LaunchAtLoginManager

    @State private var showSettings = false

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                header

                if coordinator.controls.isEmpty {
                    emptyState
                } else {
                    displayList
                    Divider().padding(.horizontal, 12)
                    mainAction
                    Divider().padding(.horizontal, 12)
                    modePicker
                }

                if let error = coordinator.lastError {
                    errorRow(error)
                }

                Divider().padding(.horizontal, 12)
                settingsSection
                Divider().padding(.horizontal, 12)
                footer
            }
        }
        .frame(width: 300)
        .frame(maxHeight: 620)
        .onAppear {
            launchAtLogin.refresh()
        }
    }

    // MARK: - Sections

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "display.2")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
            Text("ControlMo")
                .font(.system(size: 13, weight: .semibold))
            Spacer()
            Button {
                coordinator.refresh()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11))
                    .rotationEffect(.degrees(coordinator.isRefreshing ? 360 : 0))
                    .animation(
                        coordinator.isRefreshing
                            ? .linear(duration: 0.8).repeatForever(autoreverses: false)
                            : .default,
                        value: coordinator.isRefreshing
                    )
            }
            .buttonStyle(.plain)
            .help("重新扫描显示器")
            .disabled(coordinator.isRefreshing)
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "display.trianglebadge.exclamationmark")
                .font(.system(size: 26))
                .foregroundStyle(.secondary)
            Text("未检测到外接显示器")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Button("重新扫描") {
                coordinator.refresh()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(coordinator.isRefreshing)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
    }

    private var displayList: some View {
        VStack(spacing: 6) {
            ForEach(coordinator.controls) { control in
                DisplayCardView(
                    coordinator: coordinator,
                    settings: settings,
                    control: control
                )
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private var mainAction: some View {
        Button {
            coordinator.toggle()
        } label: {
            HStack(spacing: 7) {
                Image(systemName: mainActionSymbol)
                    .foregroundStyle(coordinator.isOff ? .green : .red)
                Text(mainActionTitle)
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Text(HotkeyManager.shortcutLabel)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private var mainActionTitle: String {
        if coordinator.isOff { return "打开显示器" }
        if coordinator.hasPoweredOffDisplays { return "唤醒显示器" }
        return "关闭显示器"
    }

    private var mainActionSymbol: String {
        coordinator.isOff || coordinator.hasPoweredOffDisplays
            ? "power.circle.fill"
            : "power.circle"
    }

    private var modePicker: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text("模式")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)

                Spacer()

                ForEach(availableModes) { mode in
                    Button {
                        coordinator.setMode(mode)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: mode.icon)
                                .font(.system(size: 8))
                            Text(mode.title)
                                .font(.system(size: 10))
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(coordinator.mode == mode
                                      ? Color.accentColor.opacity(0.18)
                                      : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(coordinator.mode == mode ? Color.accentColor : .secondary)
                }
            }

            Text(coordinator.mode.detail)
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }

    private var availableModes: [DisplayOffMode] {
        var modes: [DisplayOffMode] = [.instant, .deepSleep]
        if settings.experimentalDDCPower,
           coordinator.controls.contains(where: { $0.supportsPower }) {
            modes.append(.ddc)
        }
        return modes
    }

    private func errorRow(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 9))
                .foregroundStyle(.yellow)
            Text(message)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button {
                coordinator.clearError()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
    }

    private var settingsSection: some View {
        DisclosureGroup(isExpanded: $showSettings) {
            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: Binding(
                    get: { launchAtLogin.isEnabled },
                    set: { launchAtLogin.setEnabled($0) }
                )) {
                    Text("开机启动")
                        .font(.system(size: 11))
                }
                .toggleStyle(.switch)
                .controlSize(.small)

                if launchAtLogin.needsApproval {
                    Button("前往系统设置批准") {
                        launchAtLogin.openLoginItemsSettings()
                    }
                    .buttonStyle(.link)
                    .font(.system(size: 10))
                }

                if let error = launchAtLogin.lastError {
                    Text(error)
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Divider()

                Toggle(isOn: Binding(
                    get: { settings.ddcEnabled },
                    set: { coordinator.setDDCEnabled($0) }
                )) {
                    Text("DDC 硬件控制")
                        .font(.system(size: 11))
                }
                .toggleStyle(.switch)
                .controlSize(.small)

                Toggle(isOn: Binding(
                    get: { settings.experimentalDDCPower },
                    set: { coordinator.setExperimentalDDCPower($0) }
                )) {
                    Text("启用 DDC 关屏")
                        .font(.system(size: 11))
                }
                .toggleStyle(.switch)
                .controlSize(.small)

                if settings.experimentalDDCPower {
                    Text("实验性：DDC 关屏会真正切断外接屏电源。部分显示器关屏后不再响应 DDC，此时请按显示器实体按键唤醒。")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text(coordinator.ddcSummary)
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
            }
            .padding(.top, 6)
        } label: {
            Label("设置", systemImage: "gearshape")
                .font(.system(size: 11))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }

    private var footer: some View {
        HStack {
            Text("v\(coordinator.version)")
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
            Spacer()
            Button("退出") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.plain)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}
