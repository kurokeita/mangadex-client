import Foundation
import Observation

extension Array where Element: Identifiable {
    // MangaDex offset pagination repeats manga across pages; ForEach needs unique IDs.
    func dedupedByID() -> [Element] {
        var seen = Set<Element.ID>()
        return filter { seen.insert($0.id).inserted }
    }
}

struct MangaCard: Identifiable, Sendable {
    let id: String
    let title: String
    let author: String
    let status: String
    let coverURL: String
}

struct ChapterRow: Identifiable, Sendable {
    let id: String
    let label: String
    let volume: String?
    let language: String
    let pages: Int
    let external: Bool
    let downloaded: Bool
    let queued: Bool
    let isNew: Bool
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

enum SectionKind: String, CaseIterable, Identifiable {
    case latest, recommended, recentlyAdded
    var id: String { rawValue }

    var title: String {
        switch self {
        case .latest: "Latest Updated"
        case .recommended: "Recommended"
        case .recentlyAdded: "Recently Added"
        }
    }

    var order: MangaOrder {
        switch self {
        case .latest: .latestUpdated
        case .recommended: .followedCount
        case .recentlyAdded: .recentlyAdded
        }
    }
}

enum SearchSort: String, CaseIterable, Identifiable {
    case relevance, ratingHigh, ratingLow, titleAsc, titleDesc
    var id: String { rawValue }

    var label: String {
        switch self {
        case .relevance: "Relevance"
        case .ratingHigh: "Rating (High to Low)"
        case .ratingLow: "Rating (Low to High)"
        case .titleAsc: "Title (A-Z)"
        case .titleDesc: "Title (Z-A)"
        }
    }

    var order: MangaOrder {
        switch self {
        case .relevance: .relevance
        case .ratingHigh: .ratingHigh
        case .ratingLow: .ratingLow
        case .titleAsc: .titleAsc
        case .titleDesc: .titleDesc
        }
    }
}

enum BrowseMode: Equatable {
    case landing
    case search
    case section(SectionKind)
}

enum ChapterStatusFilter: String, CaseIterable, Identifiable {
    case all, downloaded, notDownloaded, new
    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: "All"
        case .downloaded: "Downloaded"
        case .notDownloaded: "Not Downloaded"
        case .new: "New"
        }
    }

    func matches(_ chapter: ChapterRow) -> Bool {
        switch self {
        case .all: true
        case .downloaded: chapter.downloaded
        case .notDownloaded: !chapter.downloaded
        case .new: chapter.isNew
        }
    }
}

@MainActor
@Observable
final class BrowseModel {
    var searchText = ""
    var statusFilter = ""
    var sortOrder: SearchSort = .relevance
    var navigationPath: [String] = []
    private(set) var mode: BrowseMode = .landing
    private(set) var results: [MangaCard] = []
    private(set) var searchBusy = false
    private(set) var detailBusy = false
    private(set) var error = ""
    private(set) var canLoadMore = false

    private(set) var latest: [MangaCard] = []
    private(set) var recommended: [MangaCard] = []
    private(set) var recentlyAdded: [MangaCard] = []
    private(set) var discoveryBusy = false

    private(set) var sectionKind: SectionKind?
    private(set) var sectionItems: [MangaCard] = []
    private(set) var sectionBusy = false
    private(set) var canLoadMoreSection = false

    private(set) var mangaTitle = ""
    private(set) var mangaStatus = ""
    private(set) var mangaDescription = ""
    private(set) var mangaCoverURL = ""

    private(set) var chapters: [ChapterRow] = []
    private(set) var languages: [LanguageFilter] = []
    private(set) var groups: [GroupFilter] = []
    private(set) var selectedIds: Set<String> = []
    private(set) var chapterStatusFilter: ChapterStatusFilter = .all

    var isInLibrary: Bool { library.memberIds.contains(mangaId) }

    var selectedCount: Int { selectedIds.count }

