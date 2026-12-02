import Foundation

@MainActor final class DirectFilePlaybackHistory {
    private struct Entry: Codable, Equatable {
        var position: Double
        var duration: Double
        var watched: Bool
        var updatedAt: Date?
    }

    private let file: URL
    private var entries: [URL: Entry] = [:]
    private var dirty = false

    init(file: URL = URL.applicationSupportDirectory.appending(path: "Luma/direct-file-history.json")) {
        self.file = file
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            entries = try JSONDecoder().decode([URL: Entry].self, from: Data(contentsOf: file))
            // Entries written before updatedAt existed age from the file's last write.
            let written = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date ?? Date()
            let original = entries.count
            let cutoff = Date().addingTimeInterval(-90 * 24 * 60 * 60)
            entries = entries.filter { ($0.value.updatedAt ?? written) > cutoff }
            if entries.count > 1000 {
                entries = Dictionary(uniqueKeysWithValues: entries.sorted { ($0.value.updatedAt ?? written) > ($1.value.updatedAt ?? written) }.prefix(1000).map { ($0.key, $0.value) })
            }
            if entries.count != original { dirty = true }
        } catch {
            // Keep the unreadable file for inspection and start fresh instead of disabling history forever.
            let backup = file.appendingPathExtension("corrupt")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.copyItem(at: file, to: backup)
            try? FileManager.default.removeItem(at: file)
            entries = [:]
        }
    }

    func mediaRestoringProgress(_ media: Media) -> Media {
        guard let url = media.directPlaybackURL, let entry = entries[url] else { return media }
        var restored = media
        restored.position = entry.position
        restored.duration = entry.duration
        restored.watched = entry.watched
        return restored
    }

    func record(_ url: URL, position: Double, duration: Double, watched: Bool = false) {
        guard position.isFinite, duration.isFinite else { return }
        let entry = Entry(position: max(0, position), duration: max(0, duration), watched: watched, updatedAt: Date())
        guard entries[url] != entry else { return }
        entries[url] = entry
        dirty = true
    }

    func finish(_ url: URL) {
        let entry = entries[url]
        record(url, position: entry?.position ?? 0, duration: entry?.duration ?? 0, watched: true)
    }

    func flush() {
        guard dirty else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(entries).write(to: file, options: .atomic)
            dirty = false
        } catch {
            // Keep the latest progress in memory so another close can retry the write.
        }
    }
}
