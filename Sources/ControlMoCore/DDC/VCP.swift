import Foundation

/// DDC/CI Virtual Control Panel codes used by ControlMo.
public enum VCP: UInt8, CaseIterable, Sendable {
    case luminance = 0x10
    case contrast = 0x12
    case redGain = 0x16
    case greenGain = 0x18
    case blueGain = 0x1A
    case colorPreset = 0x14
    case inputSource = 0x60
    case volume = 0x62
    case mute = 0x8D
    case sharpness = 0x87
    case powerMode = 0xD6
}

public struct VCPValue: Equatable, Sendable {
    public let current: UInt16
    public let maximum: UInt16

    public init(current: UInt16, maximum: UInt16) {
        self.current = current
        self.maximum = maximum
    }
}

/// Input source values advertised by VESA MCCS. Displays vary; a monitor that
/// reports a value not listed here still works, it just gets no friendly name.
public enum InputSource: UInt16, CaseIterable, Identifiable, Sendable {
    case displayPort1 = 15
    case displayPort2 = 16
    case hdmi1 = 17
    case hdmi2 = 18
    case usbC = 27

    public var id: UInt16 { rawValue }

    public var title: String {
        switch self {
        case .displayPort1: return "DisplayPort 1"
        case .displayPort2: return "DisplayPort 2"
        case .hdmi1: return "HDMI 1"
        case .hdmi2: return "HDMI 2"
        case .usbC: return "USB-C"
        }
    }

    public static func title(for value: UInt16) -> String {
        InputSource(rawValue: value)?.title ?? "输入 \(value)"
    }
}

/// VESA MCCS power modes (VCP 0xD6). Support varies per display.
public enum PowerMode: UInt16, Sendable {
    case on = 1
    case standby = 2
    case suspend = 3
    case offHard = 4
    case offSoft = 5
}
