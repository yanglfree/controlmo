import CoreGraphics
import Foundation

/// Enumerates displays and builds a stable identity for each of them.
public enum DisplayDiscovery {
    /// Every display macOS currently keeps online (including the built-in panel).
    public static func onlineDisplays() -> [DisplayInfo] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 32)
        var count: UInt32 = 0
        let result = CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count)
        guard result == .success else {
            Log.display.error("CGGetOnlineDisplayList failed: \(result.rawValue)")
            return []
        }
        return (0 ..< Int(count)).map { info(for: ids[$0]) }
    }

    /// Displays ControlMo can switch off without touching the built-in panel.
    public static func externalDisplays() -> [DisplayInfo] {
        onlineDisplays().filter { !$0.isBuiltin }
    }

    public static func info(for id: CGDirectDisplayID) -> DisplayInfo {
        let dictionary = PrivateAPI.displayInfoDictionary?(id)?
            .takeRetainedValue() as NSDictionary?

        let name = productName(from: dictionary) ?? "外接显示器 \(id)"
        let vendor = number(dictionary?["DisplayVendorID"])
            ?? CGDisplayVendorNumber(id)
        let model = number(dictionary?["DisplayProductID"])
            ?? CGDisplayModelNumber(id)
        let serial = number(dictionary?["DisplaySerialNumber"])
            ?? CGDisplaySerialNumber(id)
        let uuid = dictionary?["kCGDisplayUUID"] as? String
        let location = dictionary?["IODisplayLocation"] as? String

        return DisplayInfo(
            id: id,
            stableID: uuid ?? "\(vendor)-\(model)-\(serial)",
            name: name,
            vendor: vendor,
            model: model,
            serial: serial,
            isBuiltin: CGDisplayIsBuiltin(id) != 0,
            isMain: CGDisplayIsMain(id) != 0,
            ioLocation: location
        )
    }

    private static func productName(from dictionary: NSDictionary?) -> String? {
        guard let names = dictionary?["DisplayProductName"] as? [String: String],
              !names.isEmpty
        else { return nil }

        let preferred = Locale.current.identifier
        let language = Locale.current.language.languageCode?.identifier ?? ""
        return names["en_US"]
            ?? names["zh_CN"]
            ?? names[preferred]
            ?? names.first { $0.key.hasPrefix(language) }?.value
            ?? names.values.first
    }

    private static func number(_ value: Any?) -> UInt32? {
        (value as? NSNumber)?.uint32Value
    }
}
