import Foundation
import IOKit

/// An external `DCPAVServiceProxy` and the `IOAVService` created from it.
public struct ExternalDDCService {
    public let service: IOAVService
    public let registryPath: String
}

/// Locates external DDC channels and maps them onto `CGDirectDisplayID`s.
public enum DDCServiceLocator {
    /// All external AV services. Built-in panels are ignored: DDC is only
    /// interesting for external monitors and the built-in panel must never be
    /// powered off through this path.
    public static func externalServices() -> [ExternalDDCService] {
        guard IOAVService.isAvailable else { return [] }

        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(
            kIOMainPortDefault,
            IOServiceMatching("DCPAVServiceProxy"),
            &iterator
        ) == KERN_SUCCESS else {
            Log.ddc.error("No DCPAVServiceProxy services found")
            return []
        }
        defer { IOObjectRelease(iterator) }

        var result: [ExternalDDCService] = []
        while true {
            let service = IOIteratorNext(iterator)
            guard service != 0 else { break }
            defer { IOObjectRelease(service) }

            let location = property(service, "Location") as? String
            guard location == "External" else { continue }
            guard let avService = IOAVService(service: service) else { continue }

            var path = [CChar](repeating: 0, count: 1024)
            IORegistryEntryGetPath(service, kIOServicePlane, &path)
            result.append(
                ExternalDDCService(
                    service: avService,
                    registryPath: String(cString: path)
                )
            )
        }
        return result
    }

    /// Pairs displays with services.
    ///
    /// The registry path of the AV service contains the external display index
    /// (`.../dispext0:...`), and so does the framebuffer path reported by
    /// CoreDisplay (`.../dispext0@.../AppleCLCD2`). Matching those indices is
    /// reliable; when it fails, the lists are zipped in enumeration order as a
    /// best-effort fallback.
    public static func match(
        displays: [DisplayInfo],
        services: [ExternalDDCService]
    ) -> [(display: DisplayInfo, service: IOAVService)] {
        guard !displays.isEmpty, !services.isEmpty else { return [] }

        var byIndex: [Int: ExternalDDCService] = [:]
        for service in services {
            if let index = externalIndex(in: service.registryPath) {
                byIndex[index] = service
            }
        }

        var used = Set<String>()
        var result: [(display: DisplayInfo, service: IOAVService)] = []
        var unmatchedDisplays: [DisplayInfo] = []

        for display in displays {
            if let index = display.ioLocation.flatMap(externalIndex(in:)),
               let service = byIndex[index],
               !used.contains(service.registryPath) {
                used.insert(service.registryPath)
                result.append((display: display, service: service.service))
            } else {
                unmatchedDisplays.append(display)
            }
        }

        let leftovers = services.filter { !used.contains($0.registryPath) }
        if !unmatchedDisplays.isEmpty, !leftovers.isEmpty {
            Log.ddc.notice("Falling back to enumeration order for \(unmatchedDisplays.count) display(s)")
            for (display, service) in zip(unmatchedDisplays, leftovers) {
                result.append((display: display, service: service.service))
            }
        }

        if result.count > 1 {
            Log.ddc.notice("Matched \(result.count) DDC channels: \(result.map(\.display.name).joined(separator: ", "), privacy: .public)")
        }
        return result
    }

    /// Extracts `N` from a registry path component like `dispext0`.
    static func externalIndex(in path: String) -> Int? {
        guard let marker = path.range(of: "dispext") else { return nil }
        let digits = path[marker.upperBound...].prefix { $0.isNumber }
        return digits.isEmpty ? nil : Int(digits)
    }

    private static func property(_ service: io_service_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(
            service,
            key as CFString,
            kCFAllocatorDefault,
            0
        )?.takeRetainedValue()
    }
}
