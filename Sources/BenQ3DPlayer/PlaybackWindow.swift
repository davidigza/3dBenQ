import AppKit

final class PlaybackWindow: NSWindow {
    private static let windowedStyle: NSWindow.StyleMask = [.titled, .closable, .resizable, .miniaturizable]
    private var windowedFrame: NSRect?
    private var controlsTask: Task<Void, Never>?
    private var surface: PlaybackSurface? { contentView as? PlaybackSurface }

    private(set) var isProjectionFullScreen = true
    var onToggleFullScreen: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    func setFullScreen(_ fullScreen: Bool, on screen: NSScreen) {
        if !isProjectionFullScreen, fullScreen { windowedFrame = frame }
        if fullScreen != isProjectionFullScreen {
            isProjectionFullScreen = fullScreen
            styleMask = fullScreen ? .borderless : Self.windowedStyle
            if !fullScreen, let zoom = standardWindowButton(.zoomButton) {
                zoom.target = self
                zoom.action = #selector(toggleFromWindowButton)
            }
        }
        let target = fullScreen
            ? screen.frame
            : Self.windowFrame(in: screen.visibleFrame, preferred: windowedFrame)
        setFrame(target, display: isVisible, animate: false)
        if !fullScreen { windowedFrame = target }
        refreshPresentation()
    }

    @objc private func toggleFromWindowButton() {
        onToggleFullScreen?()
    }

    override func becomeKey() {
        super.becomeKey()
        refreshPresentation()
    }

    override func resignKey() {
        super.resignKey()
        refreshPresentation()
    }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .mouseMoved, .leftMouseDown, .leftMouseDragged, .leftMouseUp:
            if event.type == .leftMouseDown, event.clickCount == 2,
               contentView?.frame.contains(event.locationInWindow) == true,
               surface?.containsControls(at: event.locationInWindow) != true {
                onToggleFullScreen?()
                return
            }
            revealControls()
        default:
            break
        }
        super.sendEvent(event)
    }

    func refreshPresentation() {
        let immersive = isProjectionFullScreen && isKeyWindow && NSApp.isActive
        let options: NSApplication.PresentationOptions = immersive ? [.autoHideDock, .autoHideMenuBar] : []
        if NSApp.presentationOptions != options { NSApp.presentationOptions = options }

        controlsTask?.cancel()
        NSCursor.setHiddenUntilMouseMoves(false)
        if immersive {
            revealControls()
        } else {
            surface?.showControls(false, fullScreen: isProjectionFullScreen)
        }
    }

    func revealControls() {
        guard isVisible else { return }
        surface?.showControls(true, fullScreen: isProjectionFullScreen)
        controlsTask?.cancel()
        guard isProjectionFullScreen, isKeyWindow else { return }
        NSCursor.setHiddenUntilMouseMoves(false)
        controlsTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(3))
            } catch {
                return
            }
            guard let self, self.isKeyWindow, NSApp.isActive, self.isProjectionFullScreen else { return }
            let pointer = NSEvent.mouseLocation
            guard self.surface?.containsControls(at: self.convertPoint(fromScreen: pointer)) != true else { return }
            self.surface?.showControls(false, fullScreen: true)
            if self.frame.contains(pointer) { NSCursor.setHiddenUntilMouseMoves(true) }
        }
    }

    nonisolated static func windowFrame(in visible: NSRect, preferred: NSRect?) -> NSRect {
        let proposed = preferred ?? NSRect(
            x: visible.midX - visible.width * 0.375, y: visible.midY - visible.height * 0.375,
            width: visible.width * 0.75, height: visible.height * 0.75
        )
        let width = min(proposed.width, visible.width)
        let height = min(proposed.height, visible.height)
        let origin = NSPoint(
            x: min(max(proposed.minX, visible.minX), visible.maxX - width),
            y: min(max(proposed.minY, visible.minY), visible.maxY - height)
        )
        return NSRect(origin: origin, size: NSSize(width: width, height: height))
    }
}