    @ObservationIgnored private let client: MangaDexClient
    @ObservationIgnored private let queue: DownloadQueue
    @ObservationIgnored private let library: LibraryModel
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let filterStore: ChapterFilterStore
    @ObservationIgnored private let detailCache: DetailCacheStore
    @ObservationIgnored private let page = 20
    @ObservationIgnored private var query = ""
    @ObservationIgnored private var offset = 0
    @ObservationIgnored private var sectionOffset = 0
    private(set) var mangaId = ""
    @ObservationIgnored private var allChapters: [Chapter] = []
    @ObservationIgnored private var languageCodes: [String] = []
    @ObservationIgnored private var groupPairs: [(id: String, name: String)] = []
    @ObservationIgnored private var languageFilter: Set<String> = []
    @ObservationIgnored private var groupFilter: Set<String> = []
    @ObservationIgnored private var queueSignature: [String: TaskStatus] = [:]

    init(client: MangaDexClient, queue: DownloadQueue, library: LibraryModel, settings: SettingsStore, filterStore: ChapterFilterStore = ChapterFilterStore(), detailCache: DetailCacheStore = DetailCacheStore()) {
        self.client = client
        self.queue = queue
        self.library = library
        self.settings = settings
        self.filterStore = filterStore
        self.detailCache = detailCache
        observeQueue()
    }

    // Seed the entry with the currently loaded chapters as the "known" baseline so
    // an explicit add does not immediately flag every existing chapter as NEW.
    func addToLibrary() {
        guard !mangaId.isEmpty else { return }
        library.record(mangaId: mangaId, title: mangaTitle, coverURL: mangaCoverURL, chapterIds: allChapters.map(\.id))
    }

