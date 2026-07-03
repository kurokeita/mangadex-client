import Foundation

struct LibraryEntry: Sendable, Identifiable {
    let mangaId: String
    let title: String
    let coverUrl: String
    var knownChapterIds: [String]
    var readChapterIds: [String] = []
    var latestChapterNumber: Double? = nil
    var lastReadAt: Date? = nil
    var lastReadChapterId: String? = nil
    var lastReadPage: Int? = nil
    var readPositions: [String: Int] = [:]

    var id: String { mangaId }
}

@MainActor
protocol LibraryRepository {
    func fetchAll() -> [LibraryEntry]
    func upsert(_ entry: LibraryEntry)
    func delete(_ mangaId: String)
}

struct LegacyJSONLibraryStore {
    private struct LegacyEntry: Codable {
        let mangaId: String
        let title: String
        let coverUrl: String
        let knownChapterIds: [String]
    }

    private struct LegacyFile: Codable {
        let version: Int
        let titles: [LegacyEntry]
    }

    let url: URL

    init(url: URL? = nil) {
        self.url = url ?? Self.defaultURL()
    }

    func fileExists() -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    func load() -> [LibraryEntry] {
        guard
            let data = try? Data(contentsOf: url),
            let payload = try? JSONDecoder().decode(LegacyFile.self, from: data)
        else { return [] }
        return payload.titles.map {
            LibraryEntry(
                mangaId: $0.mangaId,
                title: $0.title,
                coverUrl: $0.coverUrl,
                knownChapterIds: $0.knownChapterIds
            )
        }
    }

    static func defaultURL() -> URL {
        let fileManager = FileManager.default
        let base = (try? fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? fileManager.homeDirectoryForCurrentUser
        return base
            .appendingPathComponent("com.mangadexdownloader.app", isDirectory: true)
            .appendingPathComponent("library.json")
    }
}
