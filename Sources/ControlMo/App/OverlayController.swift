import AppKit
import ControlMoCore

/// Abstraction so the coordinator can be exercised without AppKit windows.
protocol OverlayControlling: AnyObject {
    var isActive: Bool { get }
    var onDismiss: (() -> Void)? { get set }
    var showsHint: Bool { get set }
    func show()
    func hide()
    func refreshIfNeeded()
}

/// Fullscreen black overlay on every external display.
///
/// Design notes:
/// * The window becomes key, so ordinary key presses arrive as a normal
///   `NSEvent`. That means dismissing the overlay needs **no** Accessibility or
///   Input Monitoring permission — unlike a global `CGEvent` tap.
/// * A global mouse monitor is kept as a safety net (mouse monitoring does not
///   require a TCC grant).
/// * The top-left hint is the only affordance on a black screen; it fades out
///   after a couple of seconds.
/// * Focus is handed back to the app that was frontmost before the overlay.
final class OverlayController: OverlayControlling {
    private var windows: [OverlayWindow] = []
    private var localMonitor: Any?
    private var globalMouseMonitor: Any?
    private var previousApp: NSRunningApplication?
    private var armedAt = Date()
    private var cursorHidden = false

    private let armDelay: TimeInterval = 0.35

    var onDismiss: (() -> Void)?
    var showsHint = true

    var isActive: Bool { !windows.isEmpty }

    func show() {
        guard !isActive else { return }

        previousApp = NSWorkspace.shared.frontmostApplication
        armedAt = Date().addingTimeInterval(armDelay)

        let screens = externalScreens()
        let targets = screens.isEmpty ? NSScreen.screens : screens

        NSApp.activate(ignoringOtherApps: true)
        for screen in targets {
            let window = makeWindow(for: screen)
            window.orderFrontRegardless()
            windows.append(window)
        }

        let mouse = NSEvent.mouseLocation
        let keyWindow = windows.first { $0.screen?.frame.contains(mouse) == true } ?? windows.first
        keyWindow?.makeKeyAndOrderFront(nil)

        hideCursor()
        installMonitors()
        Log.overlay.notice("Overlay shown on \(self.windows.count) screen(s)")

        // Diagnostics: if the app cannot become active the key window will not
        // receive key events, which is exactly the failure mode we must detect.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self else { return }
            Log.overlay.debug(
                "activation: appActive=\(NSApp.isActive, privacy: .public) keyWindow=\(NSApp.keyWindow?.isKeyWindow ?? false, privacy: .public) overlayKey=\(self.windows.first?.isKeyWindow ?? false, privacy: .public)"
            )
        }
    }

    func hide() {
        guard !windows.isEmpty else { return }
        removeMonitors()

        for window in windows {
            window.orderOut(nil)
        }
        windows.removeAll()

        showCursor()
        restoreFocus()
        Log.overlay.notice("Overlay hidden")
    }

    func refreshIfNeeded() {
        guard isActive else { return }
        hide()
        show()
    }

    // MARK: - Dismissal

    private func dismissFromUser() {
        guard isActive else { return }
        hide()
        onDismiss?()
    }

    private func dismissFromKeyboard() -> Bool {
        guard isActive, Date() >= armedAt else { return false }
        dismissFromUser()
        return true
    }

    private func installMonitors() {
        removeMonitors()

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self else { return event }
            return self.dismissFromKeyboard() ? nil : event
        }

        // Mouse monitoring is not gated by TCC and catches clicks that land on a
        // different screen than the key window.
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            self?.dismissFromUser()
        }
    }

    private func removeMonitors() {
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
    }

    // MARK: - Windows

    private func makeWindow(for screen: NSScreen) -> OverlayWindow {
        let window = OverlayWindow(
            contentRect: screen.frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false,
            screen: screen
        )
        window.backgroundColor = .black
        window.isOpaque = true
        window.hasShadow = false
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.maximumWindow)))
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = false
        window.animationBehavior = .none
        window.isReleasedWhenClosed = false
        window.acceptsMouseMovedEvents = false
        window.setFrame(screen.frame, display: true)

        let content = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        content.wantsLayer = true
        content.layer?.backgroundColor = NSColor.black.cgColor
        window.contentView = content

        if showsHint {
            addHint(to: content, size: screen.frame.size)
        }

        window.onInteraction = { [weak self] in
            self?.dismissFromUser()
        }
        window.onKeyboardInteraction = { [weak self] in
            _ = self?.dismissFromKeyboard()
        }
        return window
    }

    private func addHint(to view: NSView, size: CGSize) {
        let label = NSTextField(labelWithString: "点击鼠标或按任意键恢复")
        label.font = .systemFont(ofSize: 13)
        label.textColor = NSColor.white.withAlphaComponent(0.32)
        label.alignment = .center
        label.sizeToFit()
        label.frame.origin = CGPoint(
            x: (size.width - label.frame.width) / 2,
            y: 72
        )
        label.autoresizingMask = [.minXMargin, .maxXMargin, .maxYMargin]
        view.addSubview(label)

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak label] in
            guard let label else { return }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.8
                label.animator().alphaValue = 0
            }
        }
    }

    private func externalScreens() -> [NSScreen] {
        NSScreen.screens.filter { screen in
            guard let number = screen.deviceDescription[
                NSDeviceDescriptionKey("NSScreenNumber")
            ] as? NSNumber else { return true }
            return CGDisplayIsBuiltin(number.uint32Value) == 0
        }
    }

    // MARK: - Cursor / focus

    private func hideCursor() {
        guard !cursorHidden else { return }
        NSCursor.hide()
        cursorHidden = true
    }

    private func showCursor() {
        guard cursorHidden else { return }
        NSCursor.unhide()
        cursorHidden = false
    }

    private func restoreFocus() {
        guard let previousApp, previousApp != NSRunningApplication.current else {
            self.previousApp = nil
            return
        }
        if #available(macOS 14.0, *) {
            previousApp.activate()
        } else {
            previousApp.activate(options: [.activateIgnoringOtherApps])
        }
        self.previousApp = nil
    }
}

/// Borderless window that reports every way a user can dismiss the overlay.
final class OverlayWindow: NSWindow {
    var onInteraction: (() -> Void)?
    var onKeyboardInteraction: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func mouseDown(with event: NSEvent) {
        onInteraction?()
    }

    override func rightMouseDown(with event: NSEvent) {
        onInteraction?()
    }

    override func otherMouseDown(with event: NSEvent) {
        onInteraction?()
    }

    override func keyDown(with event: NSEvent) {
        onKeyboardInteraction?()
    }
}
