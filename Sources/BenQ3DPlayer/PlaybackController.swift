import AVFoundation
import CoreVideo
import Foundation

private enum MediaOpenError: LocalizedError {
    case invalidVideo, unsupportedDisc

    var errorDescription: String? {
        switch self {
        case .invalidVideo: "El archivo no contiene una pista de vídeo reproducible por AVFoundation."
        case .unsupportedDisc: "La reproducción de imágenes ISO Blu-ray 3D aún requiere un decodificador H.264 MVC validado."
        }
    }
}

struct PlaybackPosition {
    let elapsed: Double
    let duration: Double

    var status: String {
        "\(Self.timecode(elapsed)) / \(Self.timecode(duration)) | Restante: \(Self.timecode(max(duration - elapsed, 0)))"
    }

    static func timecode(_ seconds: Double) -> String {
        let wholeSeconds = Int(seconds.rounded(.down))
        return String(
            format: "%02lld:%02lld:%02lld",
            Int64(wholeSeconds / 3600), Int64(wholeSeconds / 60 % 60), Int64(wholeSeconds % 60)
        )
    }
}

struct MovieChapter {
    let title: String
    let seconds: Double
}

@MainActor
final class PlaybackController {
    private let player = AVPlayer()
    private var output: AVPlayerItemVideoOutput?
    private var openTask: Task<Void, Never>?
    private var activePreparation: URL?
    private var pendingPreparation: MKVPreparation?
    private var pendingPreparationDirectory: URL?
    private var mediaOptionsTask: Task<Void, Never>?
    private var audioGroup: AVMediaSelectionGroup?
    private var statusObservation: NSKeyValueObservation?
    private var notificationObservers: [any NSObjectProtocol] = []
    private var pendingSeek: Double?
    private var seekID = 0
    private var atEnd = false
    private var wantsPlayback = false

    var onOpen: ((URL, AVPlayerItemVideoOutput) -> Void)?
    var onClose: (() -> Void)?
    var onError: ((URL, Error) -> Void)?
    var onMediaOptionsChanged: (() -> Void)?
    var onOpening: ((String?) -> Void)?
    private(set) var chapters: [MovieChapter] = []

    var audioChoices: [String] {
        audioGroup?.options.map(\.displayName) ?? []
    }

    var selectedAudioIndex: Int? {
        guard let audioGroup, let selected = player.currentItem?.currentMediaSelection
            .selectedMediaOption(in: audioGroup) else { return nil }
        return audioGroup.options.firstIndex(of: selected)
    }

    func selectAudio(at index: Int) {
        guard let audioGroup, audioGroup.options.indices.contains(index) else { return }
        player.currentItem?.select(audioGroup.options[index], in: audioGroup)
        onMediaOptionsChanged?()
    }

    var hasMedia: Bool { player.currentItem != nil }
    var isPlaying: Bool { wantsPlayback }
    var isMuted: Bool { player.isMuted }
    var volume: Float { player.volume }

    var positionForControls: PlaybackPosition? {
        guard let position else { return nil }
        return PlaybackPosition(elapsed: pendingSeek ?? position.elapsed, duration: position.duration)
    }

    func jump(to seconds: Double) {
        guard let position,
              let target = Self.skipTarget(current: 0, offset: seconds, duration: position.duration) else { return }
        seek(to: target)
    }

    var position: PlaybackPosition? {
        guard let item = player.currentItem else { return nil }
        let duration = item.duration.seconds
        let elapsed = player.currentTime().seconds
        guard duration.isFinite, duration > 0, duration < Double(Int.max),
              elapsed.isFinite else { return nil }
        return PlaybackPosition(elapsed: min(max(elapsed, 0), duration), duration: duration)
    }

    init() {
        player.actionAtItemEnd = .pause
    }

    func open(_ url: URL) {
        cancelOpen()
        onOpening?(url.lastPathComponent)
        openTask = Task { [weak self] in
            var preparationDirectory: URL?
            defer {
                if let preparationDirectory {
                    try? FileManager.default.removeItem(at: preparationDirectory)
                }
            }
            do {
                let playbackURL: URL
                let fileExtension = url.pathExtension.lowercased()
                if fileExtension == "iso" { throw MediaOpenError.unsupportedDisc }
                if fileExtension == "mkv" || fileExtension == "mk3d" {
                    let directory = FileManager.default.temporaryDirectory
                        .appendingPathComponent("BenQ3DPlayer-" + UUID().uuidString, isDirectory: true)
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
                    preparationDirectory = directory
                    print("Preparando MKV localmente: \(url.lastPathComponent)")
                    let preparation = MKVPreparation()
                    self?.pendingPreparation = preparation
                    self?.pendingPreparationDirectory = directory
                    playbackURL = try await preparation.prepare(url, directory: directory)
                } else {
                    playbackURL = url
                }
                let asset = AVURLAsset(url: playbackURL)
                let (isPlayable, duration) = try await asset.load(.isPlayable, .duration)
                let tracks = try await asset.loadTracks(withMediaType: .video)
                try Task.checkCancellation()
                guard isPlayable, !tracks.isEmpty, duration.seconds.isFinite,
                      duration.seconds > 0 else {
                    throw MediaOpenError.invalidVideo
                }
                guard let self else { return }
                self.openTask = nil
                self.pendingPreparation = nil
                self.pendingPreparationDirectory = nil
                self.installItem(AVPlayerItem(asset: asset), url: url, preparation: preparationDirectory)
                preparationDirectory = nil
            } catch {
                guard !Task.isCancelled else { return }
                self?.openTask = nil
                self?.pendingPreparation = nil
                self?.pendingPreparationDirectory = nil
                self?.onOpening?(nil)
                self?.onError?(url, error)
            }
        }
    }

