import Combine
import SwiftUI

struct PlaybackControls: View {
    let playback: PlaybackController
    let toggleFullScreen: () -> Void
    let isFullScreen: () -> Bool

    @State private var displayedPosition: PlaybackPosition?
    @State private var preview: Double?
    @State private var isPlaying = false
    @State private var isMuted = false
    @State private var fullScreen = true
    @State private var volume: Float = 1

    private let refresh = Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()
    private let accent = Color(red: 0.30, green: 0.89, blue: 0.78)

    var body: some View {
        let duration = displayedPosition?.duration ?? 0
        let elapsed = preview ?? displayedPosition?.elapsed ?? 0
        let canSeek = duration > 0

        VStack(spacing: 5) {
            GeometryReader { geometry in
                let progress = canSeek ? elapsed / duration : 0
                let offset = max(0, geometry.size.width - 18) * progress
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.25))
                        .frame(height: 8)
                    Capsule()
                        .fill(accent)
                        .frame(width: offset + 9, height: 8)
                    Circle()
                        .fill(accent)
                        .frame(width: 18, height: 18)
                        .offset(x: offset)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        preview = time(at: gesture.location.x, width: geometry.size.width, duration: duration)
                    }
                    .onEnded { gesture in
                        playback.jump(to: time(at: gesture.location.x, width: geometry.size.width, duration: duration))
                        preview = nil
                        update()
                    })
            }
            .frame(height: 32)
            .allowsHitTesting(canSeek)
            .accessibilityLabel("Posición de reproducción")
            .accessibilityValue(PlaybackPosition.timecode(elapsed))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: playback.skip(seconds: 10)
                case .decrement: playback.skip(seconds: -10)
                @unknown default: break
                }
                update()
            }

            HStack {
                Text(PlaybackPosition.timecode(elapsed))
                    .foregroundStyle(accent)
                Spacer()
                Text("−" + PlaybackPosition.timecode(max(0, duration - elapsed)))
                    .accessibilityLabel("Tiempo restante")
                Text("/")
                    .foregroundStyle(.secondary)
                Text(PlaybackPosition.timecode(duration))
                    .accessibilityLabel("Duración total")
            }
            .font(.system(size: 16, weight: .semibold, design: .monospaced))
            .monospacedDigit()

            HStack(spacing: 12) {
                Button { playback.toggleMute(); update() } label: {
                    Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .frame(width: 36, height: 36)
                }
                .accessibilityLabel(isMuted ? "Activar sonido" : "Silenciar")
                .help(isMuted ? "Activar sonido" : "Silenciar")

                Slider(value: Binding(get: { volume }, set: {
                    playback.setVolume($0)
                    volume = $0
                }), in: 0...1)
                .labelsHidden()
                .accessibilityLabel("Volumen")
                .tint(accent)
                .frame(width: 65)

                Spacer(minLength: 0)
                seekButton("gobackward.10", label: "Retroceder 10 segundos", seconds: -10)
                Button { playback.togglePlayback(); update() } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(.black)
                        .frame(width: 56, height: 43)
                        .background(accent, in: RoundedRectangle(cornerRadius: 12))
                }
                .accessibilityLabel(isPlaying ? "Pausar" : "Reproducir")
                .help(isPlaying ? "Pausar" : "Reproducir")
                seekButton("goforward.10", label: "Avanzar 10 segundos", seconds: 10)
                Spacer(minLength: 0)

                Button { toggleFullScreen(); update() } label: {
                    Image(systemName: fullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .frame(width: 36, height: 36)
                }
                .accessibilityLabel(fullScreen ? "Salir de pantalla completa" : "Pantalla completa")
                .help(fullScreen ? "Salir de pantalla completa (F)" : "Pantalla completa (F)")
            }
            .font(.system(size: 19, weight: .medium))
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 11)
        .foregroundStyle(.white)
        .background(Color(red: 0.05, green: 0.07, blue: 0.09).opacity(0.96),
                    in: RoundedRectangle(cornerRadius: 16))
        .onAppear { update() }
        .onReceive(refresh) { _ in update() }
    }

    private func seekButton(_ symbol: String, label: String, seconds: Double) -> some View {
        Button { playback.skip(seconds: seconds); update() } label: {
            Image(systemName: symbol).frame(width: 42, height: 38)
        }
        .accessibilityLabel(label)
        .help(label)
    }

    private func time(at x: Double, width: Double, duration: Double) -> Double {
        guard width > 18 else { return 0 }
        return max(0, min((x - 9) / (width - 18), 1)) * duration
    }

    private func update() {
        displayedPosition = playback.positionForControls
        isPlaying = playback.isPlaying
        isMuted = playback.isMuted
        volume = playback.volume
        fullScreen = isFullScreen()
    }
}
