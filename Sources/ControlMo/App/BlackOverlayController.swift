import AppKit

/// Fullscreen black overlay for instant visual display off/on.
/// Dismiss by: clicking, pressing any key, or using the global hotkey.
class BlackOverlayController {
    private var overlayWindows: [NSWindow] = []
    private(set) var isActive = false
    private var keyMonitor: Any?
    private var mouseMonitor: Any?

    /// Callback triggered when overlay is dismissed by user interaction
    var onDismissed: (() -> Void)?

    /// Show black overlay on all external displays (instant)
    func showOverlay() {
        guard !isActive else { return }

        hideOverlay() // Clear any stale windows

        for screen in NSScreen.screens {
            if isBuiltInScreen(screen) { continue }

            let window = createOverlayWindow(for: screen)
            window.orderFrontRegardless()
            overlayWindows.append(window)
        }

        // If no external screens found, cover all screens
        if overlayWindows.isEmpty {
            for screen in NSScreen.screens {
                let window = createOverlayWindow(for: screen)
                window.orderFrontRegardless()
                overlayWindows.append(window)
            }
        }

        // Monitor for ANY key press → dismiss
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            self?.dismiss()
            return nil // Consume the event
        }

        // Also monitor globally (works even when app is not focused)
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown]) { [weak self] _ in
            self?.dismiss()
        }

        isActive = true
        print("[Overlay] ✅ Black overlay shown on \(overlayWindows.count) screen(s)")
    }

    /// Hide black overlay (instant)
    func hideOverlay() {
        // Remove event monitors
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        if let monitor = mouseMonitor {
            NSEvent.removeMonitor(monitor)
            mouseMonitor = nil
        }

        for window in overlayWindows {
            window.orderOut(nil)
        }
        overlayWindows.removeAll()
        isActive = false
        print("[Overlay] ✅ Black overlay hidden")
    }

    /// Toggle overlay
    func toggleOverlay() {
        if isActive {
            hideOverlay()
        } else {
            showOverlay()
        }
    }

    private func dismiss() {
        DispatchQueue.main.async { [weak self] in
            self?.hideOverlay()
            self?.onDismissed?()
        }
    }

    // MARK: - Private

    private func createOverlayWindow(for screen: NSScreen) -> NSWindow {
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
        window.ignoresMouseEvents = false  // Accept clicks to dismiss
        window.acceptsMouseMovedEvents = false
        window.setFrame(screen.frame, display: true)
        window.isReleasedWhenClosed = false

        // Set dismiss callback on the window
        window.onMouseDown = { [weak self] in
            self?.dismiss()
        }

        window.contentView?.wantsLayer = true
        window.contentView?.layer?.backgroundColor = NSColor.black.cgColor

        return window
    }

    private func isBuiltInScreen(_ screen: NSScreen) -> Bool {
        let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
        return CGDisplayIsBuiltin(screenNumber) != 0
    }

    deinit {
        hideOverlay()
    }
}

// MARK: - Custom NSWindow that captures mouse clicks

class OverlayWindow: NSWindow {
    var onMouseDown: (() -> Void)?

    override var canBecomeKey: Bool { return true }
    override var canBecomeMain: Bool { return true }

    override func mouseDown(with event: NSEvent) {
        onMouseDown?()
    }

    // Also handle right click and other clicks
    override func rightMouseDown(with event: NSEvent) {
        onMouseDown?()
    }

    override func otherMouseDown(with event: NSEvent) {
        onMouseDown?()
    }
}
