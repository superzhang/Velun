import Foundation

/// Renders a short clip with ffmpeg for the tests that need real decoded frames. Returns nil when
/// ffmpeg is unavailable, so those tests skip instead of failing on a bare machine.
func makeTestClip(rate: Int = 25, seconds: Int = 3) throws -> URL? {
    let ffmpeg = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"].first { FileManager.default.isExecutableFile(atPath: $0) }
    guard let ffmpeg else { return nil }
    let video = URL.temporaryDirectory.appending(path: "luma-test-clip-\(UUID().uuidString).mp4")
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
