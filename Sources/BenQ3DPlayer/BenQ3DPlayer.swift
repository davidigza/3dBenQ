
import AppKit
import MetalKit
import QuartzCore
import AVFoundation
import CoreVideo



final class StereoRenderer: NSObject, MTKViewDelegate {

    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState

    private let player: AVPlayer
    private let videoOutput: AVPlayerItemVideoOutput

    private var textureCache: CVMetalTextureCache?
    private var currentVideoTexture: CVMetalTexture?

    private var frame: UInt64 = 0

    // Orden observado en nuestro BenQ.
    private var invertEyes = true

    private var lastReport = CACurrentMediaTime()
    private var renderedFrames = 0
    private var decodedFrames = 0

    struct Uniforms {
        var eye: Float
    }

    init(device: MTLDevice) {

        queue = device.makeCommandQueue()!

        // MARK: - Video

        let url = FileManager.default
            .homeDirectoryForCurrentUser
            .appendingPathComponent(
                "Documents/BenQ3DPlayer/Assets/despicable_me_3d_test.mp4"
            )

        guard FileManager.default.fileExists(
            atPath: url.path
        ) else {
            fatalError("Video no encontrado: \(url.path)")
        }

        let item = AVPlayerItem(url: url)

        videoOutput = AVPlayerItemVideoOutput(
            pixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String:
                    kCVPixelFormatType_32BGRA,

                kCVPixelBufferMetalCompatibilityKey as String:
                    true
            ]
        )

        item.add(videoOutput)

        player = AVPlayer(playerItem: item)
        player.actionAtItemEnd = .pause

        // MARK: - Metal

        var cache: CVMetalTextureCache?

        let status = CVMetalTextureCacheCreate(
            kCFAllocatorDefault,
            nil,
            device,
            nil,
            &cache
        )

        guard status == kCVReturnSuccess else {
            fatalError("Error creando Metal Texture Cache")
        }

        textureCache = cache

        let source = """
        #include <metal_stdlib>
        using namespace metal;

        struct Uniforms {
            float eye;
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

            float2 p = positions[id];

            out.position = float4(p, 0.0, 1.0);

            out.uv = float2(
                (p.x + 1.0) * 0.5,
                (1.0 - p.y) * 0.5
            );

            return out;
        }

        fragment float4 fragmentMain(
            VertexOut in [[stage_in]],
            texture2d<float> video [[texture(0)]],
            constant Uniforms &u [[buffer(0)]]
        ) {

            constexpr sampler videoSampler(
                address::clamp_to_edge,
                filter::linear
            );

            float2 uv = in.uv;

            // Seleccionar mitad izquierda o derecha.
            float halfWidth = float(video.get_width()) * 0.5;

            float pixelX =
                u.eye * halfWidth +
                0.5 +
                uv.x * (halfWidth - 1.0);

            uv.x = pixelX / float(video.get_width());

            return video.sample(videoSampler, uv);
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

        print("BenQ3DPlayer - SBS Playback Engine")
        print("Archivo: \(url.path)")
        print("Inversion de ojos: \(invertEyes)")

        player.play()
    }

    // MARK: - Video texture

    private func updateVideoTexture() {

        let hostTime = CACurrentMediaTime()

        let itemTime = videoOutput.itemTime(
            forHostTime: hostTime
        )

        guard videoOutput.hasNewPixelBuffer(
            forItemTime: itemTime
        ) else {
            return
        }

        guard let pixelBuffer =
            videoOutput.copyPixelBuffer(
                forItemTime: itemTime,
                itemTimeForDisplay: nil
            )
        else {
            return
        }

        guard let cache = textureCache else {
            return
        }

        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)

        var cvTexture: CVMetalTexture?

        let status = CVMetalTextureCacheCreateTextureFromImage(
            kCFAllocatorDefault,
            cache,
            pixelBuffer,
            nil,
            .bgra8Unorm,
            width,
            height,
            0,
            &cvTexture
        )

        guard status == kCVReturnSuccess,
              let cvTexture
        else {
            return
        }

        currentVideoTexture = cvTexture

        decodedFrames += 1
    }

    // MARK: - MTKView

    func mtkView(
        _ view: MTKView,
        drawableSizeWillChange size: CGSize
    ) {}

    func draw(in view: MTKView) {

        // Actualizar el video solamente al comenzar
        // una nueva pareja estereoscopica.
        if frame % 2 == 0 || currentVideoTexture == nil {
            updateVideoTexture()
        }

        guard let retainedTexture = currentVideoTexture,
              let texture = CVMetalTextureGetTexture(
                  retainedTexture
              ),
              let descriptor = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let buffer = queue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(
                  descriptor: descriptor
              )
        else {
            return
        }

        var leftEye = frame % 2 == 0

        if invertEyes {
            leftEye.toggle()
        }

        var uniforms = Uniforms(
            eye: leftEye ? 0.0 : 1.0
        )

        encoder.setRenderPipelineState(pipeline)

        encoder.setFragmentTexture(
            texture,
            index: 0
        )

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

        // Mantener viva la textura mientras trabaja la GPU.
        buffer.addCompletedHandler { [retainedTexture] _ in
            withExtendedLifetime(retainedTexture) {}
        }

        buffer.present(drawable)
        buffer.commit()

        frame += 1
        renderedFrames += 1

        reportPerformance()
    }

    // MARK: - Diagnostics

    private func reportPerformance() {

        let now = CACurrentMediaTime()
        let elapsed = now - lastReport

        guard elapsed >= 1.0 else {
            return
        }

        let renderFPS =
            Double(renderedFrames) / elapsed

        let videoFPS =
            Double(decodedFrames) / elapsed

        print(
            String(
                format: "Metal: %.1f FPS | Video: %.1f FPS | Frame: %llu",
                renderFPS,
                videoFPS,
                frame
            )
        )

        renderedFrames = 0
        decodedFrames = 0
        lastReport = now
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
