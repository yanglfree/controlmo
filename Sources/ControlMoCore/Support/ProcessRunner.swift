import Foundation

/// Small helper for running the handful of command line tools this app relies on.
public enum ProcessRunner {
    /// Runs `executable` with `arguments` and returns true when it exits with 0.
    /// Standard output/error are discarded so nothing leaks into the app's console.
    @discardableResult
    public static func run(_ executable: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            Log.power.error("Failed to run \(executable, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
