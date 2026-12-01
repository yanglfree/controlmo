import CoreGraphics
import Foundation
import IOKit
import IOKit.pwr_mgt

/// Access to Apple private symbols without linking them at load time.
///
/// `@_silgen_name` creates a hard link-time dependency: if a future macOS release
/// drops the symbol, the app dies in dyld before any code runs. Everything here is
/// resolved lazily with `dlsym` so a missing symbol only disables a feature.
public enum PrivateAPI {
    public typealias DisplayInfoDictionaryFn =
        @convention(c) (CGDirectDisplayID) -> Unmanaged<CFDictionary>?

    public typealias DeclareUserActivityFn =
        @convention(c) (CFString, UInt32, UnsafeMutablePointer<IOPMAssertionID>) -> IOReturn

    /// `kIOPMUserActiveLocal`
    public static let userActiveLocal: UInt32 = 0

    public static let displayInfoDictionary: DisplayInfoDictionaryFn? = resolve(
        symbol: "CoreDisplay_DisplayCreateInfoDictionary",
        frameworks: [
            "/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay",
            "/System/Library/PrivateFrameworks/CoreDisplay.framework/CoreDisplay",
        ]
    )

    public static let declareUserActivity: DeclareUserActivityFn? = resolve(
        symbol: "IOPMAssertionDeclareUserActivity",
        frameworks: [
            "/System/Library/Frameworks/IOKit.framework/IOKit",
        ]
    )

    public static var hasDisplayInfoDictionary: Bool { displayInfoDictionary != nil }
    public static var hasDeclareUserActivity: Bool { declareUserActivity != nil }

    private static func resolve<T>(symbol: String, frameworks: [String]) -> T? {
        for path in frameworks {
            guard let handle = dlopen(path, RTLD_NOW) else { continue }
            guard let pointer = dlsym(handle, symbol) else { continue }
            return unsafeBitCast(pointer, to: T.self)
        }
        return nil
    }
}
