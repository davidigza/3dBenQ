import AVFoundation
import CoreVideo
import MetalKit
import QuartzCore

private enum RendererError: LocalizedError {
    case commandQueue, textureCache

    var errorDescription: String? {
        switch self {
        case .commandQueue: "No se pudo crear la cola de Metal."
        case .textureCache: "No se pudo crear la caché de texturas de vídeo."
        }
    }
}

// La GPU conserva esta referencia hasta completar el comando. El callback
// solo prolonga su vida y nunca accede al contenido del CVMetalTexture.
private struct VideoFrame: @unchecked Sendable {
    let texture: CVMetalTexture
    let aspect: Double
}

@MainActor
final class StereoRenderer: NSObject, MTKViewDelegate {
    private struct SamplingUniforms {
        var crop: SIMD4<Float>
        var offsetX: Float
    }

    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let textureCache: CVMetalTextureCache

    private var videoOutput: AVPlayerItemVideoOutput?
    private var currentFrame: VideoFrame?
    private var frame: UInt64 = 0

    // Orden observado en la instalación de referencia del BenQ.
    var invertEyes = true
    private var pairInverted = true
    var layout: PackedVideoLayout = .halfSBS
    private var pairLayout: PackedVideoLayout = .halfSBS
    private var convergence: Float = 0
    private var pairConvergence: Float = 0

    func adjustConvergence(by change: Float) {
        convergence = min(max(convergence + change, -0.05), 0.05)
    }

    func resetConvergence() {
        convergence = 0
    }
    static let targetFramesPerSecond = 120

    var showsStatistics = false {
        didSet { restartDiagnostics() }
    }

    private var presentationMonitor: PresentationMonitor?

    private var lastReport = CACurrentMediaTime()
    private var submittedFrames = 0
    private var acquiredFrames = 0
    private var drawCallbacks = 0
    private var lastTextureError: CVReturn?

    init(device: MTLDevice) throws {
        guard let queue = device.makeCommandQueue() else {
            throw RendererError.commandQueue
        }
        self.queue = queue

        var cache: CVMetalTextureCache?
        let status = CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, device, nil, &cache)
        guard status == kCVReturnSuccess, let cache else {
            throw RendererError.textureCache
        }
        textureCache = cache

        let source = """
        #include <metal_stdlib>
        using namespace metal;

        struct Uniforms {
            float4 crop;
            float offsetX;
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

            float2 position = in.uv + float2(u.offsetX, 0);
            if (position.x < 0 || position.x > 1) {
                return float4(0, 0, 0, 1);
            }

            // Keep bilinear sampling within the centers of the eye's pixels.
            float2 textureSize = float2(video.get_width(), video.get_height());
            float2 start = u.crop.xy * textureSize + 0.5;
            float2 extent = u.crop.zw * textureSize - 1;
            float2 uv = (start + position * extent) / textureSize;

            return video.sample(videoSampler, uv);
        }
        """

