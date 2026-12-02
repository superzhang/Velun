import Foundation
import Testing
@testable import Luma

@Test @MainActor func searchFindsTitlesByTheirFolderName() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let library = Library(file: folder.appending(path: "library.json"))
    let source = UUID()
    // TMDB has no zh-CN name for this show, so the group keeps the filename title (MobLand)
    // and the only Chinese label lives in the NAS folder.
    library.importSource(source, files: [
        ScannedFile(url: URL(filePath: "/Volumes/NAS/欧美/黑帮领地/MobLand.2025.S01E01.mp4"), relativePath: "欧美/黑帮领地/MobLand.2025.S01E01.mp4", localFile: false),
        ScannedFile(url: URL(filePath: "/Volumes/NAS/欧美/黑帮领地/MobLand.2025.S01E02.mp4"), relativePath: "欧美/黑帮领地/MobLand.2025.S01E02.mp4", localFile: false),
    ])
    let query = LibraryQueryCache()
    #expect(query.groups(in: library, destination: .shows, search: "黑帮领地").count == 1)
    #expect(query.groups(in: library, destination: .shows, search: "mobland").count == 1)
    #expect(query.groups(in: library, destination: .shows, search: "黑帮").count == 1)
    #expect(query.groups(in: library, destination: .shows, search: "不存在的剧").isEmpty)
}

@Test @MainActor func searchIndexIncludesOriginalTitleOnce() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let library = Library(file: folder.appending(path: "library.json"))
    let source = UUID()
    library.importSource(source, files: [
        ScannedFile(url: URL(filePath: "/Volumes/NAS/剧集/测试剧/Show.S01E01.mkv"), relativePath: "剧集/测试剧/Show.S01E01.mkv", localFile: false),
        ScannedFile(url: URL(filePath: "/Volumes/NAS/剧集/测试剧/Show.S01E02.mkv"), relativePath: "剧集/测试剧/Show.S01E02.mkv", localFile: false),
    ])
    let group = try #require(library.groupedItems.first)
    // Folder names shared by several episodes must be indexed once, not once per episode.
    let lines = group.searchIndex.components(separatedBy: "\n")
    #expect(lines.filter { $0 == "剧集" }.count == 1)
    #expect(lines.filter { $0 == "测试剧" }.count == 1)
}
