import AppKit
import MetalKit
import QuartzCore
import SwiftUI

private final class FileDropView: NSView {
    var openFile: ((URL) -> Void)?

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        fileURL(from: sender) == nil ? [] : .copy
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard let url = fileURL(from: sender), let openFile else { return false }
        openFile(url)
        return true
    }

    private func fileURL(from sender: any NSDraggingInfo) -> URL? {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options)
        guard urls?.count == 1 else { return nil }
        return urls?.first as? URL
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let startupURL: URL?
    private let diagnosticsOnLaunch: Bool
    private let playback = PlaybackController()
    private var launcher: NSWindow?
    private var playbackWindow: PlaybackWindow?
    private var recentMenu: NSMenu?
    private var audioMenu: NSMenu?
    private var chapterMenu: NSMenu?
    private var renderer: StereoRenderer?
    private var openPanel: NSOpenPanel?
    private var keyMonitor: Any?
    private var documentToOpen: URL?

    init(startupURL: URL?, diagnosticsOnLaunch: Bool) {
        self.startupURL = startupURL
        self.diagnosticsOnLaunch = diagnosticsOnLaunch
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            try preparePlayback()
        } catch {
            writeTerminalError(error.localizedDescription)
            let alert = NSAlert(error: error)
            alert.runModal()
            NSApp.terminate(nil)
            return
        }

        let launcher = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 170),
            styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false
        )
        launcher.title = "BenQ3DPlayer"
        launcher.isReleasedWhenClosed = false
        launcher.center()
        let button = NSButton(title: "Abrir película…", target: self, action: #selector(openMovie))
        button.bezelStyle = .rounded
        button.translatesAutoresizingMaskIntoConstraints = false
        let content = FileDropView(frame: launcher.contentView?.bounds ?? .zero)
        content.registerForDraggedTypes([.fileURL])
        content.openFile = { [weak self] url in self?.open(url) }
        content.addSubview(button)
        let openingLabel = NSTextField(labelWithString: "")
        openingLabel.lineBreakMode = .byTruncatingMiddle
        openingLabel.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(openingLabel)
        playback.onOpening = { name in
            openingLabel.stringValue = name.map { "Preparando \($0)…" } ?? ""
        }
        launcher.contentView = content
        NSLayoutConstraint.activate([
            button.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            button.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            openingLabel.topAnchor.constraint(equalTo: button.bottomAnchor, constant: 12),
            openingLabel.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            openingLabel.widthAnchor.constraint(lessThanOrEqualTo: content.widthAnchor, constant: -32)
        ])
        self.launcher = launcher
        installMenus()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKey(event) == true ? nil : event
        }
        launcher.makeKeyAndOrderFront(nil)
        if let url = documentToOpen ?? startupURL { open(url) }
        documentToOpen = nil
        if #available(macOS 14, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first, url.isFileURL else { return }
        if launcher == nil {
            documentToOpen = url
        } else {
            open(url)
        }
    }

    private func preparePlayback() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw NSError(domain: "BenQ3DPlayer", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Metal no está disponible."
            ])
        }
        let screen = Self.playbackScreen
        let screenFrame = screen?.frame ?? NSRect(x: 0, y: 0, width: 640, height: 360)
        let renderer = try StereoRenderer(device: device)
        renderer.showsStatistics = diagnosticsOnLaunch
        if let saved = UserDefaults.standard.string(forKey: "packedVideoLayout"),
           let layout = PackedVideoLayout(rawValue: saved) {
            renderer.layout = layout
        }
        renderer.invertEyes = UserDefaults.standard.object(forKey: "invertEyes") as? Bool ?? true
        let view = MTKView(frame: NSRect(origin: .zero, size: screenFrame.size), device: device)
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColorMake(0, 0, 0, 1)
        view.preferredFramesPerSecond = StereoRenderer.targetFramesPerSecond
        view.enableSetNeedsDisplay = false
        view.autoResizeDrawable = true
        view.autoresizingMask = [.width, .height]
        view.isPaused = true
        view.delegate = renderer
        (view.layer as? CAMetalLayer)?.displaySyncEnabled = true

        let window = PlaybackWindow(
            contentRect: screenFrame, styleMask: [.borderless], backing: .buffered,
            defer: false, screen: screen
        )
        window.contentView = PlaybackSurface(
            videoView: view,
            controls: PlaybackControls(
                playback: playback,
                toggleFullScreen: { [weak self] in self?.toggleProjectionFullScreen() },
                isFullScreen: { [weak window] in window?.isProjectionFullScreen == true }
            )
        )
        window.contentMinSize = NSSize(width: 480, height: 310)
        window.backgroundColor = .black
        window.title = "BenQ3DPlayer"
        window.delegate = self
        window.collectionBehavior = [.fullScreenNone]
        window.acceptsMouseMovedEvents = true
        window.onToggleFullScreen = { [weak self] in self?.toggleProjectionFullScreen() }
        self.renderer = renderer
        self.playbackWindow = window

        playback.onOpen = { [weak self] url, output in
            guard let self, let screen = Self.playbackScreen else { return }
            renderer.setVideoOutput(output)
            window.title = url.lastPathComponent
            if !window.isVisible {
                window.setFullScreen(window.isProjectionFullScreen, on: screen)
                window.contentView?.layoutSubtreeIfNeeded()
                view.drawableSize = view.convertToBacking(view.bounds).size
                window.makeKeyAndOrderFront(nil)
            }
            window.makeKey()
            self.launcher?.orderOut(nil)
            self.remember(url)
            view.isPaused = false
            print("Archivo abierto: \(url.lastPathComponent) | Pantalla: \(screen.localizedName) | Máximo anunciado: \(screen.maximumFramesPerSecond) Hz")
            self.printPosition()
        }
        playback.onClose = { [weak self] in
            view.isPaused = true
            renderer.setVideoOutput(nil)
            window.orderOut(nil)
            self?.launcher?.makeKeyAndOrderFront(nil)
        }
        playback.onMediaOptionsChanged = { [weak self] in self?.updateMediaMenus() }
        playback.onError = { url, error in
            writeTerminalError("No se pudo reproducir «\(url.lastPathComponent)». \(error.localizedDescription)")
            let alert = NSAlert()
            alert.messageText = "No se pudo reproducir «\(url.lastPathComponent)»"
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            alert.runModal()
        }
    }

    private static var playbackScreen: NSScreen? {
        if let preferred = UserDefaults.standard.string(forKey: "playbackScreen"),
           let screen = NSScreen.screens.first(where: { $0.localizedName == preferred }) {
            return screen
        }
        return NSScreen.screens.first {
            $0.localizedName.localizedCaseInsensitiveContains("benq")
        } ?? NSScreen.main
    }

    private func installMenus() {
        let bar = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Salir de BenQ3DPlayer", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        bar.addItem(appItem)

        let fileItem = NSMenuItem()
        let fileMenu = NSMenu(title: "Archivo")
        let open = fileMenu.addItem(withTitle: "Abrir película…", action: #selector(openMovie), keyEquivalent: "o")
        open.target = self
        let recent = NSMenu(title: "Recientes")
        let recentItem = NSMenuItem(title: recent.title, action: nil, keyEquivalent: "")
        recentItem.submenu = recent
        fileMenu.addItem(recentItem)
        recentMenu = recent
        updateRecentMenu()
        fileItem.submenu = fileMenu
        bar.addItem(fileItem)

        let stereoItem = NSMenuItem()
        let stereoMenu = NSMenu(title: "Imagen")
        for layout in PackedVideoLayout.allCases {
            let item = stereoMenu.addItem(withTitle: layout.title, action: #selector(selectLayout(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = layout.rawValue
            item.state = renderer?.layout == layout ? .on : .off
        }
        stereoMenu.addItem(.separator())
        for (title, action, key) in [
            ("Reducir convergencia", #selector(reduceConvergence), "["),
            ("Aumentar convergencia", #selector(increaseConvergence), "]"),
            ("Restablecer convergencia", #selector(resetConvergence), "0")
        ] {
            stereoMenu.addItem(withTitle: title, action: action, keyEquivalent: key).target = self
        }
        let screenMenu = NSMenu(title: "Pantalla de salida")
        let screensItem = NSMenuItem(title: screenMenu.title, action: nil, keyEquivalent: "")
        screensItem.submenu = screenMenu
        addScreenChoice(to: screenMenu, title: "Automática", name: nil)
        for screen in NSScreen.screens {
            addScreenChoice(to: screenMenu, title: screen.localizedName, name: screen.localizedName)
        }
        stereoMenu.addItem(screensItem)
        stereoItem.submenu = stereoMenu
        bar.addItem(stereoItem)

        let playbackItem = NSMenuItem()
        let playbackMenu = NSMenu(title: "Reproducción")
        playbackMenu.addItem(withTitle: "Controles…", action: #selector(showControls), keyEquivalent: "t").target = self
        let fullScreen = playbackMenu.addItem(
            withTitle: "Alternar pantalla completa", action: #selector(toggleProjectionFullScreen), keyEquivalent: "f"
        )
        fullScreen.keyEquivalentModifierMask = [.control, .command]
        fullScreen.target = self
        let audio = NSMenu(title: "Audio")
        let chapters = NSMenu(title: "Capítulos")
        for submenu in [audio, chapters] {
            let item = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: "")
            item.submenu = submenu
            playbackMenu.addItem(item)
        }
        audioMenu = audio
        chapterMenu = chapters
        playbackItem.submenu = playbackMenu
        bar.addItem(playbackItem)
        NSApp.mainMenu = bar
    }

    private func updateMediaMenus() {
        audioMenu?.removeAllItems()
        for (index, name) in playback.audioChoices.enumerated() {
            let item = audioMenu?.addItem(withTitle: name, action: #selector(selectAudio(_:)), keyEquivalent: "")
            item?.target = self
            item?.tag = index
            item?.state = playback.selectedAudioIndex == index ? .on : .off
        }
        chapterMenu?.removeAllItems()
        for (index, chapter) in playback.chapters.enumerated() {
            let item = chapterMenu?.addItem(withTitle: chapter.title, action: #selector(selectChapter(_:)), keyEquivalent: "")
            item?.target = self
            item?.tag = index
        }
    }

    @objc private func selectAudio(_ sender: NSMenuItem) {
        playback.selectAudio(at: sender.tag)
    }

    @objc private func selectChapter(_ sender: NSMenuItem) {
        guard playback.chapters.indices.contains(sender.tag) else { return }
        playback.jump(to: playback.chapters[sender.tag].seconds)
    }

    private func remember(_ url: URL) {
        let defaults = UserDefaults.standard
        let recent = defaults.stringArray(forKey: "recentMovies") ?? []
        defaults.set(Array(([url.path] + recent.filter { $0 != url.path }).prefix(8)), forKey: "recentMovies")
        updateRecentMenu()
    }

    private func updateRecentMenu() {
        guard let recentMenu else { return }
        recentMenu.removeAllItems()
        for path in UserDefaults.standard.stringArray(forKey: "recentMovies") ?? [] {
            let item = recentMenu.addItem(
                withTitle: URL(fileURLWithPath: path).lastPathComponent,
                action: #selector(openRecent(_:)), keyEquivalent: ""
            )
            item.target = self
            item.representedObject = path
            item.toolTip = path
        }
    }

    @objc private func openRecent(_ item: NSMenuItem) {
        if let path = item.representedObject as? String { open(URL(fileURLWithPath: path)) }
    }

    private func addScreenChoice(to menu: NSMenu, title: String, name: String?) {
        let item = menu.addItem(withTitle: title, action: #selector(selectScreen(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = name
        item.state = UserDefaults.standard.string(forKey: "playbackScreen") == name ? .on : .off
    }

    @objc private func selectScreen(_ sender: NSMenuItem) {
        UserDefaults.standard.set(sender.representedObject, forKey: "playbackScreen")
        for item in sender.menu?.items ?? [] { item.state = item === sender ? .on : .off }
        if let window = playbackWindow, window.isVisible, let screen = Self.playbackScreen {
            window.setFullScreen(window.isProjectionFullScreen, on: screen)
        }
    }

    @objc private func toggleProjectionFullScreen() {
        guard let window = playbackWindow, window.isVisible,
              let screen = Self.playbackScreen else { return }
        window.setFullScreen(!window.isProjectionFullScreen, on: screen)
        window.makeKeyAndOrderFront(nil)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard sender === playbackWindow else { return true }
        playback.close()
        return false
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        playbackWindow?.refreshPresentation()
    }

    func applicationDidResignActive(_ notification: Notification) {
        playbackWindow?.refreshPresentation()
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        guard let window = playbackWindow, window.isVisible,
              let screen = Self.playbackScreen else { return }
        window.setFullScreen(window.isProjectionFullScreen, on: screen)
    }

    @objc private func showControls() {
        playbackWindow?.revealControls()
    }

    @objc private func selectLayout(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              let layout = PackedVideoLayout(rawValue: id) else { return }
        renderer?.layout = layout
        UserDefaults.standard.set(id, forKey: "packedVideoLayout")
        for item in sender.menu?.items ?? [] {
            item.state = item === sender ? .on : .off
        }
    }

    @objc private func reduceConvergence() { renderer?.adjustConvergence(by: -0.0025) }
    @objc private func increaseConvergence() { renderer?.adjustConvergence(by: 0.0025) }
    @objc private func resetConvergence() { renderer?.resetConvergence() }

    @objc private func openMovie() {
        if let openPanel {
            openPanel.makeKeyAndOrderFront(nil)
            return
        }

        let panel = NSOpenPanel()
        panel.title = "Abrir película Half SBS"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        openPanel = panel
        panel.begin { [weak self] result in
            guard let self else { return }
            self.openPanel = nil
            if result == .OK, let url = panel.url {
                self.open(url)
            }
        }
    }

    private func open(_ url: URL) {
        print("Abriendo: \(url.path)")
        playback.open(url)
    }

    private func printPosition() {
        if let position = playback.position { print(position.status) }
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        guard openPanel == nil, NSApp.modalWindow == nil,
              event.window === launcher || event.window === playbackWindow else {
            return false
        }
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if event.keyCode == 123 || event.keyCode == 124 {
            let step: Double
            switch modifiers {
            case []: step = 10
            case .option: step = 60
            case .shift: step = 300
            default: return false
            }
            playback.skip(seconds: event.keyCode == 123 ? -step : step)
            return true
        }
        guard modifiers.isEmpty else { return false }

        switch event.keyCode {
        case 53:
            if !event.isARepeat {
                if playbackWindow?.isProjectionFullScreen == true, playbackWindow?.isVisible == true {
                    toggleProjectionFullScreen()
                } else if playback.hasMedia {
                    playback.close()
                } else {
                    NSApp.terminate(nil)
                }
            }
        case 125: playback.adjustVolume(by: -0.1)
        case 126: playback.adjustVolume(by: 0.1)
        default:
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "o": if !event.isARepeat { openMovie() }
            case "f": if !event.isARepeat { toggleProjectionFullScreen() }
            case " ": if !event.isARepeat { playback.togglePlayback() }
            case "i":
                if !event.isARepeat, let renderer {
                    renderer.invertEyes.toggle()
                    UserDefaults.standard.set(renderer.invertEyes, forKey: "invertEyes")
                }
            case "m": if !event.isARepeat { playback.toggleMute() }
            case "t":
                if !event.isARepeat {
                    showControls()
                    printPosition()
                }
            case "d":
                if !event.isARepeat, let renderer {
                    renderer.showsStatistics.toggle()
                    print(renderer.showsStatistics ? "Estadísticas activadas" : "Estadísticas desactivadas")
                }
            default: return false
            }
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        playback.close()
    }
}

@main
struct BenQ3DPlayer {
    @MainActor
    static func main() {
        let arguments = CommandLine.arguments.dropFirst()
        if arguments == ["--help"] {
            print("Uso: BenQ3DPlayer [--diagnostics] [ruta-de-la-película]")
            return
        }
        let diagnosticsOnLaunch = arguments.first == "--diagnostics"
        let paths = diagnosticsOnLaunch ? arguments.dropFirst() : arguments
        guard paths.count <= 1, paths.first?.hasPrefix("--") != true else {
            writeTerminalError("Uso: BenQ3DPlayer [--diagnostics] [ruta-de-la-película]")
            return
        }
        let startupURL = paths.first.map { URL(fileURLWithPath: $0) }
        let app = NSApplication.shared
        let delegate = AppDelegate(startupURL: startupURL, diagnosticsOnLaunch: diagnosticsOnLaunch)
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}

private func writeTerminalError(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}
