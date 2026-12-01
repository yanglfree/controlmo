import os

/// Centralised logging. `print` is invisible in a bundled app, so every subsystem
/// logs through `os.Logger` instead. Inspect with:
/// `log stream --predicate 'subsystem == "com.controlmo.app"' --level debug`
public enum Log {
    public static let subsystem = "com.controlmo.app"
    public static let app = Logger(subsystem: subsystem, category: "app")
    public static let display = Logger(subsystem: subsystem, category: "display")
    public static let ddc = Logger(subsystem: subsystem, category: "ddc")
    public static let power = Logger(subsystem: subsystem, category: "power")
    public static let state = Logger(subsystem: subsystem, category: "state")
    public static let overlay = Logger(subsystem: subsystem, category: "overlay")
}
