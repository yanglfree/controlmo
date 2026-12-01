import ControlMoCore
import Foundation

/// UserDefaults-backed preferences. Kept deliberately small: everything that is
/// not a user preference is derived from the hardware at runtime.
@MainActor
final class SettingsStore: ObservableObject {
    private enum Key {
        static let mode = "controlmo.mode"
        static let ddcEnabled = "controlmo.ddcEnabled"
        static let experimentalPower = "controlmo.experimental.ddcPower"
        static let overlayHint = "controlmo.overlay.hint"
    }

    @Published var mode: DisplayOffMode {
        didSet { defaults.set(mode.rawValue, forKey: Key.mode) }
    }

    @Published var ddcEnabled: Bool {
        didSet { defaults.set(ddcEnabled, forKey: Key.ddcEnabled) }
    }

    /// DDC power-off is gated because a monitor that stops answering DDC while
    /// off cannot always be woken from software. Users must opt in explicitly.
    @Published var experimentalDDCPower: Bool {
        didSet { defaults.set(experimentalDDCPower, forKey: Key.experimentalPower) }
    }

    @Published var showOverlayHint: Bool {
        didSet { defaults.set(showOverlayHint, forKey: Key.overlayHint) }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.ddcEnabled: true,
            Key.experimentalPower: false,
            Key.overlayHint: true,
        ])
        mode = DisplayOffMode(rawValue: defaults.string(forKey: Key.mode) ?? "") ?? .instant
        ddcEnabled = defaults.bool(forKey: Key.ddcEnabled)
        experimentalDDCPower = defaults.bool(forKey: Key.experimentalPower)
        showOverlayHint = defaults.bool(forKey: Key.overlayHint)
    }

    /// True when the user enabled DDC power *and* a connected display reports
    /// support for it. Used to decide whether the "真关屏" mode is selectable.
    func canUseDDCPower(displays: [DisplayControl]) -> Bool {
        ddcEnabled && experimentalDDCPower && displays.contains { $0.snapshot.supportsPower }
    }
}
