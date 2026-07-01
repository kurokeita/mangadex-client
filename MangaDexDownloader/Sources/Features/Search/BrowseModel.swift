import Foundation
import Observation

struct MangaCard: Identifiable, Sendable {
    let id: String
    let title: String
    let status: String
    let coverURL: String
}

struct ChapterRow: Identifiable, Sendable {
    let id: String
    let label: String
    let language: String
    let pages: Int
    let external: Bool
}

struct LanguageFilter: Identifiable, Sendable {
    let code: String
    let selected: Bool
    var id: String { code }
}

struct GroupFilter: Identifiable, Sendable {
    let id: String
    let name: String
    let selected: Bool
}

@MainActor
@Observable
final class BrowseModel {
    var searchText = ""
    private(set) var results: [MangaCard] = []
    private(set) var searchBusy = false
    private(set) var detailBusy = false
    private(set) var error = ""
    private(set) var canLoadMore = false

    private(set) var mangaTitle = ""
    private(set) var mangaStatus = ""
    private(set) var mangaDescription = ""
    private(set) var mangaCoverURL = ""

    private(set) var chapters: [ChapterRow] = []
    private(set) var languages: [LanguageFilter] = []
    private(set) var groups: [GroupFilter] = []
    private(set) var selectedIds: Set<String> = []

    var selectedCount: Int { selectedIds.count }

    @ObservationIgnored private let client: MangaDexClient
    @ObservationIgnored private let queue: DownloadQueue
    @ObservationIgnored private let library: LibraryModel
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let page = 20
    @ObservationIgnored private var query = ""
    @ObservationIgnored private var offset = 0
    @ObservationIgnored private var mangaId = ""
    @ObservationIgnored private var allChapters: [Chapter] = []
    @ObservationIgnored private var languageCodes: [String] = []
    @ObservationIgnored private var groupPairs: [(id: String, name: String)] = []
    @ObservationIgnored private var languageFilter: Set<String> = []
    @ObservationIgnored private var groupFilter: Set<String> = []

    init(client: MangaDexClient, queue: DownloadQueue, library: LibraryModel, settings: SettingsStore) {
        self.client = client
        self.queue = queue
        self.library = library
        self.settings = settings
    }

    func search(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        query = trimmed
        offset = 0
        error = ""
        searchBusy = true
        Task { await runSearch(query: trimmed, offset: 0, append: false) }
    }

    func loadMore() {
        guard canLoadMore, !searchBusy else { return }
        offset += page
        searchBusy = true
        Task { await runSearch(query: query, offset: offset, append: true) }
    }

    func refreshForFilterChange() {
        guard !query.isEmpty else { return }
        offset = 0
        error = ""
        searchBusy = true
        Task { await runSearch(query: query, offset: 0, append: false) }
    }

    func openManga(_ id: String) {
        mangaId = id
        error = ""
        detailBusy = true
        selectedIds = []
        Task { await runDetail(id) }
    }

    func toggleLanguage(_ code: String) {
        languageFilter.formSymmetricDifference([code])
        rebuildFilters()
        applyFilter()
    }

    func toggleGroup(_ id: String) {
        groupFilter.formSymmetricDifference([id])
        rebuildFilters()
        applyFilter()
    }

    func toggleChapter(_ id: String) {
        selectedIds.formSymmetricDifference([id])
    }

    func selectAll() {
        selectedIds = Set(chapters.filter { !$0.external }.map(\.id))
    }

    func clearSelection() {
        selectedIds = []
    }

    func downloadSelected() {
        let jobs = allChapters
            .filter { selectedIds.contains($0.id) && ($0.externalURL ?? "").isEmpty }
            .map { DownloadJob(id: UUID(), mangaTitle: mangaTitle, chapter: $0) }
        guard !jobs.isEmpty else { return }
        queue.enqueue(jobs)
        library.record(
            mangaId: mangaId,
            title: mangaTitle,
            coverURL: mangaCoverURL,
            chapterIds: allChapters.map(\.id)
        )
    }

    private func runSearch(query: String, offset: Int, append: Bool) async {
        do {
            let found = try await client.searchManga(
                query, limit: page, offset: offset, includeNSFW: settings.showNSFW
            )
            let rows = found.map { card($0, size: 256) }
            if append { results += rows } else { results = rows }
            canLoadMore = rows.count == page
        } catch {
            self.error = (error as? APIError)?.errorDescription ?? "\(error)"
        }
        searchBusy = false
    }

    private func runDetail(_ id: String) async {
        do {
            let manga = try await client.getManga(id)
            let feed = try await client.getMangaFeed(id)
            mangaId = manga.id
            mangaTitle = manga.title
            mangaStatus = manga.status ?? ""
            mangaDescription = manga.description
            mangaCoverURL = cover(manga, size: 512)
            allChapters = feed
            languageCodes = Set(feed.compactMap { $0.language }).sorted()
            var seen = Set<String>()
            var pairs: [(id: String, name: String)] = []
            for chapter in feed {
                for (gid, name) in zip(chapter.groupIDs, chapter.groupNames) where !seen.contains(gid) {
                    seen.insert(gid)
                    pairs.append((id: gid, name: name))
                }
            }
            groupPairs = pairs.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            languageFilter = []
            groupFilter = []
            rebuildFilters()
            applyFilter()
        } catch {
            self.error = (error as? APIError)?.errorDescription ?? "\(error)"
        }
        detailBusy = false
    }

    private func matches(_ chapter: Chapter) -> Bool {
        let langOK = languageFilter.isEmpty || (chapter.language.map { languageFilter.contains($0) } ?? false)
        let groupOK = groupFilter.isEmpty || !Set(chapter.groupIDs).isDisjoint(with: groupFilter)
        return langOK && groupOK
    }

    private func applyFilter() {
        chapters = allChapters.filter(matches).map(chapterRow)
        let valid = Set(chapters.map(\.id))
        selectedIds.formIntersection(valid)
    }

    private func rebuildFilters() {
        languages = languageCodes.map { LanguageFilter(code: $0, selected: languageFilter.contains($0)) }
        groups = groupPairs.map { GroupFilter(id: $0.id, name: $0.name, selected: groupFilter.contains($0.id)) }
    }

    private func cover(_ manga: Manga, size: Int) -> String {
        guard let fileName = manga.coverFileName else { return "" }
        return client.coverURL(mangaID: manga.id, fileName: fileName, size: size)
    }

    private func card(_ manga: Manga, size: Int) -> MangaCard {
        MangaCard(id: manga.id, title: manga.title, status: manga.status ?? "", coverURL: cover(manga, size: size))
    }

    private func chapterRow(_ chapter: Chapter) -> ChapterRow {
        ChapterRow(
            id: chapter.id,
            label: label(chapter),
            language: chapter.language ?? "",
            pages: chapter.pages ?? 0,
            external: !(chapter.externalURL ?? "").isEmpty
        )
    }

    private func label(_ chapter: Chapter) -> String {
        var parts: [String] = []
        if let volume = chapter.volume, !volume.isEmpty { parts.append("Vol.\(volume)") }
        if let number = chapter.chapter, !number.isEmpty { parts.append("Ch.\(number)") } else { parts.append("Oneshot") }
        if let title = chapter.title, !title.isEmpty { parts.append("— \(title)") }
        let group = chapter.groupNames.joined(separator: ", ")
        if !group.isEmpty { parts.append("[\(group)]") }
        return parts.joined(separator: " ")
    }
}
