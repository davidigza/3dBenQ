import Foundation

private enum MKVPreparationError: LocalizedError {
    case unavailable
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .unavailable: "Para abrir MKV, instala FFmpeg o añade su ejecutable al PATH."
        case .failed(let detail): "No se pudo preparar el MKV. " + detail
        }
    }
}

@MainActor
final class MKVPreparation {
    private let process = Process()

    func cancel() {
        if process.isRunning { process.terminate() }
    }

    func prepare(_ source: URL, directory: URL) async throws -> URL {
        let fm = FileManager.default
        let paths = ProcessInfo.processInfo.environment["PATH", default: ""].split(separator: ":")
            .map(String.init) + ["/opt/homebrew/bin", "/usr/local/bin"]
        let executables = paths.map {
            URL(fileURLWithPath: $0, isDirectory: true).appendingPathComponent("ffmpeg")
        }
        guard let executable = executables.first(where: { fm.isExecutableFile(atPath: $0.path) }) else {
            throw MKVPreparationError.unavailable
        }

        let destination = directory.appendingPathComponent("playback.mp4")
        let log = directory.appendingPathComponent("ffmpeg.log")
        try Data().write(to: log)
        let logHandle = try FileHandle(forWritingTo: log)
        defer { try? logHandle.close() }

        process.executableURL = executable
        process.arguments = [
            "-nostdin", "-v", "error", "-n", "-i", source.path,
            "-map", "0:v:0", "-map", "0:a?", "-map_chapters", "0",
            "-c:v", "copy", "-c:a", "aac", "-b:a", "384k", destination.path
        ]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = logHandle

        let status: Int32 = try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                process.terminationHandler = { process in
                    continuation.resume(returning: process.terminationStatus)
                }
                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        } onCancel: { [weak self] in
            Task { @MainActor in
                self?.cancel()
            }
        }

        try Task.checkCancellation()
        guard status == 0 else {
            let detail = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
            throw MKVPreparationError.failed(String(detail.suffix(750)).trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return destination
    }
}
