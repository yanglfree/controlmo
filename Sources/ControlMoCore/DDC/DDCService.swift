import CoreGraphics
import Foundation

/// A snapshot of the DDC controls a display answered for.
public struct DDCSnapshot: Equatable, Sendable {
    public var luminance: VCPValue?
    public var contrast: VCPValue?
    public var volume: VCPValue?
    public var input: VCPValue?
    public var power: VCPValue?

    public init(
        luminance: VCPValue? = nil,
        contrast: VCPValue? = nil,
        volume: VCPValue? = nil,
        input: VCPValue? = nil,
        power: VCPValue? = nil
    ) {
        self.luminance = luminance
        self.contrast = contrast
        self.volume = volume
        self.input = input
        self.power = power
    }

    public static let none = DDCSnapshot()

    public var isAvailable: Bool {
        luminance != nil || contrast != nil || volume != nil || input != nil || power != nil
    }

    public var supportsPower: Bool { power != nil }
}

/// Serialises all DDC traffic.
///
/// Reads/writes block for 50–100 ms each because the I2C link to the monitor is
/// slow and needs settling time, so they run in an actor off the main thread and
/// never interleave with each other.
public actor DDCService {
    private var channels: [CGDirectDisplayID: IOAVService] = [:]

    public init() {}

    public var isSupportedOnThisMac: Bool { IOAVService.isAvailable }

    /// Re-scans DDC channels and pairs them with `displays`.
    @discardableResult
    public func connect(displays: [DisplayInfo]) -> [CGDirectDisplayID] {
        channels.removeAll()

        guard IOAVService.isAvailable else {
            Log.ddc.notice("IOAVService symbols unavailable; DDC disabled")
            return []
        }

        let services = DDCServiceLocator.externalServices()
        guard !services.isEmpty else {
            Log.ddc.notice("No external DDC service found")
            return []
        }

        let matches = DDCServiceLocator.match(displays: displays, services: services)
        for match in matches {
            channels[match.display.id] = match.service
        }
        return Array(channels.keys)
    }

    public func hasChannel(for display: DisplayInfo) -> Bool {
        channels[display.id] != nil
    }

    /// Probes the controls ControlMo exposes. A display that answers nothing is
    /// treated as "DDC unavailable" and the UI hides the sliders.
    public func probe(_ display: DisplayInfo) -> DDCSnapshot {
        guard let channel = channels[display.id] else { return .none }

        var snapshot = DDCSnapshot()
        snapshot.luminance = channel.read(.luminance)
        snapshot.contrast = channel.read(.contrast)
        snapshot.volume = channel.read(.volume)
        snapshot.input = channel.read(.inputSource)
        snapshot.power = channel.read(.powerMode)

        Log.ddc.debug("Probed \(display.name, privacy: .public): \(String(describing: snapshot), privacy: .public)")
        return snapshot
    }

    @discardableResult
    public func write(_ vcp: VCP, value: UInt16, for display: DisplayInfo) -> Bool {
        guard let channel = channels[display.id] else { return false }
        let success = channel.write(vcp, value: value)
        if success {
            Log.ddc.debug("\(display.name, privacy: .public) \(String(describing: vcp), privacy: .public) <- \(value)")
        } else {
            Log.ddc.error("DDC write failed: \(display.name, privacy: .public) \(String(describing: vcp), privacy: .public)")
        }
        return success
    }

    /// Writes a power mode to every external display. Returns true when every
    /// display that has a channel accepted the command.
    @discardableResult
    public func setPower(_ mode: PowerMode, for displays: [DisplayInfo]) -> Bool {
        var ok = false
        for display in displays where channels[display.id] != nil {
            ok = channels[display.id]!.write(.powerMode, value: mode.rawValue) || ok
        }
        Log.ddc.notice("Power \(String(describing: mode), privacy: .public) sent to \(displays.count) display(s): \(ok)")
        return ok
    }

    /// Reads a single control, used to refresh one slider without re-probing all.
    public func read(_ vcp: VCP, for display: DisplayInfo) -> VCPValue? {
        channels[display.id]?.read(vcp)
    }
}
