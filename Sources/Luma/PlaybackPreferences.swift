import Foundation
import Observation

enum VideoSizing: String, Codable, CaseIterable, Identifiable {
    case fit, fill, stretch
    var id: String { rawValue }
    var title: String { switch self { case .fit: "适应画面"; case .fill: "填满屏幕"; case .stretch: "拉伸铺满" } }
}
enum VideoAspect: String, Codable, CaseIterable, Identifiable {
    case original = "no", widescreen = "16:9", standard = "4:3", cinema = "2.35:1"
    var id: String { rawValue }
    var title: String { self == .original ? "原始比例" : rawValue }
}
/// VideoToolbox rejects a few frames on some H.264 sources (kVTVideoDecoderBadDataErr), and mpv then
/// falls back to software decoding for the whole session. Let people force a mode when that happens.
enum VideoDecoding: String, Codable, CaseIterable, Identifiable {
    case automatic, software, hardware
    var id: String { rawValue }
    var title: String {
        switch self { case .automatic: "自动（优先硬件）"; case .software: "强制软件解码"; case .hardware: "强制硬件解码" }
    }
    var detail: String {
        switch self {
        case .automatic: "硬件解码遇到坏帧会自动改用软件解码。"
        case .software: "始终使用 CPU 解码，画质最稳，4K 更吃性能。"
        case .hardware: "只使用 VideoToolbox，不自动回退。"
        }
    }
    var mpvValue: String {
        switch self { case .automatic: "auto-safe"; case .software: "no"; case .hardware: "videotoolbox-copy" }
    }
}
enum SubtitleColor: String, Codable, CaseIterable, Identifiable {
    case white = "#FFFFFF", yellow = "#FFFF00", green = "#80FF80"
    var id: String { rawValue }
    var title: String { switch self { case .white: "白色"; case .yellow: "黄色"; case .green: "浅绿色" } }
}
enum TrackLanguage: String, Codable, CaseIterable, Identifiable {
    case automatic, chinese, english, japanese, korean
    var id: String { rawValue }
    var title: String { switch self { case .automatic: "自动"; case .chinese: "中文"; case .english: "英语"; case .japanese: "日语"; case .korean: "韩语" } }
    var mpvValue: String { switch self { case .automatic: ""; case .chinese: "zh-CN,zh,chi,zho"; case .english: "en,eng"; case .japanese: "ja,jpn"; case .korean: "ko,kor" } }
}

struct PlayerOptions: Codable, Equatable, Sendable {
    var speed = 1.0
    var sizing = VideoSizing.fit
    var aspect = VideoAspect.original
    var rotation = 0
    var volume = 100.0
    var muted = false
    var repeatOne = false
    var subtitlesEnabled = true
    var subtitleScale = 1.0
    var subtitlePosition = 100.0
    var subtitleColor = SubtitleColor.white
    var overrideSubtitleStyle = false
    var audioLanguage = TrackLanguage.automatic
    var subtitleLanguage = TrackLanguage.chinese
    var preferEnhancedPlayer = false
    // Optional fields keep saved pre-HDR settings compatible with synthesized Codable.
    var hdrOutput: HDRPlaybackMode?
    var audioOutput: AudioOutputMode?
    var spatialAudio: Bool?
    var preferNativeHDR: Bool?
    var videoDecoding: VideoDecoding?
    var hdrMode: HDRPlaybackMode { hdrOutput ?? .automatic }
    var audioMode: AudioOutputMode { audioOutput ?? .automatic }
    var decoding: VideoDecoding { videoDecoding ?? .automatic }
    var allowsSpatialAudio: Bool { spatialAudio ?? true }
    var nativeHDRPreferred: Bool { preferNativeHDR ?? true }
    func sanitized() -> Self {
        var value = self
        func bounded(_ number: Double, _ range: ClosedRange<Double>, fallback: Double) -> Double { number.isFinite ? min(range.upperBound, max(range.lowerBound, number)) : fallback }
        value.speed = bounded(speed, 0.5...2, fallback: 1)
        value.volume = bounded(volume, 0...100, fallback: 100)
        value.subtitleScale = bounded(subtitleScale, 0.5...2, fallback: 1)
        value.subtitlePosition = bounded(subtitlePosition, 50...100, fallback: 100)
        if ![0, 90, 180, 270].contains(rotation) { value.rotation = 0 }
        return value
    }
    var mpvProperties: [String: String] {
        let value = sanitized()
        var result = ["speed": String(value.speed), "volume": String(value.volume), "mute": value.muted ? "yes" : "no",
                "keepaspect": value.sizing == .stretch ? "no" : "yes", "panscan": value.sizing == .fill ? "1" : "0",
                "video-aspect-override": value.aspect.rawValue, "video-rotate": String(value.rotation),
                "loop-file": value.repeatOne ? "inf" : "no", "sub-scale": String(value.subtitleScale),
                "sub-color": value.subtitleColor.rawValue, "sub-ass-override": value.overrideSubtitleStyle ? "force" : "no",
                "sid": value.subtitlesEnabled ? "auto" : "no", "alang": value.audioLanguage.mpvValue, "slang": value.subtitleLanguage.mpvValue]
        result.merge(value.audioMode.mpvProperties) { _, new in new }
        if value.audioMode == .passthrough { result["speed"] = "1" }
        return result
    }
}

@MainActor @Observable final class PlaybackPreferences {
    private let defaults: UserDefaults
    private let key = "playback.options.v1"
    @ObservationIgnored private var persistTask: Task<Void, Never>?
    var audioBoost: Int {
        didSet { defaults.set(audioBoost, forKey: "playback.audioBoost") }
    }
    var options: PlayerOptions {
        didSet { persistOptions() }
    }
    // Slider drags mutate options many times a second; coalesce the encode+write instead of persisting per tick.
    private func persistOptions() {
        persistTask?.cancel()
        persistTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard let self, !Task.isCancelled else { return }
            if let data = try? JSONEncoder().encode(self.options.sanitized()) { self.defaults.set(data, forKey: self.key) }
        }
    }
    func flushOptions() {
        persistTask?.cancel(); persistTask = nil
        if let data = try? JSONEncoder().encode(options.sanitized()) { defaults.set(data, forKey: key) }
    }
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        audioBoost = defaults.integer(forKey: "playback.audioBoost")
        if let data = defaults.data(forKey: key), let saved = try? JSONDecoder().decode(PlayerOptions.self, from: data) { options = saved.sanitized() }
        else { var initial = PlayerOptions(); initial.volume = defaults.object(forKey: "playback.volume") as? Double ?? 100; options = initial.sanitized() }
    }
    func reset() { options = PlayerOptions(); audioBoost = 0 }
}
