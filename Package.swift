// swift-tools-version: 6.2
import Foundation
import PackageDescription

let localMPV = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: ".build/velun-mpv")
let mpvPrefix = ProcessInfo.processInfo.environment["LUMA_MPV_PREFIX"]
    ?? (FileManager.default.fileExists(atPath: localMPV.appending(path: "lib/libmpv.dylib").path) ? localMPV.path : "/opt/homebrew")

let package = Package(
    name: "Luma",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Velun", targets: ["Luma"])],
    targets: [
        .target(
            name: "CMPV",
            cSettings: [.unsafeFlags(["-I\(mpvPrefix)/include"])],
            linkerSettings: [
                .linkedLibrary("mpv"),
                .linkedFramework("OpenGL"),
                .unsafeFlags(["-L\(mpvPrefix)/lib", "-Xlinker", "-rpath", "-Xlinker", "\(mpvPrefix)/lib"])
            ]
        ),
        .executableTarget(name: "Luma", dependencies: ["CMPV"], resources: [.copy("Resources")]),
        .testTarget(name: "LumaTests", dependencies: ["Luma"])
    ]
)