        let library = try device.makeLibrary(source: source, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "vertexMain")
        descriptor.fragmentFunction = library.makeFunction(name: "fragmentMain")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        super.init()
    }

    func setVideoOutput(_ output: AVPlayerItemVideoOutput?) {
        videoOutput = output
        currentFrame = nil
        lastTextureError = nil
        CVMetalTextureCacheFlush(textureCache, 0)
        restartDiagnostics()
    }

    private func acquireVideoFrame() {
        guard let videoOutput else { return }
        let itemTime = videoOutput.itemTime(forHostTime: CACurrentMediaTime())
        guard videoOutput.hasNewPixelBuffer(forItemTime: itemTime),
              let pixelBuffer = videoOutput.copyPixelBuffer(
                  forItemTime: itemTime, itemTimeForDisplay: nil
              ) else {
            return
        }

        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        var texture: CVMetalTexture?
        let status = CVMetalTextureCacheCreateTextureFromImage(
            kCFAllocatorDefault, textureCache, pixelBuffer, nil,
            .bgra8Unorm, width, height, 0, &texture
        )
        guard status == kCVReturnSuccess, let texture else {
            lastTextureError = status
            return
        }
        lastTextureError = nil

        let displaySize = CVImageBufferGetDisplaySize(pixelBuffer)
        let aspect = displaySize.width > 0 && displaySize.height > 0
            ? Double(displaySize.width / displaySize.height)
            : Double(width) / Double(height)
        currentFrame = VideoFrame(texture: texture, aspect: aspect)
        acquiredFrames += 1
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        drawCallbacks += 1
        let startsPair = frame.isMultiple(of: 2)
        if startsPair {
            pairInverted = invertEyes
            pairLayout = layout
            pairConvergence = convergence
            acquireVideoFrame()
        }
        defer { reportPerformance(view.drawableSize) }

        guard let descriptor = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let buffer = queue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: descriptor) else {
            return
        }

        var presentedEye: StereoEye?
        if let currentFrame, let texture = CVMetalTextureGetTexture(currentFrame.texture) {
            let viewport = Self.fittedViewport(
                width: drawable.texture.width, height: drawable.texture.height,
                aspect: currentFrame.aspect * pairLayout.aspectMultiplier
            )
            let eye: StereoEye = startsPair != pairInverted ? .left : .right
            presentedEye = pairLayout == .mono ? nil : eye
            var uniforms = SamplingUniforms(
                crop: pairLayout.crop(for: eye),
                offsetX: pairLayout == .mono ? 0 : (eye == .left ? pairConvergence : -pairConvergence)
            )
            encoder.setViewport(viewport)
            encoder.setRenderPipelineState(pipeline)
            encoder.setFragmentTexture(texture, index: 0)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<SamplingUniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            buffer.addCompletedHandler { [currentFrame] _ in
                withExtendedLifetime(currentFrame) {}
            }
        }

        encoder.endEncoding()
        if let presentationMonitor {
            drawable.addPresentedHandler { [presentationMonitor, presentedEye] drawable in
                presentationMonitor.record(time: drawable.presentedTime, eye: presentedEye)
            }
        }
        buffer.present(drawable)
        buffer.commit()
        frame &+= 1
        submittedFrames += 1
    }

    nonisolated static func fittedViewport(width: Int, height: Int, aspect: Double) -> MTLViewport {
        let drawableWidth = Double(width)
        let drawableHeight = Double(height)
        let fittedWidth = min(drawableWidth, drawableHeight * aspect)
        let fittedHeight = min(drawableHeight, drawableWidth / aspect)
        return MTLViewport(
            originX: (drawableWidth - fittedWidth) / 2,
            originY: (drawableHeight - fittedHeight) / 2,
            width: fittedWidth, height: fittedHeight, znear: 0, zfar: 1
        )
    }

    private func restartDiagnostics() {
        presentationMonitor = showsStatistics ? PresentationMonitor() : nil
        resetStatistics()
    }

    private func resetStatistics() {
        lastReport = CACurrentMediaTime()
        submittedFrames = 0
        acquiredFrames = 0
        drawCallbacks = 0
    }

    private func reportPerformance(_ drawableSize: CGSize) {
        guard showsStatistics else { return }
        let elapsed = CACurrentMediaTime() - lastReport
        guard elapsed >= 1 else { return }
        print(String(
            format: "MTKView: %.1f/s | Metal enviados: %.1f FPS | Texturas adquiridas: %.1f FPS | Drawable: %.0f × %.0f",
            Double(drawCallbacks) / elapsed, Double(submittedFrames) / elapsed,
            Double(acquiredFrames) / elapsed, drawableSize.width, drawableSize.height
        ))
        if let presentationMonitor {
            let snapshot = presentationMonitor.snapshot(
                expectedInterval: 1 / Double(Self.targetFramesPerSecond)
            )
            print(snapshot.report(elapsed: elapsed))
        }
        if let lastTextureError { print("Error de textura CoreVideo: \(lastTextureError)") }
        resetStatistics()
    }
}
