import SwiftUI
import AppKit

/// Menu bar application for controlling external displays
@main
struct ControlMoApp: App {
    @StateObject private var displayManager = DisplayManager()

    init() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            KeyboardShortcutManager.shared.register {
                NotificationCenter.default.post(name: .toggleDisplays, object: nil)
            }
        }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContentView(displayManager: displayManager)
                .onReceive(NotificationCenter.default.publisher(for: .toggleDisplays)) { _ in
                    displayManager.toggleDisplays()
                }
        } label: {
            Image(systemName: displayManager.isDisplayOff ? "display.trianglebadge.exclamationmark" : "display")
                .symbolRenderingMode(.hierarchical)
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - Menu Content View

struct MenuContentView: View {
    @ObservedObject var displayManager: DisplayManager
    @State private var isRefreshing = false

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Image(systemName: "display.2")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text("ControlMo")
                    .font(.system(size: 14, weight: .bold))
                Spacer()
                Button(action: {
                    isRefreshing = true
                    DispatchQueue.global(qos: .userInitiated).async {
                        displayManager.refreshDisplays()
                        DispatchQueue.main.async { isRefreshing = false }
                    }
                }) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11))
                        .rotationEffect(.degrees(isRefreshing ? 360 : 0))
                        .animation(isRefreshing ? .linear(duration: 0.6).repeatForever(autoreverses: false) : .default, value: isRefreshing)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 8)

            Divider().padding(.horizontal, 12)

            if displayManager.displays.isEmpty {
                // Empty state
                VStack(spacing: 8) {
                    Image(systemName: "display.trianglebadge.exclamationmark")
                        .font(.system(size: 28))
                        .foregroundStyle(.secondary)
                    Text("未检测到外接显示器")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                    Button("重新扫描") {
                        isRefreshing = true
                        DispatchQueue.global(qos: .userInitiated).async {
                            displayManager.refreshDisplays()
                            DispatchQueue.main.async { isRefreshing = false }
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .padding(.top, 4)
                }
                .padding(.vertical, 20)
                .padding(.horizontal, 16)
            } else {
                // Display list
                VStack(spacing: 6) {
                    ForEach(displayManager.displays) { display in
                        DisplayCardView(display: display, isOff: displayManager.isDisplayOff)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                Divider().padding(.horizontal, 12)

                // Main action button - no countdown for instant mode
                Button(action: {
                    displayManager.toggleDisplays()
                }) {
                    HStack {
                        Image(systemName: displayManager.isDisplayOff ? "power.circle.fill" : "power.circle")
                            .foregroundColor(displayManager.isDisplayOff ? .green : .red)
                        Text(displayManager.isDisplayOff ? "打开显示器" : "关闭显示器")
                            .font(.system(size: 13, weight: .medium))
                        Spacer()
                        Text(KeyboardShortcutManager.shortcutLabel)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)

                Divider().padding(.horizontal, 12)

                // Mode picker
                HStack(spacing: 4) {
                    Text("模式")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button(action: { displayManager.switchMode(.instant) }) {
                        HStack(spacing: 3) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 8))
                            Text("快速")
                                .font(.system(size: 11))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(displayManager.currentMode == .instant
                                      ? Color.accentColor.opacity(0.2)
                                      : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(displayManager.currentMode == .instant ? .accentColor : .secondary)

                    Button(action: { displayManager.switchMode(.deepSleep) }) {
                        HStack(spacing: 3) {
                            Image(systemName: "moon.fill")
                                .font(.system(size: 8))
                            Text("深度")
                                .font(.system(size: 11))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(displayManager.currentMode == .deepSleep
                                      ? Color.accentColor.opacity(0.2)
                                      : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(displayManager.currentMode == .deepSleep ? .accentColor : .secondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)

                // Mode description
                Text(displayManager.currentMode == .instant
                     ? "⚡ 即刻开关，屏幕显示黑屏"
                     : "🌙 显示器真正关闭，唤醒需 3~5 秒")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 4)
            }

            // Error
            if let error = displayManager.lastError {
                Divider().padding(.horizontal, 12)
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.yellow)
                        .font(.system(size: 10))
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }

            Divider().padding(.horizontal, 12)

            // Footer
            HStack {
                Text("v1.1")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                Spacer()
                Button("退出") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .frame(width: 280)
        .onAppear {
            if displayManager.displays.isEmpty {
                DispatchQueue.global(qos: .userInitiated).async {
                    displayManager.refreshDisplays()
                }
            }
        }
    }
}

// MARK: - Display Card

struct DisplayCardView: View {
    let display: ExternalDisplay
    let isOff: Bool

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(isOff ? Color.gray.opacity(0.15) : Color.accentColor.opacity(0.12))
                    .frame(width: 36, height: 36)
                Image(systemName: "display")
                    .font(.system(size: 16))
                    .foregroundStyle(isOff ? .secondary : .primary)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(display.name)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Text(isOff ? "已关闭" : "运行中")
                    .font(.system(size: 11))
                    .foregroundColor(isOff ? .orange : .green)
            }

            Spacer()

            Circle()
                .fill(isOff ? Color.orange : Color.green)
                .frame(width: 8, height: 8)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.primary.opacity(0.04))
        )
    }
}

// MARK: - Notification

extension Notification.Name {
    static let toggleDisplays = Notification.Name("com.controlmo.toggleDisplays")
}
