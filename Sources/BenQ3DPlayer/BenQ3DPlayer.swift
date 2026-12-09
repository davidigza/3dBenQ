
import AppKit
import MetalKit
import QuartzCore


final class StereoRenderer: NSObject, MTKViewDelegate {

    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private var frame: UInt64 = 0

    // Orden de ojos confirmado en nuestra prueba.
    private let invertEyes = true

    private let disparity: Float = 0.015

    struct Uniforms {
        var eye: Float
        var disparity: Float
    }

    init(device: MTLDevice) {

        queue = device.makeCommandQueue()!

        let source = """
        #include <metal_stdlib>
        using namespace metal;

        struct Uniforms {
            float eye;
            float disparity;
        };

        struct VertexOut {
            float4 position [[position]];
            float2 uv;
        };

        vertex VertexOut vertexMain(
            uint id [[vertex_id]]
        ) {
            float2 positions[3] = {
                float2(-1.0, -1.0),
                float2( 3.0, -1.0),
                float2(-1.0,  3.0)
            };

            VertexOut out;
            out.position = float4(
                positions[id], 0.0, 1.0
            );
            out.uv = positions[id];

            return out;
        }

        fragment float4 fragmentMain(
            VertexOut in [[stage_in]],
            constant Uniforms &u [[buffer(0)]]
        ) {
            float2 p = in.uv;

            // Corregir proporciones para 16:9.
            p.x *= 16.0 / 9.0;

            float shift = u.eye * u.disparity;

            float3 color = float3(
                0.055, 0.065, 0.085
            );

            // Referencia: plano de pantalla.
            if (abs(p.x) < 0.002 ||
                abs(p.y) < 0.002) {
                color = float3(0.15);
            }

            // Azul: delante de la pantalla.
            float2 blueCenter = float2(
                -0.75 + shift, 0.0
            );

            if (length(p - blueCenter) < 0.20) {
                color = float3(
                    0.15, 0.40, 0.75
                );
            }

            // Verde: plano de pantalla.
            float2 green = abs(p);

            if (green.x < 0.18 &&
                green.y < 0.18) {
                color = float3(
                    0.12, 0.55, 0.25
                );
            }

            // Naranja: detrás de la pantalla.
            float2 orangeCenter = float2(
                0.75 - shift, 0.0
            );

            float2 orange = abs(
                p - orangeCenter
            );

            if (orange.x < 0.18 &&
                orange.y < 0.18) {
                color = float3(
                    0.75, 0.35, 0.10
                );
            }

            return float4(color, 1.0);
        }
        """

        let library = try! device.makeLibrary(
            source: source,
            options: nil
        )

        let descriptor = MTLRenderPipelineDescriptor()

        descriptor.vertexFunction =
            library.makeFunction(name: "vertexMain")

        descriptor.fragmentFunction =
            library.makeFunction(name: "fragmentMain")

        descriptor.colorAttachments[0].pixelFormat =
            .bgra8Unorm

        pipeline = try! device.makeRenderPipelineState(
            descriptor: descriptor
        )

        super.init()
    }

    func mtkView(
        _ view: MTKView,
        drawableSizeWillChange size: CGSize
    ) {}

    func draw(in view: MTKView) {

        guard let descriptor =
                  view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let buffer = queue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(
                  descriptor: descriptor
              )
        else { return }

        var leftEye = frame % 2 == 0

        if invertEyes {
            leftEye.toggle()
        }

        var uniforms = Uniforms(
            eye: leftEye ? 1.0 : -1.0,
            disparity: disparity
        )

        encoder.setRenderPipelineState(pipeline)

        encoder.setFragmentBytes(
            &uniforms,
            length: MemoryLayout<Uniforms>.stride,
            index: 0
        )

        encoder.drawPrimitives(
            type: .triangle,
            vertexStart: 0,
            vertexCount: 3
        )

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