    // Rebuild `chapters` on queue status changes: SwiftUI's implicit tracking of
    // `queue.tasks` in the nested chapter marker is unreliable, and the derived
    // `downloaded`/`queued` flags are otherwise never refreshed after downloads.
    private func observeQueue() {
        withObservationTracking {
            _ = queue.tasks
        } onChange: {
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.observeQueue()
                self.refreshFromQueue()
            }
        }
    }

    private func refreshFromQueue() {
        // Match the marker's `.last`-wins lookup: keep the newest task per chapter.
        let signature = Dictionary(
            queue.tasks.flatMap { task in task.chapterIds.map { ($0, task.status) } },
            uniquingKeysWith: { _, newest in newest }
        )
        // `queue.tasks` fires on every per-page progress tick; only rebuild when a
        // chapter's status changed, avoiding a `fileExists` storm during downloads.
        guard signature != queueSignature else { return }
        queueSignature = signature
        guard !allChapters.isEmpty else { return }
        applyFilter()
    }

    func search(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        mode = .search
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

    func refresh() {
        switch mode {
        case .landing: loadDiscovery()
        case .search: refreshForFilterChange()
        case let .section(kind): showSection(kind)
        }
    }

    func setStatus(_ value: String) {
        statusFilter = value
        refreshForFilterChange()
    }

    func setSort(_ value: SearchSort) {
        sortOrder = value
        refreshForFilterChange()
    }

    func loadDiscovery() {
        guard !discoveryBusy else { return }
        error = ""
        discoveryBusy = true
        Task { await runDiscovery() }
    }

    func showSection(_ kind: SectionKind) {
        mode = .section(kind)
        sectionKind = kind
        sectionItems = []
        sectionOffset = 0
        error = ""
        sectionBusy = true
        Task { await runSection(kind: kind, offset: 0, append: false) }
    }

    func loadMoreSection() {
        guard canLoadMoreSection, !sectionBusy, let kind = sectionKind else { return }
        sectionOffset += page
        sectionBusy = true
        Task { await runSection(kind: kind, offset: sectionOffset, append: true) }
    }

    func goToLanding() {
        mode = .landing
    }

    func clearSearch() {
        searchText = ""
        query = ""
        results = []
        error = ""
        canLoadMore = false
        mode = .landing
    }

    func openManga(_ id: String, fromLibrary: Bool = false) {
        mangaId = id
        mangaTitle = ""
        mangaStatus = ""
        mangaDescription = ""
        mangaCoverURL = ""
        allChapters = []
        chapters = []
        languageCodes = []
        groupPairs = []
        languages = []
        groups = []
        languageFilter = []
        groupFilter = []
        error = ""
        selectedIds = []
        chapterStatusFilter = .all
        if fromLibrary, let snapshot = detailCache.load(id) {
            applyDetail(id: id, title: snapshot.title, status: snapshot.status,
                        description: snapshot.description, coverURL: snapshot.coverURL,
                        chapters: snapshot.chapters)
            detailBusy = false
            return
        }
        detailBusy = true
        Task { await runDetail(id) }
    }

    func clearDetailCache(_ id: String) {
        detailCache.delete(id)
    }

    func refreshDetail() {
        guard !mangaId.isEmpty else { return }
        error = ""
        detailBusy = true
        Task { await runDetail(mangaId) }
    }

    func toggleLanguage(_ code: String) {
        languageFilter.formSymmetricDifference([code])
        rebuildFilters()
        applyFilter()
        filterStore.save(mangaId, languages: languageFilter, groups: groupFilter)
    }

    func toggleGroup(_ id: String) {
        groupFilter.formSymmetricDifference([id])
        rebuildFilters()
        applyFilter()
        filterStore.save(mangaId, languages: languageFilter, groups: groupFilter)
    }

    func setChapterStatusFilter(_ value: ChapterStatusFilter) {
        chapterStatusFilter = value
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

    func openInReader(_ reader: ReaderModel, startAt chapterId: String) {
        guard !mangaId.isEmpty, !allChapters.isEmpty else { return }
        cacheDetail()
        let filtered = allChapters.filter(matches)
        reader.open(mangaId: mangaId, title: mangaTitle, coverURL: mangaCoverURL, chapters: filtered, startAt: chapterId)
    }

    func downloadSelected() {
        let queued = queuedChapterIds()
        let jobs = makeJobs(allChapters
            .filter { selectedIds.contains($0.id) && ($0.externalURL ?? "").isEmpty && !queued.contains($0.id) })
        guard !jobs.isEmpty else {
            selectedIds.removeAll()
            applyFilter()
            return
        }
        queue.enqueue(jobs)
        library.record(
            mangaId: mangaId,
            title: mangaTitle,
            coverURL: mangaCoverURL,
            chapterIds: allChapters.map(\.id)
        )
        cacheDetail()
        selectedIds.removeAll()
        applyFilter()
    }

    func downloadChapters(ids: Set<String>) {
        let queued = queuedChapterIds()
        let jobs = makeJobs(allChapters
            .filter { ids.contains($0.id) && ($0.externalURL ?? "").isEmpty && !queued.contains($0.id) })
        guard !jobs.isEmpty else { return }
        queue.enqueue(jobs)
        library.record(
            mangaId: mangaId,
            title: mangaTitle,
            coverURL: mangaCoverURL,
            chapterIds: allChapters.map(\.id)
        )
        cacheDetail()
        applyFilter()
    }

    private func makeJobs(_ chapters: [Chapter]) -> [DownloadJob] {
        DownloadJob.group(
            mangaID: mangaId,
            mangaTitle: mangaTitle,
            chapters: chapters,
            mergeVolume: settings.volumeCbz,
            volumeWidth: Naming.volumeNumberWidth(allChapters.compactMap(\.volume))
        )
    }

    private func runSearch(query: String, offset: Int, append: Bool) async {
        do {
            let found = try await client.browseManga(
                order: sortOrder.order,
                title: query,
                status: statusFilter.isEmpty ? nil : statusFilter,
                limit: page,
                offset: offset,
                includeNSFW: settings.showNSFW,
                languages: settings.contentLanguages
            )
            let rows = found.map { card($0, size: 256) }
            results = (append ? results + rows : rows).dedupedByID()
            canLoadMore = rows.count == page
        } catch {
            self.error = (error as? APIError)?.errorDescription ?? "\(error)"
        }
        searchBusy = false
    }

    private func runDiscovery() async {
        async let latestFeed = feed(.latest)
        async let recommendedFeed = feed(.recommended)
        async let recentFeed = feed(.recentlyAdded)
        latest = await latestFeed
        recommended = await recommendedFeed
        recentlyAdded = await recentFeed
        discoveryBusy = false
    }

    private func feed(_ kind: SectionKind) async -> [MangaCard] {
        do {
            let found = try await client.browseManga(
                order: kind.order, limit: page, includeNSFW: settings.showNSFW,
                languages: settings.contentLanguages
            )
            return found.map { card($0, size: 256) }.dedupedByID()
        } catch {
            self.error = (error as? APIError)?.errorDescription ?? "\(error)"
            return []
        }
    }

    private func runSection(kind: SectionKind, offset: Int, append: Bool) async {
        do {
            let found = try await client.browseManga(
                order: kind.order, limit: page, offset: offset, includeNSFW: settings.showNSFW,
                languages: settings.contentLanguages
            )
            let rows = found.map { card($0, size: 256) }
            sectionItems = (append ? sectionItems + rows : rows).dedupedByID()
            canLoadMoreSection = rows.count == page
        } catch {
            self.error = (error as? APIError)?.errorDescription ?? "\(error)"
        }
        sectionBusy = false
    }

    private func runDetail(_ id: String) async {
        do {
            let manga = try await client.getManga(id)
            let feed = try await client.getMangaFeed(id)
            applyDetail(id: manga.id, title: manga.title, status: manga.status ?? "",
                        description: manga.description, coverURL: cover(manga, size: 512), chapters: feed)
            cacheDetailIfInLibrary()
        } catch {
            self.error = (error as? APIError)?.errorDescription ?? "\(error)"
        }
        detailBusy = false
    }

    private func applyDetail(id: String, title: String, status: String, description: String, coverURL: String, chapters: [Chapter]) {
        mangaId = id
        mangaTitle = title
        mangaStatus = status
        mangaDescription = description
        mangaCoverURL = coverURL
        allChapters = chapters
        library.seedBaselineIfEmpty(mangaId: id, chapterIds: chapters.map(\.id))
        languageCodes = Set(chapters.compactMap { $0.language }).sorted()
        var seen = Set<String>()
        var pairs: [(id: String, name: String)] = []
        for chapter in chapters {
            for (gid, name) in zip(chapter.groupIDs, chapter.groupNames) where !seen.contains(gid) {
                seen.insert(gid)
                pairs.append((id: gid, name: name))
            }
        }
        groupPairs = pairs.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        let saved = filterStore.load(id)
        if filterStore.hasSelection(id) {
            languageFilter = saved.languages.intersection(Set(languageCodes))
        } else {
            languageFilter = Set(settings.contentLanguages).intersection(Set(languageCodes))
        }
        groupFilter = saved.groups.intersection(Set(groupPairs.map(\.id)))
        rebuildFilters()
        applyFilter()
    }

    private func cacheDetail() {
        guard !mangaId.isEmpty, !allChapters.isEmpty else { return }
        detailCache.save(mangaId, DetailSnapshot(title: mangaTitle, status: mangaStatus,
                                                 description: mangaDescription, coverURL: mangaCoverURL,
                                                 chapters: allChapters))
    }

    private func cacheDetailIfInLibrary() {
        guard library.entry(for: mangaId) != nil else { return }
        cacheDetail()
    }

    private func matches(_ chapter: Chapter) -> Bool {
        let langOK = languageFilter.isEmpty || (chapter.language.map { languageFilter.contains($0) } ?? false)
        let groupOK = groupFilter.isEmpty || !Set(chapter.groupIDs).isDisjoint(with: groupFilter)
        return langOK && groupOK
    }

    private func applyFilter() {
        let downloaded = downloadedNames()
        let queuedIds = queuedChapterIds()
        let newIds = newChapterIds(downloaded: downloaded)
        chapters = allChapters.filter(matches)
            .map { chapterRow($0, downloaded: downloaded, queuedIds: queuedIds, newIds: newIds) }
            .filter { chapterStatusFilter.matches($0) }
        let valid = Set(chapters.map(\.id))
        selectedIds.formIntersection(valid)
    }

    // "New" reuses the library's `knownChapterIds` baseline; only titles in the
    // library track new. A chapter clears once read or downloaded.
    private func newChapterIds(downloaded: Set<String>) -> Set<String> {
        guard let entry = library.entry(for: mangaId) else { return [] }
        let known = Set(entry.knownChapterIds)
        let read = Set(entry.readChapterIds)
        return Set(allChapters
            .filter { !known.contains($0.id)
                && !read.contains($0.id)
                && !isDownloaded($0, in: downloaded) }
            .map(\.id))
    }

    // One directory read instead of two fileExists per chapter: a large chapter
    // list otherwise fires hundreds of synchronous stat calls on the main thread.
    private func downloadedNames() -> Set<String> {
        let root = URL(fileURLWithPath: settings.destination)
            .appendingPathComponent(Naming.seriesDirname(mangaTitle))
        return Set((try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? [])
    }

    private func queuedChapterIds() -> Set<String> {
        Set(queue.tasks
            .filter { $0.status != .done && $0.status != .failed && $0.status != .cancelled && $0.status != .skipped }
            .flatMap(\.chapterIds))
    }

    private func isDownloaded(_ chapter: Chapter, in names: Set<String>) -> Bool {
        let base = Naming.chapterBasename(chapter)
        if names.contains("\(base).cbz") || names.contains(base) { return true }
        if settings.volumeCbz, let volume = chapter.volume, !volume.isEmpty {
            let width = Naming.volumeNumberWidth(allChapters.compactMap(\.volume))
            return names.contains("\(Naming.volumeBasename(mangaTitle: mangaTitle, volume: volume, padWidth: width)).cbz")
        }
        return false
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
        MangaCard(id: manga.id, title: manga.title, author: manga.author, status: manga.status ?? "", coverURL: cover(manga, size: size))
    }

    private func chapterRow(_ chapter: Chapter, downloaded: Set<String>, queuedIds: Set<String>, newIds: Set<String>) -> ChapterRow {
        ChapterRow(
            id: chapter.id,
            label: label(chapter),
            volume: chapter.volume,
            language: chapter.language ?? "",
            pages: chapter.pages ?? 0,
            external: !(chapter.externalURL ?? "").isEmpty,
            downloaded: isDownloaded(chapter, in: downloaded),
            queued: queuedIds.contains(chapter.id),
            isNew: newIds.contains(chapter.id)
        )
    }

    func deleteSelected() {
        deleteChapters(ids: selectedIds)
        selectedIds.removeAll()
        applyFilter()
    }

    func deleteAllDownloaded() {
        let names = downloadedNames()
        let downloadedIds = Set(allChapters.filter { isDownloaded($0, in: names) }.map(\.id))
        deleteChapters(ids: downloadedIds)
        applyFilter()
    }

    private func deleteChapters(ids: Set<String>) {
        let root = URL(fileURLWithPath: settings.destination)
            .appendingPathComponent(Naming.seriesDirname(mangaTitle))
        let fm = FileManager.default
        
        for chapter in allChapters where ids.contains(chapter.id) {
            let base = Naming.chapterBasename(chapter)
            let cbzURL = root.appendingPathComponent("\(base).cbz")
            let folderURL = root.appendingPathComponent(base)

            try? fm.removeItem(at: cbzURL)
            try? fm.removeItem(at: folderURL)

            if settings.volumeCbz, let volume = chapter.volume, !volume.isEmpty {
                let width = Naming.volumeNumberWidth(allChapters.compactMap(\.volume))
                try? fm.removeItem(at: root.appendingPathComponent("\(Naming.volumeBasename(mangaTitle: mangaTitle, volume: volume, padWidth: width)).cbz"))
            }
        }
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
