import AppKit
import ControlMoCore
import SwiftUI

@main
struct ControlMoApp: App {
    @StateObject private var coordinator: DisplayCoordinator
    @StateObject private var settings: SettingsStore
    @StateObject private var launchAtLogin: LaunchAtLoginManager

    init() {
        let settings = SettingsStore()
        let overlay = OverlayController()
        let coordinator = DisplayCoordinator(overlay: overlay, settings: settings)

        _settings = StateObject(wrappedValue: settings)
        _coordinator = StateObject(wrappedValue: coordinator)
        _launchAtLogin = StateObject(wrappedValue: LaunchAtLoginManager())

        coordinator.start()
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContentView(
                coordinator: coordinator,
                settings: settings,
                launchAtLogin: launchAtLogin
            )
        } label: {
            Image(systemName: coordinator.menuBarSymbol)
                .symbolRenderingMode(.hierarchical)
        }
        .menuBarExtraStyle(.window)
    }
}
