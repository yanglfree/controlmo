import ControlMoCore
import CoreGraphics
import Foundation

/// Presentation state for one external display: identity, DDC capabilities and
/// the values the sliders currently show.
struct DisplayControl: Identifiable, Equatable {
    let info: DisplayInfo
    var snapshot: DDCSnapshot = .none
    var brightness: Double = 0
    var contrast: Double = 0
    var volume: Double = 0
    var inputSource: UInt16?
    var isProbing = false
    var isPoweredOff = false

    var id: CGDirectDisplayID { info.id }

    var hasDDC: Bool { snapshot.isAvailable }
    var supportsBrightness: Bool { snapshot.luminance != nil }
    var supportsContrast: Bool { snapshot.contrast != nil }
    var supportsVolume: Bool { snapshot.volume != nil }
    var supportsInput: Bool { snapshot.input != nil }
    var supportsPower: Bool { snapshot.supportsPower }

    var inputSourceLabel: String? {
        inputSource.map(InputSource.title(for:))
    }

    mutating func apply(_ snapshot: DDCSnapshot) {
        self.snapshot = snapshot
        isProbing = false
        brightness = Self.percent(of: snapshot.luminance)
        contrast = Self.percent(of: snapshot.contrast)
        volume = Self.percent(of: snapshot.volume)
        inputSource = snapshot.input?.current
        isPoweredOff = snapshot.power.map { value in
            value.current == PowerMode.standby.rawValue
                || value.current == PowerMode.suspend.rawValue
                || value.current == PowerMode.offHard.rawValue
                || value.current == PowerMode.offSoft.rawValue
        } ?? false
    }

    /// Percentage (0…100) for a DDC value, so every slider has the same range
    /// even when a monitor reports a maximum other than 100.
    static func percent(of value: VCPValue?) -> Double {
        guard let value, value.maximum > 0 else { return 0 }
        return min(100, max(0, Double(value.current) / Double(value.maximum) * 100))
    }

    static func rawValue(for percent: Double, in value: VCPValue?) -> UInt16 {
        guard let value else { return 0 }
        let clamped = min(100, max(0, percent))
        return UInt16((clamped / 100 * Double(value.maximum)).rounded())
    }
}
