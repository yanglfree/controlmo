import CoreFoundation
import Foundation
import IOKit

/// A DDC/CI channel backed by one `IOAVService` (Apple Silicon's I2C-over-DP path).
///
/// The three `IOAVService*` functions are private, so they are resolved with
/// `dlsym` rather than linked. If they are missing (unsupported machine or a future
/// macOS), `isAvailable` stays false and the app simply hides DDC controls.
public final class IOAVService: @unchecked Sendable {
    public typealias CreateFn = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    public typealias WriteFn = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer?, UInt32) -> IOReturn
    public typealias ReadFn = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer?, UInt32) -> IOReturn

    public static let createFunction: CreateFn? = resolve("IOAVServiceCreateWithService", create: true)
    public static let writeFunction: WriteFn? = resolve("IOAVServiceWriteI2C", create: false)
    public static let readFunction: ReadFn? = resolve("IOAVServiceReadI2C", create: false)

    public static var isAvailable: Bool {
        createFunction != nil && writeFunction != nil && readFunction != nil
    }

    private let handle: CFTypeRef

    public init?(service: io_service_t) {
        guard let create = IOAVService.createFunction,
              let handle = create(kCFAllocatorDefault, service)?.takeRetainedValue()
        else { return nil }
        self.handle = handle
    }

    /// Reads a VCP value. Displays need roughly 50 ms to prepare a reply, so the
    /// request is written twice and the read is retried a few times.
    public func read(_ vcp: VCP, attempts: Int = 3) -> VCPValue? {
        guard let write = IOAVService.writeFunction,
              let read = IOAVService.readFunction
        else { return nil }

        var request = DDCPacket.getRequest(vcp: vcp.rawValue)
        var reply = [UInt8](repeating: 0, count: DDCPacket.replyLength)

        for _ in 0 ..< attempts {
            for _ in 0 ..< 2 {
                usleep(10_000)
                _ = request.withUnsafeMutableBytes { buffer in
                    write(handle, DDCPacket.chipAddress, DDCPacket.dataAddress, buffer.baseAddress, UInt32(buffer.count))
                }
            }

            usleep(50_000)
            let status = reply.withUnsafeMutableBytes { buffer in
                read(handle, DDCPacket.chipAddress, 0, buffer.baseAddress, UInt32(buffer.count))
            }
            if status == kIOReturnSuccess, let value = DDCPacket.parseReply(reply) {
                return value
            }
            usleep(20_000)
        }
        return nil
    }

    /// Writes a VCP value.
    @discardableResult
    public func write(_ vcp: VCP, value: UInt16) -> Bool {
        guard let write = IOAVService.writeFunction else { return false }
        var request = DDCPacket.setRequest(vcp: vcp.rawValue, value: value)
        var success = false

        for _ in 0 ..< 2 {
            usleep(10_000)
            let status = request.withUnsafeMutableBytes { buffer in
                write(handle, DDCPacket.chipAddress, DDCPacket.dataAddress, buffer.baseAddress, UInt32(buffer.count))
            }
            success = status == kIOReturnSuccess
        }
        return success
    }

    private static func resolve<T>(_ name: String, create: Bool) -> T? {
        let paths = [
            "/System/Library/Frameworks/IOKit.framework/IOKit",
            "/System/Library/Frameworks/IOKit.framework/Versions/A/IOKit",
        ]
        for path in paths {
            guard let dl = dlopen(path, RTLD_NOW) else { continue }
            guard let symbol = dlsym(dl, name) else { continue }
            return unsafeBitCast(symbol, to: T.self)
        }
        return nil
    }
}
