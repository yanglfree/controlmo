import ControlMoCore
import Foundation
import ServiceManagement

/// Login item management built on `SMAppService`.
///
/// Two details the original implementation got wrong:
/// * `.requiresApproval` means the item *is* registered but the user has to
///   approve it in System Settings. Calling `register()` again just throws, so
///   the UI offers a button that opens the Login Items pane instead.
/// * `SMAppService` requires a code-signed bundle; an ad-hoc/linker-signed build
///   fails with `kSMErrorInvalidSignature`, which we surface in plain language.
@MainActor
final class LaunchAtLoginManager: ObservableObject {
    @Published private(set) var status: SMAppService.Status = .notRegistered
    @Published private(set) var lastError: String?

    var isEnabled: Bool { status == .enabled }
    var needsApproval: Bool { status == .requiresApproval }

    func refresh() {
        status = SMAppService.mainApp.status
        Log.app.debug("Login item status: \(String(describing: self.status), privacy: .public)")
    }

    func setEnabled(_ enabled: Bool) {
        lastError = nil

        do {
            if enabled {
                if status == .requiresApproval {
                    openLoginItemsSettings()
                    return
                }
                if status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else if status != .notRegistered {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            lastError = message(for: error, enabling: enabled)
            Log.app.error("Login item update failed: \(error.localizedDescription, privacy: .public)")
        }

        refresh()
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    private func message(for error: Error, enabling: Bool) -> String {
        let code = (error as NSError).code
        // kSMErrorInvalidSignature == 3
        if code == 3 {
            return "应用签名无效，无法注册开机启动。请使用签名后的版本。"
        }
        if status == .notFound {
            return "系统找不到该应用，请把它移动到「应用程序」文件夹后重试。"
        }
        return enabling
            ? "无法开启开机启动：\(error.localizedDescription)"
            : "无法关闭开机启动：\(error.localizedDescription)"
    }
}
