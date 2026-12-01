import Foundation

/// How ControlMo turns displays off.
public enum DisplayOffMode: String, CaseIterable, Codable, Identifiable, Sendable {
    /// Fullscreen black overlay. Instant on/off, backlight stays on.
    case instant
    /// `pmset displaysleepnow`: real DPMS sleep for *all* displays.
    case deepSleep
    /// DDC power mode per external display. External screens only, keeps the
    /// built-in panel and USB-C power delivery untouched.
    case ddc

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .instant: return "快速"
        case .deepSleep: return "深度"
        case .ddc: return "真关屏"
        }
    }

    public var icon: String {
        switch self {
        case .instant: return "bolt.fill"
        case .deepSleep: return "moon.fill"
        case .ddc: return "power"
        }
    }

    public var detail: String {
        switch self {
        case .instant: return "覆盖黑屏，瞬间开关"
        case .deepSleep: return "系统级休眠，唤醒需 3~5 秒"
        case .ddc: return "DDC 关闭外接屏，保留内建屏与 USB-C 供电"
        }
    }
}
