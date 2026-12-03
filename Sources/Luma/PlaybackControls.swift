import SwiftUI
import AVKit
import AppKit

struct PlaybackSeekKeys: NSViewRepresentable {
    let seek: (Double) -> Bool

    func makeNSView(context: Context) -> KeyMonitorView { KeyMonitorView() }

    func updateNSView(_ view: KeyMonitorView, context: Context) { view.seek = seek }

    static func dismantleNSView(_ view: KeyMonitorView, coordinator: ()) { view.stopMonitoring() }

    final class KeyMonitorView: NSView {
        var seek: (Double) -> Bool = { _ in false }
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopMonitoring()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let window = self.window, window.isKeyWindow, event.window === window,
                      window.attachedSheet == nil,
                      event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty
                else { return event }

                switch event.keyCode {
                case 123: return self.seek(-10) ? nil : event
                case 124: return self.seek(10) ? nil : event
                default: return event
                }
            }
        }

        func stopMonitoring() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
}

struct PlaybackControls: View {
    let playback: Playback
    @Bindable var preferences: PlaybackPreferences
    let nativeSurface: NativeVideoSurface
    let extraControls: PlaybackExtraControls
    let settings: (Int) -> Void
    let interaction: (Bool) -> Void
    @State private var seeking = false
    @State private var menuTracking = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private var engine: MPVEngine? { playback.mpv }
    private var player: AVPlayer { playback.player }
    private var position: Double { engine?.position ?? player.currentTime().seconds }
    private var duration: Double {
        let value = engine?.duration ?? player.currentItem?.duration.seconds ?? 0
        return value.isFinite ? max(0, value) : 0
    }
    private var paused: Bool { engine?.paused ?? (player.rate == 0) }
    private var ready: Bool { !playback.loading && playback.error == nil && (engine != nil || player.currentItem != nil) }

    var body: some View {
        if engine == nil {
            TimelineView(.periodic(from: .now, by: 0.25)) { _ in bar }
        } else {
            bar
        }
    }

