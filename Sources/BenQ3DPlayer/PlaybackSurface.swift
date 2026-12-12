import AppKit
import MetalKit
import SwiftUI

final class PlaybackSurface: NSView {
    private let videoView: MTKView
    private let controls: NSHostingView<PlaybackControls>
    private var fullScreen = true

    init(videoView: MTKView, controls: PlaybackControls) {
        self.videoView = videoView
        self.controls = NSHostingView(rootView: controls)
        super.init(frame: videoView.frame)
        videoView.autoresizingMask = []
        self.controls.sizingOptions = []
        addSubview(videoView)
        addSubview(self.controls, positioned: .above, relativeTo: videoView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    override func layout() {
        super.layout()
        let controlsWidth = max(0, min(920, bounds.width - 36))
        controls.frame = NSRect(x: bounds.midX - controlsWidth / 2, y: bounds.minY + 16,
                                width: controlsWidth, height: 130)
        let videoBottom = fullScreen ? bounds.minY : min(bounds.maxY, controls.frame.maxY + 6)
        let videoFrame = NSRect(x: bounds.minX, y: videoBottom, width: bounds.width,
                                height: bounds.maxY - videoBottom)
        if videoView.frame != videoFrame { videoView.frame = videoFrame }
    }

    func showControls(_ show: Bool, fullScreen: Bool) {
        if self.fullScreen != fullScreen {
            self.fullScreen = fullScreen
            needsLayout = true
        }
        let hidden = fullScreen && !show
        if controls.isHidden != hidden { controls.isHidden = hidden }
    }

    func containsControls(at locationInWindow: NSPoint) -> Bool {
        !controls.isHidden && controls.frame.contains(convert(locationInWindow, from: nil))
    }
}
