import CoreGraphics
import Foundation

/// A display as seen by macOS.
///
/// `id` (`CGDirectDisplayID`) is only stable for the current connection; it changes
/// across reconnects. Anything that has to survive a replug (saved brightness,
/// per-display settings) must key off `stableID` instead.
public struct DisplayInfo: Identifiable, Equatable, Hashable, Sendable {
    public let id: CGDirectDisplayID
    /// `kCGDisplayUUID` when available, otherwise a vendor/model/serial composite.
    public let stableID: String
    public let name: String
    public let vendor: UInt32
    public let model: UInt32
    public let serial: UInt32
    public let isBuiltin: Bool
    public let isMain: Bool
    /// Registry path of the framebuffer (`IODisplayLocation`), used to match the
    /// DDC channel that belongs to this display.
    public let ioLocation: String?

    public init(
        id: CGDirectDisplayID,
        stableID: String,
        name: String,
        vendor: UInt32,
        model: UInt32,
        serial: UInt32,
        isBuiltin: Bool,
        isMain: Bool,
        ioLocation: String?
    ) {
        self.id = id
        self.stableID = stableID
        self.name = name
        self.vendor = vendor
        self.model = model
        self.serial = serial
        self.isBuiltin = isBuiltin
        self.isMain = isMain
        self.ioLocation = ioLocation
    }
}