    private var bar: some View {
        VStack(spacing: 2) {
            ZStack {
                HStack {
                    control(preferences.options.muted ? "speaker.slash.fill" : "speaker.wave.2.fill", label: preferences.options.muted ? "取消静音" : "静音") { preferences.options.muted.toggle() }
                    Slider(value: $preferences.options.volume, in: 0...100).frame(width: 96).accessibilityLabel("音量")
                    Spacer()
                    HStack(spacing: 3) {
                        advancedMenu
                        if engine == nil, nativeSurface.pictureInPicture != nil {
                            let active = nativeSurface.pictureInPicture?.isPictureInPictureActive == true
                            control(active ? "pip.exit" : "pip.enter", label: active ? "退出画中画" : "画中画") {
                                nativeSurface.togglePictureInPicture()
                            }
                            .disabled(!active && nativeSurface.pictureInPicture?.isPictureInPicturePossible != true)
                        }
                        extraControls
                        control("arrow.up.left.and.arrow.down.right", label: "切换全屏", action: toggleFullScreen)
                        extraControls.episodeButton
                    }
                    .padding(.horizontal, 5)
                    .background(.white.opacity(0.08), in: Capsule())
                }
                HStack(spacing: 6) {
                    control("backward.end.fill", label: "上一集 / 从头播放", action: playPrevious)
                    control("gobackward.10", label: "后退 10 秒") { playback.seek(by: -10) }
                    Button(action: togglePause) {
                        Image(systemName: paused ? "play.fill" : "pause.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.orange)
                            .frame(width: 48, height: 44)
                            .background(.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 13))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).keyboardShortcut(.space, modifiers: []).help(paused ? "播放" : "暂停").accessibilityLabel(paused ? "播放" : "暂停")
                    control("goforward.10", label: "前进 10 秒") { playback.seek(by: 10) }
                    let next = playback.nextEpisode
                    control("forward.end.fill", label: "下一集") { if let next { playback.open(next) } }
                        .disabled(next == nil).opacity(next == nil ? 0.3 : 1)
                }
                .disabled(!ready)
            }.shadow(color: .black.opacity(0.55), radius: 2, y: 1)
            // Position ticks at the source frame rate. Keeping that read inside the row stops the
            // whole bar – including the menu entries rebuilt for the gear menu – from updating
            // 24 times a second.
            PlaybackProgressRow(engine: engine, player: player, duration: duration, seeking: $seeking, seek: seek)
        }
        .padding(.horizontal, 17)
        .padding(.vertical, 6)
        .frame(maxWidth: 820)
        .background(.black.opacity(reduceTransparency ? 1 : 0.18), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.1)).allowsHitTesting(false))
        .foregroundStyle(.white)
        .tint(.white)
        .onChange(of: seeking || menuTracking) { _, busy in interaction(busy) }
        .onDisappear { interaction(false) }
    }

    private func playPrevious() {
        if position <= 3, let previous = playback.previousEpisode {
            playback.open(previous)
        } else {
            seek(0)
        }
    }

    private func seek(_ seconds: Double) {
        guard seconds.isFinite else { return }
        let target = min(max(0, seconds), duration)
        if let engine { engine.seek(target) }
        else { player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) }
    }

    private func togglePause() {
        if let engine { engine.togglePause() }
        else if paused { player.playImmediately(atRate: Float(preferences.options.speed)) }
        else { player.pause() }
    }

    private func toggleFullScreen() {
        (engine?.surface?.window ?? nativeSurface.window)?.toggleFullScreen(nil)
    }

    private func control(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 17, weight: .medium)).frame(width: 38, height: 44).contentShape(Rectangle()) }.buttonStyle(.plain).help(label).accessibilityLabel(label)
    }
    private var advancedMenu: some View {
        PlayerAdvancedMenu(entries: engine.map(enhancedMenuEntries) ?? nativeMenuEntries, interaction: { open in
            menuTracking = open; interaction(seeking || open)
        }).frame(width: 38, height: 44)
    }
    private func enhancedMenuEntries(_ engine: MPVEngine) -> [PlayerMenuEntry] {
        let subtitles: [PlayerMenuEntry] = [
            .action("无", selected: engine.selectedSubtitle == "no") { engine.selectSubtitle("no") },
            .action("自动", selected: engine.selectedSubtitle == "auto") { engine.selectSubtitle("auto") }
        ] + engine.subtitles.map { track in .action(track.title, selected: engine.selectedSubtitle == track.id) { engine.selectSubtitle(track.id) } }
        let audio: [PlayerMenuEntry] = [.action("自动", selected: engine.selectedAudio == "auto") { engine.selectAudio("auto") }] + engine.audio.map { track in
            .action(track.title, selected: engine.selectedAudio == track.id) { engine.selectAudio(track.id) }
        }
        return [
            .heading("高级选项"),
            .submenu("字幕", subtitles + [.separator, .action("加载外部字幕…") { engine.addSubtitle() }, .action("字幕外观与同步…") { settings(2) }]),
            .submenu("音频", audio + [.separator, .action("音画同步…") { settings(1) }]),
            .submenu("播放速度", [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2].map { speed in
                .action("\(speed.formatted())×", selected: abs(preferences.options.speed - speed) < 0.001, enabled: preferences.options.audioMode != .passthrough || speed == 1) { preferences.options.speed = speed }
            }),
            .submenu("声音增强", [0, 3, 6, 9].map { boost in
                .action(boost == 0 ? "关闭" : "+\(boost) dB", selected: (preferences.options.audioMode == .passthrough ? 0 : preferences.audioBoost) == boost, enabled: preferences.options.audioMode != .passthrough || boost == 0) { preferences.audioBoost = boost }
            }),
            .separator, .action("播放设置…") { settings(0) }
        ]
    }
    private var nativeMenuEntries: [PlayerMenuEntry] {
        let subtitles: [PlayerMenuEntry] = [
            .action("无", selected: playback.nativeSubtitleID == -1) { playback.selectNativeSubtitle(-1) },
            .action("自动", selected: playback.nativeSubtitleID == Playback.automaticNativeSubtitle) { playback.selectNativeSubtitle(Playback.automaticNativeSubtitle) }
        ] + playback.nativeSubtitles.map { track in
            .action(track.title, selected: playback.nativeSubtitleID == track.id) { playback.selectNativeSubtitle(track.id) }
        }
        let audio: [PlayerMenuEntry] = [.action("自动", selected: playback.nativeAudioID == -1) { playback.selectNativeAudio(-1) }] + playback.nativeAudio.map { track in
            .action(track.title, selected: playback.nativeAudioID == track.id) { playback.selectNativeAudio(track.id) }
        }
        return [
            .heading("高级选项"),
            .submenu("字幕", subtitles + [.separator, .action("字幕设置…") { settings(2) }]),
            .submenu("音频", audio + [.separator, .action("音频设置…") { settings(1) }]),
            .submenu("播放速度", [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2].map { speed in
                .action("\(speed.formatted())×", selected: abs(preferences.options.speed - speed) < 0.001) { preferences.options.speed = speed }
            }),
            .submenu("声音增强", [.action("切换增强播放器以启用…") { playback.useEnhancedPlayer() }]),
            .separator, .action("播放设置…") { settings(0) }
        ]
    }
}

/// Owns the position read so the rest of the bar is not rebuilt at the source frame rate.
private struct PlaybackProgressRow: View {
    let engine: MPVEngine?
    let player: AVPlayer
    let duration: Double
    @Binding var seeking: Bool
    let seek: (Double) -> Void
    @State private var scrub = 0.0
    @State private var showRemaining = true

    private var position: Double { engine?.position ?? player.currentTime().seconds }

    var body: some View {
        HStack(spacing: 10) {
            Text(time(seeking ? scrub : position)).frame(width: 62, alignment: .leading)
                .accessibilityLabel("已播放 \(time(seeking ? scrub : position))")
            Slider(value: Binding(get: { seeking ? scrub : position }, set: { value in
                scrub = value
                if !seeking { seek(value) }
            }), in: 0...max(duration, 1), onEditingChanged: { editing in
                if editing { scrub = position }
                seeking = editing
                if !editing { seek(scrub) }
            }).disabled(duration <= 0).accessibilityLabel("播放进度").frame(height: 30)
            Button { showRemaining.toggle() } label: {
                Text((showRemaining ? "−" : "") + time(showRemaining ? max(0, duration - (seeking ? scrub : position)) : duration))
                    .frame(width: 65, height: 30, alignment: .trailing).contentShape(Rectangle())
            }.buttonStyle(.plain).help("切换剩余时间 / 总时长").accessibilityLabel(showRemaining ? "剩余时间" : "总时长")
        }
        .font(.system(size: 11, design: .monospaced)).foregroundStyle(.white)
        .shadow(color: .black.opacity(0.65), radius: 2, y: 1)
    }

    private func time(_ seconds: Double) -> String {
        let value = seconds.isFinite ? Int(max(0, min(seconds, 359_999))) : 0
        return value >= 3600 ? String(format: "%d:%02d:%02d", value / 3600, value / 60 % 60, value % 60) : String(format: "%02d:%02d", value / 60, value % 60)
    }
}
