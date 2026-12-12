import Testing
@testable import BenQ3DPlayer

@MainActor
@Test func presentationMonitorReportsCadenceAndEyeTransitions() {
    let monitor = PresentationMonitor()
    let interval = 1.0 / 120

    // Callbacks can arrive out of timestamp order.
    monitor.record(time: 1 + interval, eye: .right)
    monitor.record(time: 1, eye: .left)
    monitor.record(time: 0, eye: .left)
    monitor.record(time: .nan, eye: .left)

    let first = monitor.snapshot(expectedInterval: interval)
    #expect(first.presented == 2)
    #expect(first.withoutTimestamp == 2)
    #expect(first.intervals == 1)
    #expect(first.rmsIntervalError < 0.000001)
    #expect(first.sameEyeTransitions == 0)

    monitor.record(time: 1 + 3 * interval, eye: .right)
    let second = monitor.snapshot(expectedInterval: interval)
    #expect(second.presented == 1)
    #expect(second.intervals == 1)
    #expect(second.longIntervals == 1)
    #expect(second.sameEyeTransitions == 1)
    #expect(abs(second.longestInterval - 2 * interval) < 0.000001)
    #expect(abs(second.rmsIntervalError - interval) < 0.000001)
}

@MainActor
@Test func blackFramesDoNotCountAsRepeatedEyes() {
    let monitor = PresentationMonitor()
    let interval = 1.0 / 120
    monitor.record(time: 1, eye: .left)
    monitor.record(time: 1 + interval, eye: nil)
    monitor.record(time: 1 + 2 * interval, eye: .left)

    let snapshot = monitor.snapshot(expectedInterval: interval)
    #expect(snapshot.presented == 3)
    #expect(snapshot.intervals == 2)
    #expect(snapshot.sameEyeTransitions == 0)
}
