import AppKit
import Foundation
import QuartzCore
import Testing
@testable import Luma

/// The surface only marks its layer as needing display and lets Core Animation draw it; the old code
/// forced `displayIfNeeded()` inline. If CA did not pick the request up, that change would freeze the
/// picture, so this hosts the real layer in a window and checks a draw actually happens.
@Test @MainActor func layerDrawsAfterBeingMarkedNeedingDisplay() throws {
    guard let video = try makeTestClip() else { return }
    defer { try? FileManager.default.removeItem(at: video) }

    let engine = MPVEngine(url: video, resume: 0, headless: false)
    defer { engine.stop() }
    let handle = try #require(engine.handle)
    // Offscreen GL contexts are not available in every environment.
    guard let resources = MPVGLResources(handle: handle, reshapeDolbyVision: false) else { return }
    defer { resources.shutdown() }

    let bounds = CGRect(x: 0, y: 0, width: 320, height: 240)
    let layer = MPVColorLayer(resources: resources)
    layer.frame = bounds
    let view = NSView(frame: bounds)
    view.wantsLayer = true
    view.layer = layer
    let window = NSWindow(contentRect: bounds, styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = view
    window.orderFront(nil)
    defer { window.orderOut(nil) }

    engine.start()

    // Drive the layer the way the surface timer does, and let the run loop commit the transaction.
    let deadline = Date().addingTimeInterval(3)
    while resources.drawCount == 0, Date() < deadline {
        layer.setNeedsDisplay()
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    #expect(resources.drawCount > 0, "CA 没有在 setNeedsDisplay 之后调用 draw，画面会停住")
}
