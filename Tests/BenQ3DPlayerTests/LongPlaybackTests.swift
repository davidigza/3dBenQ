import AVFoundation
import Foundation
import QuartzCore
import Testing
@testable import BenQ3DPlayer

@Test func playbackPositionFormatsFeatureLengthTime() {
    let position = PlaybackPosition(elapsed: 3_661.75, duration: 5_700)
    #expect(position.status == "01:01:01 / 01:35:00 | Restante: 00:33:58")
}

@MainActor
@Test(
    .enabled(if: ProcessInfo.processInfo.environment["BENQ_LONG_TEST_FILE"] != nil),
    .timeLimit(.minutes(5))
)
func opensLongMovieAndDecodesAfterDistantSeeks() async throws {
    let path = try #require(ProcessInfo.processInfo.environment["BENQ_LONG_TEST_FILE"])
    let playback = PlaybackController()
    defer { playback.close() }
    var output: AVPlayerItemVideoOutput?
    var playbackError: Error?
    playback.onOpen = { _, videoOutput in output = videoOutput }
    playback.onError = { _, error in playbackError = error }

    func waitForFrame(at seconds: Double, timeout: Double = 8) async throws {
        let deadline = CACurrentMediaTime() + timeout
        while CACurrentMediaTime() < deadline {
            if let playbackError { throw playbackError }
            if let output {
                let itemTime = output.itemTime(forHostTime: CACurrentMediaTime())
                if itemTime.isNumeric, abs(itemTime.seconds - seconds) < 3,
                   output.hasNewPixelBuffer(forItemTime: itemTime) {
                    var displayTime = CMTime.invalid
                    if output.copyPixelBuffer(forItemTime: itemTime, itemTimeForDisplay: &displayTime) != nil,
                       displayTime.isNumeric, abs(displayTime.seconds - seconds) < 3 {
                        return
                    }
                }
            }
            try await Task.sleep(for: .milliseconds(16))
        }
        try #require(Bool(false), "No se decodificó un cuadro cerca de \(seconds) s")
    }

    playback.open(URL(fileURLWithPath: path))
    try await waitForFrame(at: 0, timeout: 240)
    let duration = try #require(playback.position?.duration)
    try #require(duration >= 3_600)

    func skip(to destination: Double) throws {
        let position = try #require(playback.position)
        playback.skip(seconds: destination - position.elapsed)
    }

    try skip(to: duration / 2)
    try await waitForFrame(at: duration / 2)
    try skip(to: duration - 15)
    try await waitForFrame(at: duration - 15)
    playback.togglePlayback()
    try skip(to: 60)
    try await waitForFrame(at: 60)
}
