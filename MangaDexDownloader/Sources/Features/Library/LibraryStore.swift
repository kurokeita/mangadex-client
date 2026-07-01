import Foundation

struct LibraryEntry: Codable, Sendable, Identifiable {
    let mangaId: String
    let title: String
    let coverUrl: String
    let knownChapterIds: [String]

    var id: String { mangaId }
}

protocol LibraryRepository: Sendable {
    func load() -> [LibraryEntry]
    func save(_ entries: [LibraryEntry])
}

final class JSONLibraryRepository: LibraryRepository {
    private struct LibraryFile: Codable {
        let version: Int
        let titles: [LibraryEntry]
    }

    static let schemaVersion = 1
    private let url: URL

    init(url: URL? = nil) {
        self.url = url ?? Self.defaultURL()
    }

    func load() -> [LibraryEntry] {
        guard
            let data = try? Data(contentsOf: url),
            let payload = try? JSONDecoder().decode(LibraryFile.self, from: data)
        else { return [] }
        return payload.titles
    }

    func save(_ entries: [LibraryEntry]) {
        let payload = LibraryFile(version: Self.schemaVersion, titles: entries)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(payload) else { return }
        let fileManager = FileManager.default
        try? fileManager.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let tmp = url.appendingPathExtension("tmp")
        do {
            try data.write(to: tmp)
            if fileManager.fileExists(atPath: url.path) {
                try fileManager.removeItem(at: url)
            }
            try fileManager.moveItem(at: tmp, to: url)
        } catch {
            try? fileManager.removeItem(at: tmp)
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
