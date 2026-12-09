
import AppKit
import MetalKit
import QuartzCore

final class StereoRenderer: NSObject, MTKViewDelegate {

    private let queue: MTLCommandQueue
    private var frame: UInt64 = 0

    init(device: MTLDevice) {
        queue = device.makeCommandQueue()!
        super.init()
    }

    func mtkView(
        _ view: MTKView,
        drawableSizeWillChange size: CGSize
    ) {}

    func draw(in view: MTKView) {

        guard let drawable = view.currentDrawable,
              let descriptor = view.currentRenderPassDescriptor,
              let buffer = queue.makeCommandBuffer()
        else { return }

        let leftEye = frame % 2 == 0

        descriptor.colorAttachments[0].clearColor =
            leftEye
            ? MTLClearColorMake(0.35, 0.05, 0.05, 1)
            : MTLClearColorMake(0.05, 0.35, 0.05, 1)

        guard let encoder = buffer.makeRenderCommandEncoder(
            descriptor: descriptor
        ) else { return }

        encoder.endEncoding()

        buffer.present(drawable)
        buffer.commit()

        frame += 1
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private var window: NSWindow!
    private var renderer: StereoRenderer!

    func applicationDidFinishLaunching(
        _ notification: Notification
    ) {

        guard let device = MTLCreateSystemDefaultDevice()
        else {
            fatalError("Metal no disponible")
        }

        let screen = NSScreen.screens.first {
            $0.localizedName.lowercased().contains("benq")
        } ?? NSScreen.main!

        print("Pantalla: \(screen.localizedName)")
        print("Frecuencia máxima: \(screen.maximumFramesPerSecond) Hz")

        let view = MTKView(
            frame: NSRect(
                origin: .zero,
                size: screen.frame.size
            ),
            device: device
        )

        view.preferredFramesPerSecond = 120
        view.enableSetNeedsDisplay = false
        view.isPaused = false

        if let layer = view.layer as? CAMetalLayer {
            layer.displaySyncEnabled = true
        }

        renderer = StereoRenderer(device: device)
        view.delegate = renderer

        window = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )

        window.contentView = view
        window.setFrame(screen.frame, display: true)
        window.makeKeyAndOrderFront(nil)

        NSEvent.addLocalMonitorForEvents(
            matching: .keyDown
        ) { event in
            if event.keyCode == 53 {
                NSApplication.shared.terminate(nil)
                return nil
            }
            return event
        }

        NSApplication.shared.activate(
            ignoringOtherApps: true
        )
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()

app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
