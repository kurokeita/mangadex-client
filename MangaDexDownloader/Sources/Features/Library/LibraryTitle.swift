import Foundation
import SwiftData

@Model
final class LibraryTitle {
    @Attribute(.unique) var mangaId: String
    var title: String
    var coverUrl: String
    var knownChapterIds: [String]
    var readChapterIds: [String]
    var latestChapterNumber: Double?
    var lastReadAt: Date?
    var lastReadChapterId: String?
    var lastReadPage: Int?
    var readPositions: [String: Int]?

    init(
        mangaId: String,
        title: String,
        coverUrl: String,
        knownChapterIds: [String] = [],
        readChapterIds: [String] = [],
        latestChapterNumber: Double? = nil,
        lastReadAt: Date? = nil,
        lastReadChapterId: String? = nil,
        lastReadPage: Int? = nil,
        readPositions: [String: Int]? = nil
    ) {
        self.mangaId = mangaId
        self.title = title
        self.coverUrl = coverUrl
        self.knownChapterIds = knownChapterIds
        self.readChapterIds = readChapterIds
        self.latestChapterNumber = latestChapterNumber
        self.lastReadAt = lastReadAt
        self.lastReadChapterId = lastReadChapterId
        self.lastReadPage = lastReadPage
        self.readPositions = readPositions
    }
}

@MainActor
final class SwiftDataLibraryRepository: LibraryRepository {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init(container: ModelContainer) {
        self.container = container
    }

    func fetchAll() -> [LibraryEntry] {
        let models = (try? context.fetch(FetchDescriptor<LibraryTitle>())) ?? []
        return models.map(Self.toEntry)
    }

    func upsert(_ entry: LibraryEntry) {
        let id = entry.mangaId
        let descriptor = FetchDescriptor<LibraryTitle>(predicate: #Predicate { $0.mangaId == id })
        let model: LibraryTitle
        if let existing = (try? context.fetch(descriptor))?.first {
            model = existing
        } else {
            model = LibraryTitle(mangaId: id, title: entry.title, coverUrl: entry.coverUrl)
            context.insert(model)
        }
        model.title = entry.title
        model.coverUrl = entry.coverUrl
        model.knownChapterIds = entry.knownChapterIds
        model.readChapterIds = entry.readChapterIds
        model.latestChapterNumber = entry.latestChapterNumber
        model.lastReadAt = entry.lastReadAt
        model.lastReadChapterId = entry.lastReadChapterId
        model.lastReadPage = entry.lastReadPage
        model.readPositions = entry.readPositions
        try? context.save()
    }

    func delete(_ mangaId: String) {
        let descriptor = FetchDescriptor<LibraryTitle>(predicate: #Predicate { $0.mangaId == mangaId })
        guard let model = (try? context.fetch(descriptor))?.first else { return }
        context.delete(model)
        try? context.save()
    }

    private static func toEntry(_ m: LibraryTitle) -> LibraryEntry {
        LibraryEntry(
            mangaId: m.mangaId,
            title: m.title,
            coverUrl: m.coverUrl,
            knownChapterIds: m.knownChapterIds,
            readChapterIds: m.readChapterIds,
            latestChapterNumber: m.latestChapterNumber,
            lastReadAt: m.lastReadAt,
            lastReadChapterId: m.lastReadChapterId,
            lastReadPage: m.lastReadPage,
            readPositions: m.readPositions ?? [:]
        )
    }
}
