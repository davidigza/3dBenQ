import AppKit
import Foundation
import MetalKit
import Testing
@testable import BenQ3DPlayer

@Test func initialWindowCentersOnSecondaryDisplay() {
    let visible = CGRect(x: -1920, y: 30, width: 1920, height: 1000)
    let window = PlaybackWindow.windowFrame(in: visible, preferred: nil)
    #expect(window == CGRect(x: -1680, y: 155, width: 1440, height: 750))
}

@Test func windowClampsToSmallerDisplayAndPreservesValidFrame() {
    let visible = CGRect(x: 1920, y: 30, width: 1280, height: 680)
    let original = CGRect(x: 100, y: 100, width: 1440, height: 700)
    #expect(PlaybackWindow.windowFrame(in: visible, preferred: original) == visible)

    let valid = CGRect(x: 2000, y: 120, width: 1000, height: 500)
    #expect(PlaybackWindow.windowFrame(in: visible, preferred: valid) == valid)
}

@MainActor
@Test func switchingFullScreenKeepsTheSameContentView() throws {
    _ = NSApplication.shared
    let screen = try #require(NSScreen.main)
    let window = PlaybackWindow(contentRect: screen.frame, styleMask: [.borderless],
                                backing: .buffered, defer: false, screen: screen)
    window.isReleasedWhenClosed = false
    defer { window.close() }

    let content = NSView(frame: .zero)
    window.contentView = content

    window.setFullScreen(false, on: screen)
    let windowed = window.frame
    #expect(window.styleMask.contains(.resizable))
    #expect(window.contentView === content)

    window.setFullScreen(true, on: screen)
    #expect(window.frame == screen.frame)
    #expect(window.contentView === content)

    window.setFullScreen(false, on: screen)
    #expect(window.frame == windowed)
    #expect(window.contentView === content)
}

@MainActor
@Test func fullScreenControlsDoNotResizeVideo() throws {
    _ = NSApplication.shared
    let screen = try #require(NSScreen.main)
    let window = PlaybackWindow(contentRect: screen.frame, styleMask: [.borderless],
                                backing: .buffered, defer: false, screen: screen)
    window.isReleasedWhenClosed = false
    defer { window.close() }

    let view = MTKView(frame: NSRect(origin: .zero, size: screen.frame.size))
    let surface = PlaybackSurface(
        videoView: view,
        controls: PlaybackControls(playback: PlaybackController(), toggleFullScreen: {}, isFullScreen: { true })
    )
    window.contentView = surface
    surface.showControls(true, fullScreen: true)
    surface.layoutSubtreeIfNeeded()
    let anchor = surface.convert(NSPoint(x: surface.bounds.midX, y: 50), to: nil)
    var visible = surface.containsControls(at: anchor)
    #expect(visible)
    let fullSize = view.frame

    surface.showControls(false, fullScreen: true)
    surface.layoutSubtreeIfNeeded()
    visible = surface.containsControls(at: anchor)
    #expect(!visible)
    #expect(view.frame == fullSize)

    surface.showControls(true, fullScreen: false)
    surface.layoutSubtreeIfNeeded()
    visible = surface.containsControls(at: anchor)
    #expect(visible)
    #expect(view.frame.height < fullSize.height)
}