    private func installItem(_ item: AVPlayerItem, url: URL, preparation: URL?) {
        releaseItem()
        activePreparation = preparation
        player.replaceCurrentItem(with: item)
        wantsPlayback = true

        statusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            Task { @MainActor in
                guard let self, self.player.currentItem === item else { return }
                if item.status == .failed {
                    self.fail(url, error: item.error)
                } else if item.status == .readyToPlay, self.output == nil {
                    self.startVideo(for: item, url: url)
                }
            }
        }
        let center = NotificationCenter.default
        notificationObservers = [
            center.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: nil) {
                [weak self] _ in
                Task { @MainActor in
                    guard let self, self.player.currentItem === item,
                          self.pendingSeek == nil,
                          // Ignore an end notification queued just before a seek.
                          self.player.currentTime().seconds >= item.duration.seconds - 0.05 else { return }
                    self.wantsPlayback = false
                    self.atEnd = true
                }
            },
            center.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: nil) {
                [weak self] notification in
                let error = notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
                Task { @MainActor in
                    guard let self, self.player.currentItem === item else { return }
                    self.fail(url, error: error ?? item.error)
                }
            }
        ]
    }

    private func startVideo(for item: AVPlayerItem, url: URL) {
        let newOutput = AVPlayerItemVideoOutput(pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferMetalCompatibilityKey as String: true
        ])
        item.add(newOutput)
        output = newOutput
        onOpening?(nil)
        onOpen?(url, newOutput)
        loadMediaOptions(for: item)
        if wantsPlayback { player.play() }
    }

    private func loadMediaOptions(for item: AVPlayerItem) {
        mediaOptionsTask = Task { [weak self] in
            let asset = item.asset
            let group = try? await asset.loadMediaSelectionGroup(for: .audible)
            let metadata = try? await asset.loadChapterMetadataGroups(
                bestMatchingPreferredLanguages: Locale.preferredLanguages
            )
            var chapters: [MovieChapter] = []
            for entry in metadata ?? [] {
                let seconds = entry.timeRange.start.seconds
                guard seconds.isFinite, seconds >= 0 else { continue }
                let titleItem = entry.items.first { $0.commonKey == .commonKeyTitle }
                let title = try? await titleItem?.load(.stringValue)
                chapters.append(MovieChapter(title: title ?? "Capítulo \(chapters.count + 1)", seconds: seconds))
            }

            guard !Task.isCancelled, let self, self.player.currentItem === item else { return }
            self.audioGroup = group
            self.chapters = chapters
            self.onMediaOptionsChanged?()
        }
    }

    private func cancelOpen() {
        openTask?.cancel()
        openTask = nil
        pendingPreparation?.cancel()
        pendingPreparation = nil
        if let pendingPreparationDirectory {
            try? FileManager.default.removeItem(at: pendingPreparationDirectory)
            self.pendingPreparationDirectory = nil
        }
    }

    func close() {
        cancelOpen()
        onOpening?(nil)
        releaseItem()
        onClose?()
    }

    private func fail(_ url: URL, error: Error?) {
        if openTask == nil { onOpening?(nil) }
        releaseItem()
        onClose?()
        onError?(url, error ?? MediaOpenError.invalidVideo)
    }

    private func releaseItem() {
        mediaOptionsTask?.cancel()
        mediaOptionsTask = nil
        audioGroup = nil
        chapters = []
        onMediaOptionsChanged?()
        statusObservation?.invalidate()
        statusObservation = nil
        for observer in notificationObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        notificationObservers.removeAll()

        seekID &+= 1
        pendingSeek = nil
        atEnd = false
        wantsPlayback = false
        player.pause()
        if let item = player.currentItem {
            item.cancelPendingSeeks()
            if let output { item.remove(output) }
        }
        player.replaceCurrentItem(with: nil)
        output = nil
        if let activePreparation {
            try? FileManager.default.removeItem(at: activePreparation)
            self.activePreparation = nil
        }
    }

    func togglePlayback() {
        guard hasMedia else { return }
        wantsPlayback.toggle()
        if wantsPlayback && atEnd {
            seek(to: 0)
        } else if pendingSeek == nil {
            if wantsPlayback { player.play() } else { player.pause() }
        }
    }

    func skip(seconds: Double) {
        guard let item = player.currentItem else { return }
        let current = pendingSeek ?? player.currentTime().seconds
        let duration = item.duration.seconds
        guard let target = Self.skipTarget(current: current, offset: seconds, duration: duration) else {
            return
        }
        seek(to: target)
    }

    private func seek(to seconds: Double) {
        guard let item = player.currentItem else { return }
        seekID &+= 1
        let request = seekID
        pendingSeek = seconds
        atEnd = false
        player.pause()
        item.cancelPendingSeeks()
        let endsPlayback = seconds >= item.duration.seconds
        let target = endsPlayback ? item.duration : CMTime(seconds: seconds, preferredTimescale: 60_000)
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
            Task { @MainActor in
                guard let self, self.seekID == request else { return }
                self.pendingSeek = nil
                self.atEnd = finished && endsPlayback
                if self.atEnd { self.wantsPlayback = false }
                if self.wantsPlayback { self.player.play() }
            }
        }
    }

    nonisolated static func skipTarget(current: Double, offset: Double, duration: Double) -> Double? {
        guard current.isFinite, offset.isFinite, duration.isFinite, duration > 0 else { return nil }
        return min(max(current + offset, 0), duration)
    }

    func adjustVolume(by delta: Float) {
        setVolume(player.volume + delta)
    }

    func setVolume(_ value: Float) {
        player.volume = min(max(value, 0), 1)
    }

    func toggleMute() {
        player.isMuted.toggle()
    }
}
