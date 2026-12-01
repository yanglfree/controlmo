import AppKit
import ControlMoCore
import Foundation

/// Orchestrates the state machine, the overlay, the power controller and DDC.
///
/// Everything here is `@MainActor`: UI state only ever changes on the main
/// thread, and the blocking work (pmset, DDC I/O) is handed to actors.
@MainActor
final class DisplayCoordinator: ObservableObject {
    @Published private(set) var state: DisplayPowerState = .on
    @Published private(set) var controls: [DisplayControl] = []
    @Published private(set) var isRefreshing = false
    @Published private(set) var lastError: String?

    @Published var mode: DisplayOffMode {
        didSet {
            settings.mode = mode
            machine.mode = mode
            Log.state.notice("Mode changed to \(self.mode.rawValue, privacy: .public)")
        }
    }

    private let settings: SettingsStore
    private let overlay: OverlayControlling
    private let ddc = DDCService()
    private let power = DisplayPowerController()

    private var machine: DisplayStateMachine
    private var observers: [NSObjectProtocol] = []
    private var refreshTask: Task<Void, Never>?
    private var writeTasks: [String: Task<Void, Never>] = [:]
    private var lastWriteAt: [String: Date] = [:]
    private var lastDismissAt = Date.distantPast
    private var started = false

    init(overlay: OverlayControlling, settings: SettingsStore) {
        self.overlay = overlay
        self.settings = settings
        self.mode = settings.mode
        self.machine = DisplayStateMachine(mode: settings.mode)
        self.overlay.onDismiss = { [weak self] in
            Task { @MainActor in self?.handleOverlayDismissed() }
        }
    }

    // MARK: - Lifecycle

