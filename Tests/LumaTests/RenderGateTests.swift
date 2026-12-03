import Foundation
import Testing
@testable import Luma

private func makeTestClip(rate: Int = 25, seconds: Int = 3) throws -> URL? {
    let ffmpeg = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"].first { FileManager.default.isExecutableFile(atPath: $0) }
    guard let ffmpeg else { return nil }
    let video = URL.temporaryDirectory.appending(path: "luma-render-gate-\(UUID().uuidString).mp4")
    let encoder = Process()
    encoder.executableURL = URL(filePath: ffmpeg)
    encoder.arguments = ["-nostdin", "-v", "error", "-f", "lavfi", "-i", "testsrc2=size=320x240:rate=\(rate)",
                         "-t", "\(seconds)", "-c:v", "libx264", "-preset", "ultrafast", "-pix_fmt", "yuv420p", video.path]
    encoder.standardOutput = FileHandle.nullDevice
    encoder.standardError = FileHandle.nullDevice
    try encoder.run(); encoder.waitUntilExit()
    guard encoder.terminationStatus == 0 else { return nil }
    return video
}

/// The player only asks the surface to redraw when mpv reports a new frame. That decision is made on
/// the main thread from an atomic flag raised by mpv's render update callback, so this checks the
/// callback actually fires for a playing video – a silent flag would freeze the picture.
@Test @MainActor func renderUpdateCallbackSignalsNewFramesWhilePlaying() async throws {
    guard let video = try makeTestClip() else { return }
    defer { try? FileManager.default.removeItem(at: video) }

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

/// mpv reports time-pos once per decoded frame. Refilling the redraw budget from that event would
/// keep the 60 Hz timer drawing for the whole film and cancel the frame gate, so the engine must
/// stay at zero ticks while playback advances on its own.
@Test @MainActor func timePositionEventsDoNotRequestExtraRedraws() async throws {
    guard let video = try makeTestClip(rate: 24, seconds: 3) else { return }
    defer { try? FileManager.default.removeItem(at: video) }

    let engine = MPVEngine(url: video, resume: 0, headless: true)
    defer { engine.stop() }
    engine.start()

    let deadline = ContinuousClock.now.advanced(by: .seconds(5))
    while ContinuousClock.now < deadline, engine.position < 0.3 {
        engine.poll()
        try await Task.sleep(for: .milliseconds(40))
    }
    #expect(engine.position > 0.3, "视频没有开始播放，无法验证重绘门")

    engine.refreshTicks = 0
    for _ in 0..<10 {
        engine.poll()
        try await Task.sleep(for: .milliseconds(40))
    }
    #expect(engine.refreshTicks == 0, "播放中仍在申请额外重绘，60 Hz 全屏重绘的优化会失效")
}
