import Foundation
import Testing
@testable import Luma

/// The player only asks the surface to redraw when mpv reports a new frame. That decision is made on
/// the main thread from an atomic flag raised by mpv's render update callback, so this checks the
/// callback actually fires for a playing video – a silent flag would freeze the picture.
@Test @MainActor func renderUpdateCallbackSignalsNewFramesWhilePlaying() async throws {
    let ffmpeg = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"].first { FileManager.default.isExecutableFile(atPath: $0) }
    let video = URL.temporaryDirectory.appending(path: "luma-render-gate-\(UUID().uuidString).mp4")
    defer { try? FileManager.default.removeItem(at: video) }
    guard let ffmpeg else { return }
    let encoder = Process()
    encoder.executableURL = URL(filePath: ffmpeg)
    encoder.arguments = ["-nostdin", "-v", "error", "-f", "lavfi", "-i", "testsrc2=size=320x240:rate=25",
                         "-t", "3", "-c:v", "libx264", "-preset", "ultrafast", "-pix_fmt", "yuv420p", video.path]
    encoder.standardOutput = FileHandle.nullDevice
    encoder.standardError = FileHandle.nullDevice
    try encoder.run(); encoder.waitUntilExit()
    guard encoder.terminationStatus == 0 else { return }

    let engine = MPVEngine(url: video, resume: 0, headless: false)
    defer { engine.stop() }
    let handle = try #require(engine.handle)
    // Offscreen GL contexts are not available in every environment; the flag logic is GL independent.
    guard let resources = MPVGLResources(handle: handle, reshapeDolbyVision: false) else { return }
    defer { resources.shutdown() }
    engine.start()

    let deadline = ContinuousClock.now.advanced(by: .seconds(5))
    var sawFrame = false
    while ContinuousClock.now < deadline {
        if resources.hasNewFrame() { sawFrame = true; break }
        try await Task.sleep(for: .milliseconds(50))
    }
    #expect(sawFrame, "mpv 在播放时没有上报新帧，画面会停住")
}