    func start() {
        guard !started else { return }
        started = true

        observeSystemEvents()
        refresh()

        let action: () -> Void = { [weak self] in
            Task { @MainActor in self?.toggle() }
        }
        if !HotkeyManager.shared.register(action) {
            // `GetApplicationEventTarget()` can be unavailable during very early
            // launch; retry once the run loop is running.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                if !HotkeyManager.shared.register(action) {
                    Log.app.error("Global hotkey could not be registered")
                }
            }
        }
    }

    func dismissOverlay() {
        handleOverlayDismissed()
    }

    // MARK: - Derived UI state

    var menuBarSymbol: String {
        switch state {
        case .on: return "display"
        case .turningOff, .overlayOff, .deepSleep, .ddcOff, .waking:
            return "display.trianglebadge.exclamationmark"
        }
    }

    var isOff: Bool { state != .on && state != .turningOff }

    /// A display can be powered off individually through DDC while the global
    /// state is still "on"; the main button then acts as a wake-all.
    var hasPoweredOffDisplays: Bool { controls.contains(where: \.isPoweredOff) }

    var ddcIsSupportedOnThisMac: Bool { IOAVService.isAvailable }

    var canUseDDCPower: Bool { settings.canUseDDCPower(displays: controls) }

    var ddcSummary: String {
        guard ddcIsSupportedOnThisMac else { return "此机型不支持 DDC" }
        guard settings.ddcEnabled else { return "DDC 已关闭" }
        guard !controls.isEmpty else { return "无外接显示器" }
        let matched = controls.filter(\.hasDDC).count
        return "DDC \(matched)/\(controls.count) 台可用"
    }

    var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
    }

    // MARK: - Display scanning

    func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            await self?.reload()
        }
    }

    private func reload() async {
        defer { isRefreshing = false }

        let displays = DisplayDiscovery.externalDisplays()
        var updated = displays.map {
            DisplayControl(
                info: $0,
                isProbing: settings.ddcEnabled && IOAVService.isAvailable
            )
        }
        controls = updated

        guard settings.ddcEnabled, IOAVService.isAvailable, !displays.isEmpty else {
            return
        }

        let matched = await ddc.connect(displays: displays)

        for index in updated.indices {
            if Task.isCancelled { break }
            let snapshot = await ddc.probe(updated[index].info)
            updated[index].apply(snapshot)
            controls = updated
        }

        if controls.contains(where: { $0.isProbing }) {
            for index in controls.indices { controls[index].isProbing = false }
        }
        Log.display.notice("Scanned \(displays.count) external display(s), \(matched.count) DDC channel(s)")
    }

    // MARK: - Power / mode

    func toggle() {
        // A single key press can reach both the Carbon hotkey and, in rare cases,
        // the overlay's local monitor. Collapse that into one transition.
        if state == .on, Date().timeIntervalSince(lastDismissAt) < 0.3 {
            return
        }

        // If a display was powered off individually, the first press wakes it.
        if state == .on, controls.contains(where: \.isPoweredOff) {
            lastError = nil
            wakePoweredOffDisplays()
            return
        }

        if mode == .ddc, !canUseDDCPower {
            lastError = "当前没有显示器支持 DDC 关屏，已切换到快速模式"
            setMode(.instant)
            return
        }

        lastError = nil
        dispatch(.toggle)
    }

    func setMode(_ newMode: DisplayOffMode) {
        guard newMode != mode else { return }
        if state != .on {
            dispatch(.toggle) // wake with the current mode first
        }
        mode = newMode
    }

    func setDDCEnabled(_ enabled: Bool) {
        settings.ddcEnabled = enabled
        if !enabled, mode == .ddc {
            setMode(.instant)
        }
        refresh()
    }

    func setExperimentalDDCPower(_ enabled: Bool) {
        settings.experimentalDDCPower = enabled
        if !enabled, mode == .ddc {
            setMode(.instant)
        }
    }

    // MARK: - DDC controls

    func setBrightness(_ percent: Double, for id: CGDirectDisplayID) {
        updateControl(id) { $0.brightness = percent }
        guard let control = control(for: id),
              let luminance = control.snapshot.luminance else { return }
        let raw = Self.rawValue(percent: percent, maximum: luminance.maximum)
        scheduleWrite(key: "luminance-\(id)") { [ddc, info = control.info] in
            _ = await ddc.write(.luminance, value: raw, for: info)
        }
    }

    func setContrast(_ percent: Double, for id: CGDirectDisplayID) {
        updateControl(id) { $0.contrast = percent }
        guard let control = control(for: id),
              let contrast = control.snapshot.contrast else { return }
        let raw = Self.rawValue(percent: percent, maximum: contrast.maximum)
        scheduleWrite(key: "contrast-\(id)") { [ddc, info = control.info] in
            _ = await ddc.write(.contrast, value: raw, for: info)
        }
    }

    func setVolume(_ percent: Double, for id: CGDirectDisplayID) {
        updateControl(id) { $0.volume = percent }
        guard let control = control(for: id),
              let volume = control.snapshot.volume else { return }
        let raw = Self.rawValue(percent: percent, maximum: volume.maximum)
        scheduleWrite(key: "volume-\(id)") { [ddc, info = control.info] in
            _ = await ddc.write(.volume, value: raw, for: info)
        }
    }

    func setInputSource(_ value: UInt16, for id: CGDirectDisplayID) {
        guard let control = control(for: id) else { return }
        updateControl(id) { $0.inputSource = value }
        lastError = nil
        Task {
            let ok = await ddc.write(.inputSource, value: value, for: control.info)
            if !ok { lastError = "切换输入源失败（显示器可能已切走）" }
        }
    }

    func togglePower(for id: CGDirectDisplayID) {
        guard let control = control(for: id), control.supportsPower else { return }
        let target: PowerMode = control.isPoweredOff ? .on : .offSoft
        lastError = nil
        Task {
            let ok = await ddc.write(.powerMode, value: target.rawValue, for: control.info)
            guard ok else {
                lastError = "DDC 电源指令失败"
                return
            }
            updateControl(id) { $0.isPoweredOff = target != .on }
            if target != .on {
                lastDismissAt = Date()
            }
        }
    }

    func clearError() {
        lastError = nil
    }

    private func wakePoweredOffDisplays() {
        let poweredOff = controls.filter(\.isPoweredOff)
        guard !poweredOff.isEmpty else { return }
        Task {
            for control in poweredOff {
                _ = await ddc.write(.powerMode, value: PowerMode.on.rawValue, for: control.info)
                updateControl(control.id) { $0.isPoweredOff = false }
            }
            await power.wakeDisplays()
        }
    }

    // MARK: - State machine plumbing

    private func dispatch(_ event: DisplayEvent) {
        let before = machine.state
        let effects = machine.handle(event)
        if machine.state != before {
            Log.state.notice(
                "\(String(describing: before), privacy: .public) -> \(String(describing: self.machine.state), privacy: .public) via \(String(describing: event), privacy: .public)"
            )
            state = machine.state
        }
        for effect in effects {
            perform(effect)
        }
    }

    private func perform(_ effect: DisplayEffect) {
        switch effect {
        case .startOverlay:
            overlay.showsHint = settings.showOverlayHint
            overlay.show()
            // Showing the overlay is synchronous, so the transition completes
            // immediately. Without this the machine would stay in `.turningOff`
            // and every later event (including the dismiss) would be ignored.
            dispatch(.turnOffCompleted)

        case .stopOverlay:
            overlay.hide()

        case .startDeepSleep:
            Task {
                let ok = await power.sleepDisplays()
                dispatch(ok ? .turnOffCompleted : .turnOffFailed)
                if !ok {
                    lastError = "无法让显示器休眠（pmset 失败）"
                }
            }

        case .stopDeepSleep:
            Task {
                await power.wakeDisplays()
                dispatch(.wakeCompleted)
            }

        case .releaseAssertions:
            Task {
                await power.releaseAssertion()
            }

        case .resleepDeepSleep:
            Task {
                try? await Task.sleep(nanoseconds: 600_000_000)
                guard state == .deepSleep else { return }
                let ok = await power.sleepDisplays()
                Log.power.debug("Re-sleep after spurious wake: \(ok)")
            }

        case .startDDCPowerOff:
            Task {
                let ok = await ddc.setPower(.offSoft, for: controls.map(\.info))
                dispatch(ok ? .turnOffCompleted : .turnOffFailed)
                if !ok {
                    lastError = "DDC 关屏失败，请改用快速或深度模式"
                }
            }

        case .stopDDCPowerOff:
            Task {
                await ddc.setPower(.on, for: controls.map(\.info))
                for control in controls {
                    updateControl(control.id) { $0.isPoweredOff = false }
                }
                await power.wakeDisplays()
                dispatch(.wakeCompleted)
            }
        }
    }

    private func handleOverlayDismissed() {
        lastDismissAt = Date()
        dispatch(.dismiss)
    }

    // MARK: - Helpers

    private func control(for id: CGDirectDisplayID) -> DisplayControl? {
        controls.first { $0.id == id }
    }

    private func updateControl(_ id: CGDirectDisplayID, _ mutate: (inout DisplayControl) -> Void) {
        guard let index = controls.firstIndex(where: { $0.id == id }) else { return }
        mutate(&controls[index])
    }

    private func scheduleWrite(key: String, _ action: @escaping () async -> Void) {
        let now = Date()
        if let last = lastWriteAt[key], now.timeIntervalSince(last) < 0.09 {
            writeTasks[key]?.cancel()
            writeTasks[key] = Task {
                try? await Task.sleep(nanoseconds: 90_000_000)
                guard !Task.isCancelled else { return }
                lastWriteAt[key] = Date()
                await action()
            }
        } else {
            lastWriteAt[key] = now
            Task { await action() }
        }
    }

    private static func rawValue(percent: Double, maximum: UInt16) -> UInt16 {
        let clamped = min(100, max(0, percent))
        return UInt16((clamped / 100 * Double(maximum)).rounded())
    }

    // MARK: - System events

    private func observeSystemEvents() {
        let workspace = NSWorkspace.shared.notificationCenter

        observers.append(workspace.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.dispatch(.screensDidWake(isUserInput: UserInputDetector.isRecentUserInput()))
            }
        })

        observers.append(workspace.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.dispatch(.screensDidSleep) }
        })

        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                Log.display.notice("Screen parameters changed")
                self?.overlay.refreshIfNeeded()
                self?.refresh()
            }
        })

        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.overlay.hide()
                await self?.power.releaseAssertion()
            }
        })
    }
}
