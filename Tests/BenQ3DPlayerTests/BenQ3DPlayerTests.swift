import AVFoundation
import CoreVideo
import QuartzCore
import Foundation
import Metal
import Testing
@testable import BenQ3DPlayer

@Test func halfSBSFillsMatchingScreen() {
    let viewport = StereoRenderer.fittedViewport(width: 1920, height: 1080, aspect: 1920.0 / 1080)
    #expect(viewport.originX == 0)
    #expect(viewport.originY == 0)
    #expect(viewport.width == 1920)
    #expect(viewport.height == 1080)
}

@Test func cinematicHalfSBSCentersHorizontalBars() {
    let viewport = StereoRenderer.fittedViewport(width: 1920, height: 1080, aspect: 1920.0 / 1040)
    #expect(viewport.originX == 0)
    #expect(abs(viewport.originY - 20) < 0.001)
    #expect(viewport.width == 1920)
    #expect(abs(viewport.height - 1040) < 0.001)
}

@Test func narrowerHalfSBSCentersVerticalBars() {
    let viewport = StereoRenderer.fittedViewport(width: 1920, height: 1080, aspect: 4.0 / 3)
    #expect(viewport.originX == 240)
    #expect(viewport.originY == 0)
    #expect(viewport.width == 1440)
    #expect(viewport.height == 1080)
}

@Test func seeksClampToMediaDuration() {
    #expect(PlaybackController.skipTarget(current: 3, offset: -10, duration: 60) == 0)
    #expect(PlaybackController.skipTarget(current: 55, offset: 10, duration: 60) == 60)
    #expect(PlaybackController.skipTarget(current: 20, offset: -10, duration: 60) == 10)
    #expect(PlaybackController.skipTarget(current: 20, offset: 10, duration: 60) == 30)
    #expect(PlaybackController.skipTarget(current: 20, offset: 10, duration: .infinity) == nil)
    #expect(PlaybackController.skipTarget(current: .nan, offset: 10, duration: 60) == nil)
}

@MainActor
@Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil, "Requiere un dispositivo Metal accesible"))
func metalPipelineBuilds() throws {
    let device = try #require(MTLCreateSystemDefaultDevice())
    _ = try StereoRenderer(device: device)
}

@MainActor
@Test(.timeLimit(.minutes(1)))
func reportsInvalidFilesAndCanOpenAfterAnError() async throws {
    let fixture = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("stereo_test_120hz.mp4")
    try #require(FileManager.default.fileExists(atPath: fixture.path))
    let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let playback = PlaybackController()
    defer { playback.close() }
    enum Event: Equatable {
        case opened(URL)
        case failed(URL)
    }
    let events = AsyncStream<Event>.makeStream()
    playback.onError = { url, _ in events.continuation.yield(.failed(url)) }
    playback.onOpen = { url, _ in events.continuation.yield(.opened(url)) }
    var iterator = events.stream.makeAsyncIterator()

    playback.open(missing)
    #expect(await iterator.next() == .failed(missing))
    #expect(!playback.hasMedia)

    playback.open(fixture)
    #expect(await iterator.next() == .opened(fixture))
    try #require(playback.hasMedia)

    playback.open(missing)
    #expect(await iterator.next() == .failed(missing))
    #expect(playback.hasMedia)

    playback.close()
    #expect(!playback.hasMedia)
}

@MainActor
@Test(.timeLimit(.minutes(1)))
func openedVideoDeliversFirstFrame() async throws {
    let fixture = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("stereo_test_120hz.mp4")
    let playback = PlaybackController()
    defer { playback.close() }
    var output: AVPlayerItemVideoOutput?
    var lastTime: CMTime?
    playback.onError = { _, error in Issue.record("Error al reproducir: \(error)") }
    playback.onOpen = { _, videoOutput in output = videoOutput }

    playback.open(fixture)
    let deadline = CACurrentMediaTime() + 5
    while CACurrentMediaTime() < deadline {
        if let output {
            let time = output.itemTime(forHostTime: CACurrentMediaTime())
            lastTime = time
            if time.isNumeric, output.hasNewPixelBuffer(forItemTime: time),
               let frame = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil) {
                #expect(CVPixelBufferGetWidth(frame) == 1920)
                #expect(CVPixelBufferGetHeight(frame) == 1080)
                return
            }
        }
        try await Task.sleep(for: .milliseconds(16))
    }
    Issue.record("AVFoundation no entregó el primer fotograma (itemTime: \(String(describing: lastTime)))")
}
