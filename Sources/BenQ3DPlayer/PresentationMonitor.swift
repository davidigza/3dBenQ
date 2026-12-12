import Foundation

/// Metal invokes presentation handlers off the render loop. The lock protects
/// only the pending samples. Sorting and calculating metrics happen on main.
final class PresentationMonitor: @unchecked Sendable {
    private struct Sample: Sendable {
        let time: Double
        let eye: StereoEye?
    }

    private let lock = NSLock()
    private var pending: [Sample] = []
    @MainActor private var previous: Sample?

    func record(time: Double, eye: StereoEye?) {
        lock.withLock {
            pending.append(Sample(time: time, eye: eye))
        }
    }

    @MainActor
    func snapshot(expectedInterval: Double) -> PresentationStatistics {
        let samples = lock.withLock {
            let samples = pending
            pending = []
            return samples
        }

        var statistics = PresentationStatistics()
        var intervalSum = 0.0
        var squaredErrorSum = 0.0

        let presented = samples.filter { $0.time.isFinite && $0.time > 0 }
        statistics.withoutTimestamp = samples.count - presented.count
        statistics.presented = presented.count

        for sample in presented.sorted(by: { $0.time < $1.time }) {
            if let previous, sample.time <= previous.time {
                // A late callback still counts as a presentation, but cannot
                // extend the sequence of intervals already reported.
                continue
            }
            if let previous {
                let interval = sample.time - previous.time
                statistics.intervals += 1
                intervalSum += interval
                let error = interval - expectedInterval
                squaredErrorSum += error * error
                statistics.longestInterval = max(statistics.longestInterval, interval)
                if interval > 1.5 * expectedInterval { statistics.longIntervals += 1 }
                if let eye = sample.eye, eye == previous.eye { statistics.sameEyeTransitions += 1 }
            }
            previous = sample
        }

        if statistics.intervals > 0 {
            let count = Double(statistics.intervals)
            statistics.meanInterval = intervalSum / count
            statistics.rmsIntervalError = sqrt(squaredErrorSum / count)
        }
        return statistics
    }
}

enum StereoEye: Sendable, Equatable {
    case left, right
}

struct PresentationStatistics {
    var presented = 0
    var withoutTimestamp = 0
    var intervals = 0
    var longIntervals = 0
    var sameEyeTransitions = 0
    var meanInterval = 0.0
    var longestInterval = 0.0
    var rmsIntervalError = 0.0

    func report(elapsed: Double) -> String {
        let counts = String(
            format: "Presentados por Metal: %.1f FPS | Sin timestamp: %d | Transiciones al mismo ojo: %d",
            Double(presented) / elapsed, withoutTimestamp, sameEyeTransitions
        )
        guard intervals > 0 else { return counts + " | Cadencia: sin muestras suficientes" }
        return counts + String(
            format: " | Intervalo medio/máximo: %.2f/%.2f ms | Error RMS a 120 Hz: %.2f ms | Intervalos largos: %d",
            meanInterval * 1000, longestInterval * 1000, rmsIntervalError * 1000, longIntervals
        )
    }
}
