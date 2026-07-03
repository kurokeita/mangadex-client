import Foundation
import SwiftData
import Testing
@testable import MangaDexDownloader

@Suite("Naming")
struct NamingTests {
    @Test func sanitizeReplacesIllegalCharacters() {
        #expect(Naming.sanitize("a/b:c*d?") == "a_b_c_d_")
        #expect(Naming.sanitize("  spaced   out  ") == "spaced out")
        #expect(Naming.sanitize("trailing. ") == "trailing")
        #expect(Naming.sanitize("") == "_")
    }

    @Test func chapterBasenameBuildsParts() {
        let chapter = Chapter(
            id: "1", volume: "2", chapter: "10", title: nil, language: "en",
            pages: 20, externalURL: nil, groupIDs: ["g"], groupNames: ["Scans"], publishedAt: nil
        )
        #expect(Naming.chapterBasename(chapter) == "Vol.2 Ch.10 [Scans]")
    }

    @Test func chapterBasenameOneshot() {
        let chapter = Chapter(
            id: "1", volume: nil, chapter: nil, title: nil, language: nil,
            pages: nil, externalURL: nil, groupIDs: [], groupNames: [], publishedAt: nil
        )
        #expect(Naming.chapterBasename(chapter) == "Oneshot")
    }

    @Test func pageFilenameUsesExtensionAndPadding() {
        #expect(Naming.pageFilename(index: 1, url: "https://x/data/h/p1-full.png") == "001.png")
        #expect(Naming.pageFilename(index: 12, url: "https://x/data/h/p") == "012.jpg")
    }
}

@Suite("Entity mapping")
struct EntityMapperTests {
    @Test func mangaPrefersEnglishTitleAndCover() {
        let entity: [String: Any] = [
            "id": "m1",
            "attributes": [
                "title": ["en": "Test Manga", "ja": "テスト"],
                "description": ["en": "A description"],
                "status": "ongoing",
                "availableTranslatedLanguages": ["en", "ja"],
            ],
            "relationships": [
                ["type": "cover_art", "id": "c1", "attributes": ["fileName": "cover.jpg"]],
            ],
        ]
        let manga = EntityMapper.manga(entity)
        #expect(manga.title == "Test Manga")
        #expect(manga.coverFileName == "cover.jpg")
        #expect(manga.status == "ongoing")
        #expect(manga.availableLanguages == ["en", "ja"])
        #expect(manga.author == "")
    }

    @Test func mangaParsesAuthorRelationship() {
        let entity: [String: Any] = [
            "id": "m2",
            "attributes": ["title": ["en": "Authored"]],
            "relationships": [
                ["type": "author", "id": "a1", "attributes": ["name": "Jane Doe"]],
            ],
        ]
        let manga = EntityMapper.manga(entity)
        #expect(manga.author == "Jane Doe")
    }

    @Test func chapterExtractsGroups() {
        let entity: [String: Any] = [
            "id": "ch1",
            "attributes": ["chapter": "5", "translatedLanguage": "en", "pages": 18],
            "relationships": [
                ["type": "scanlation_group", "id": "g1", "attributes": ["name": "Group A"]],
            ],
        ]
        let chapter = EntityMapper.chapter(entity)
        #expect(chapter.chapter == "5")
        #expect(chapter.groupIDs == ["g1"])
        #expect(chapter.groupNames == ["Group A"])
    }

    @Test func atHomePageURLs() {
        let payload: [String: Any] = [
            "baseUrl": "https://at.home",
            "chapter": ["hash": "deadbeef", "data": ["p1-full.png"], "dataSaver": ["p1-ds.jpg"]],
        ]
        let server = EntityMapper.atHome(payload)
        #expect(server.pageURLs().first == "https://at.home/data/deadbeef/p1-full.png")
        #expect(server.pageURLs(dataSaver: true).first == "https://at.home/data-saver/deadbeef/p1-ds.jpg")
    }
}

@Suite("Manga order")
struct MangaOrderTests {
    @Test func orderMapsToQueryItems() {
        #expect(MangaOrder.latestUpdated.queryItems == [URLQueryItem(name: "order[updatedAt]", value: "desc")])
        #expect(MangaOrder.recentlyAdded.queryItems == [URLQueryItem(name: "order[createdAt]", value: "desc")])
        #expect(MangaOrder.followedCount.queryItems == [URLQueryItem(name: "order[followedCount]", value: "desc")])
        #expect(MangaOrder.ratingHigh.queryItems.first?.value == "desc")
        #expect(MangaOrder.ratingLow.queryItems.first?.value == "asc")
        #expect(MangaOrder.ratingLow.queryItems.first?.name == "order[rating]")
        #expect(MangaOrder.titleAsc.queryItems == [URLQueryItem(name: "order[title]", value: "asc")])
    }
}

@Suite("Browse discovery")
struct BrowseDiscoveryTests {
    @Test func sectionKindMapsOrder() {
        #expect(SectionKind.latest.order.queryItems.first?.name == "order[updatedAt]")
        #expect(SectionKind.recommended.order.queryItems.first?.name == "order[followedCount]")
        #expect(SectionKind.recentlyAdded.order.queryItems.first?.name == "order[createdAt]")
    }

    @Test func sectionTitles() {
        #expect(SectionKind.latest.title == "Latest Updated")
        #expect(SectionKind.recommended.title == "Recommended")
        #expect(SectionKind.recentlyAdded.title == "Recently Added")
    }

    @Test func searchSortMapsOrder() {
        #expect(SearchSort.relevance.order.queryItems.first?.name == "order[relevance]")
        #expect(SearchSort.ratingLow.order.queryItems == [URLQueryItem(name: "order[rating]", value: "asc")])
        #expect(SearchSort.ratingHigh.order.queryItems.first?.value == "desc")
        #expect(SearchSort.titleAsc.order.queryItems.first?.value == "asc")
        #expect(SearchSort.titleDesc.order.queryItems == [URLQueryItem(name: "order[title]", value: "desc")])
    }
}

@Suite("Dedup")
struct DedupTests {
    @Test func dedupedByIDKeepsFirstOccurrence() {
        let cards = [
            MangaCard(id: "a", title: "A", author: "", status: "", coverURL: ""),
            MangaCard(id: "b", title: "B", author: "", status: "", coverURL: ""),
            MangaCard(id: "a", title: "A duplicate", author: "", status: "", coverURL: ""),
        ]
        let result = cards.dedupedByID()
        #expect(result.map(\.id) == ["a", "b"])
        #expect(result.first?.title == "A")
    }
}

@Suite("Cover URL")
struct CoverURLTests {
    @Test func formatsBySize() {
        let client = MangaDexClient()
        #expect(client.coverURL(mangaID: "m", fileName: "c.jpg") == "https://uploads.mangadex.org/covers/m/c.jpg")
        #expect(client.coverURL(mangaID: "m", fileName: "c.jpg", size: 256) == "https://uploads.mangadex.org/covers/m/c.jpg.256.jpg")
        #expect(client.coverURL(mangaID: "m", fileName: "c.jpg", size: 512) == "https://uploads.mangadex.org/covers/m/c.jpg.512.jpg")
    }
}

@Suite("Overwrite policy")
struct OverwriteTests {
    @Test func resolvesTargets() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("Ch.1.cbz")

        #expect(OutputWriter.resolveTarget(file, policy: .skip) == file)
        try Data("x".utf8).write(to: file)
        #expect(OutputWriter.resolveTarget(file, policy: .skip) == nil)
        #expect(OutputWriter.resolveTarget(file, policy: .overwrite) == file)
        let renamed = OutputWriter.resolveTarget(file, policy: .rename)
        #expect(renamed?.lastPathComponent == "Ch.1 (1).cbz")
    }
}

@Suite("CBZ writer")
struct ZipTests {
    @Test func writesValidArchive() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let target = dir.appendingPathComponent("test.cbz")
        let comic = Data("<?xml version='1.0'?><ComicInfo><Series>S</Series></ComicInfo>".utf8)
        let pages = [Page(name: "001.jpg", data: Data(repeating: 0xAB, count: 4096))]
        try OutputWriter.writeCBZ(target, pages: pages, comicInfo: comic)

        #expect(FileManager.default.fileExists(atPath: target.path))

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-t", target.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        #expect(process.terminationStatus == 0)
        #expect(output.contains("No errors detected"))
        #expect(output.contains("ComicInfo.xml"))
        #expect(output.contains("001.jpg"))
    }
}

@Suite("Content rating filter")
struct ContentRatingTests {
    @Test func includesAllRatingsWhenNSFWShown() {
        #expect(MangaDexClient.contentRatings(includeNSFW: true) == ["safe", "suggestive", "erotica", "pornographic"])
    }

    @Test func excludesAdultRatingsWhenNSFWHidden() {
        let ratings = MangaDexClient.contentRatings(includeNSFW: false)
        #expect(ratings == ["safe", "suggestive"])
        #expect(!ratings.contains("erotica"))
        #expect(!ratings.contains("pornographic"))
    }
}

@Suite("Settings store")
struct SettingsStoreTests {
    @MainActor
    private func makeStore() -> (SettingsStore, String, UserDefaults) {
        let suiteName = "test.settings.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (SettingsStore(defaults: defaults), suiteName, defaults)
    }

    @MainActor
    @Test func resetRestoresAllDefaults() {
        let (store, suiteName, defaults) = makeStore()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        store.delayMs = 1000
        store.destination = "/tmp/custom"
        store.overwritePolicy = .overwrite
        store.outputCbz = true
        store.outputFolder = false
        store.showNSFW = true

        store.resetToDefaults()

        #expect(store.delayMs == 300)
        #expect(store.destination == SettingsStore.defaultDestination())
        #expect(store.overwritePolicy == .skip)
        #expect(store.outputCbz == false)
        #expect(store.outputFolder == true)
        #expect(store.showNSFW == false)
    }

    @MainActor
    @Test func defaultOutputIsImageFolderOnly() {
        let (store, suiteName, defaults) = makeStore()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        #expect(store.outputFolder == true)
        #expect(store.outputCbz == false)
    }
}

@Suite("Chapter filter store")
struct ChapterFilterStoreTests {
    @MainActor
    private func makeStore() -> (ChapterFilterStore, String, UserDefaults) {
        let suiteName = "test.chapterfilters.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (ChapterFilterStore(defaults: defaults), suiteName, defaults)
    }

    @MainActor
    @Test func roundTripsPerBookSelection() {
        let (store, suiteName, defaults) = makeStore()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        store.save("manga-a", languages: ["en", "ja"], groups: ["g1"])
        store.save("manga-b", languages: ["fr"], groups: [])

        let a = store.load("manga-a")
        #expect(a.languages == ["en", "ja"])
        #expect(a.groups == ["g1"])

        let b = store.load("manga-b")
        #expect(b.languages == ["fr"])
        #expect(b.groups.isEmpty)
    }

    @MainActor
    @Test func loadsEmptyForUnknownBook() {
        let (store, suiteName, defaults) = makeStore()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let selection = store.load("never-saved")
        #expect(selection.languages.isEmpty)
        #expect(selection.groups.isEmpty)
    }
}

@Suite("Reader settings store")
struct ReaderSettingsStoreTests {
    @MainActor
    private func makeStore() -> (ReaderSettingsStore, String, UserDefaults) {
        let suiteName = "test.readersettings.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (ReaderSettingsStore(defaults: defaults), suiteName, defaults)
    }

    @MainActor
    @Test func roundTripsPerBookSettings() {
        let (store, suiteName, defaults) = makeStore()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        store.save("manga-a", pageMode: .single, fitMode: .original, isRTL: true, showProgressBar: false)

        let saved = store.load("manga-a")
        #expect(saved?.pageMode == .single)
        #expect(saved?.fitMode == .original)
        #expect(saved?.isRTL == true)
        #expect(saved?.showProgressBar == false)
    }

    @MainActor
    @Test func loadsNilForUnknownBook() {
        let (store, suiteName, defaults) = makeStore()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        #expect(store.load("never-saved") == nil)
    }
}

@Suite("Rate limiter")
struct RateLimiterTests {
    @Test func throttlesBeyondRate() async {
        let limiter = RateLimiter(ratePerSecond: 3)
        let clock = ContinuousClock()
        let start = clock.now
        for _ in 0..<4 { await limiter.acquire() }
        let elapsed = start.duration(to: clock.now)
        #expect(elapsed > .milliseconds(800))
    }
}

@Suite("Reader pages")
struct ReaderPageLoaderTests {
    @Test func externalChapterIsRejected() async {
        let loader = ReaderPageLoader(client: MangaDexClient())
        let chapter = Chapter(
            id: "c1", volume: nil, chapter: "1", title: nil, language: "en",
            pages: 1, externalURL: "https://elsewhere.example", groupIDs: [], groupNames: [], publishedAt: nil
        )
        await #expect(throws: ReaderPageError.self) {
            _ = try await loader.pageURLs(for: chapter, mangaTitle: "Test", destinationURL: URL(fileURLWithPath: "/tmp"))
        }
    }
}

@MainActor
private func makeLibrary() -> LibraryModel {
    let client = MangaDexClient()
    let settings = SettingsStore(defaults: UserDefaults(suiteName: "test.library.\(UUID().uuidString)")!)
    let queue = DownloadQueue(client: client, settings: settings)
    return LibraryModel(client: client, queue: queue, repository: makeInMemoryRepo())
}

@Suite("Library filter and sort")
struct LibraryFilterSortTests {
    @MainActor
    @Test func unreadFilterHidesReadTitles() {
        let lib = makeLibrary()
        lib.record(mangaId: "a", title: "Alpha", coverURL: "", chapterIds: ["c1"])
        lib.record(mangaId: "b", title: "Beta", coverURL: "", chapterIds: ["c1"])
        lib.markChapterRead(mangaId: "a", chapterId: "c1")
        lib.filter = .unread
        #expect(lib.titles.map(\.id) == ["b"])
    }

    @MainActor
    @Test func allFilterShowsEverything() {
        let lib = makeLibrary()
        lib.record(mangaId: "a", title: "Alpha", coverURL: "", chapterIds: [])
        lib.record(mangaId: "b", title: "Beta", coverURL: "", chapterIds: [])
        lib.filter = .all
        #expect(lib.titles.count == 2)
    }

    @MainActor
    @Test func titleSortOrdersAlphabetically() {
        let lib = makeLibrary()
        lib.record(mangaId: "b", title: "Beta", coverURL: "", chapterIds: [])
        lib.record(mangaId: "a", title: "Alpha", coverURL: "", chapterIds: [])
        lib.sort = .title
        #expect(lib.titles.map(\.title) == ["Alpha", "Beta"])
    }
}

@Suite("New-chapter tracking")
struct NewChapterTrackingTests {
    @MainActor
    @Test func seedBaselineFillsEmptyEntry() {
        let lib = makeLibrary()
        lib.record(mangaId: "m", title: "M", coverURL: "", chapterIds: [])
        lib.seedBaselineIfEmpty(mangaId: "m", chapterIds: ["c1", "c2"])
        #expect(Set(lib.entry(for: "m")?.knownChapterIds ?? []) == ["c1", "c2"])
    }

    @MainActor
    @Test func seedBaselineSkipsNonEmpty() {
        let lib = makeLibrary()
        lib.record(mangaId: "m", title: "M", coverURL: "", chapterIds: ["c1"])
        lib.seedBaselineIfEmpty(mangaId: "m", chapterIds: ["c1", "c2"])
        #expect(lib.entry(for: "m")?.knownChapterIds == ["c1"])
    }

    @MainActor
    @Test func seedBaselineSkipsMissingEntry() {
        let lib = makeLibrary()
        lib.seedBaselineIfEmpty(mangaId: "ghost", chapterIds: ["c1"])
        #expect(lib.entry(for: "ghost") == nil)
    }

    @MainActor
    @Test func readChapterLeavesKnownForClearing() {
        let lib = makeLibrary()
        lib.record(mangaId: "m", title: "M", coverURL: "", chapterIds: ["c1"])
        lib.markChapterRead(mangaId: "m", chapterId: "c1")
        #expect(lib.entry(for: "m")?.readChapterIds == ["c1"])
    }
}

@MainActor
private func makeReaderFixture() -> (ReaderModel, LibraryModel) {
    let client = MangaDexClient()
    let settings = SettingsStore(defaults: UserDefaults(suiteName: "test.reader.\(UUID().uuidString)")!)
    let queue = DownloadQueue(client: client, settings: settings)
    let library = LibraryModel(client: client, queue: queue, repository: makeInMemoryRepo())
    let reader = ReaderModel(loader: ReaderPageLoader(client: client), library: library, globalSettings: settings)
    return (reader, library)
}

private func readerChapter(_ id: String, _ number: String?, external: String? = nil) -> Chapter {
    Chapter(id: id, volume: nil, chapter: number, title: nil, language: "en",
            pages: nil, externalURL: external, groupIDs: [], groupNames: [], publishedAt: nil)
}

@Suite("Reader page modes")
struct ReaderModeTests {
    @Test func pagedFlag() {
        #expect(ReaderPageMode.single.isPaged)
        #expect(ReaderPageMode.double.isPaged)
        #expect(!ReaderPageMode.verticalScroll.isPaged)
        #expect(!ReaderPageMode.horizontalScroll.isPaged)
    }
}

@Suite("Reader model")
struct ReaderModelTests {
    @MainActor
    @Test func startSessionFiltersExternalAndShelves() {
        let (reader, library) = makeReaderFixture()
        let opened = reader.startSession(
            mangaId: "m1", title: "T", coverURL: "c",
            chapters: [readerChapter("a", "1"), readerChapter("x", "2", external: "https://elsewhere"), readerChapter("b", "3")],
            startAt: "a"
        )
        #expect(opened)
        #expect(reader.isOpen)
        #expect(reader.chapters.map(\.id) == ["a", "b"])
        #expect(library.entry(for: "m1") != nil)
    }

    @MainActor
    @Test func startSessionRejectsUnknownChapter() {
        let (reader, _) = makeReaderFixture()
        let opened = reader.startSession(mangaId: "m1", title: "T", coverURL: "c", chapters: [readerChapter("a", "1")], startAt: "zzz")
        #expect(!opened)
        #expect(!reader.isOpen)
    }

    @MainActor
    @Test func chapterNavigationClampsAtBounds() {
        let (reader, _) = makeReaderFixture()
        reader.startSession(mangaId: "m1", title: "T", coverURL: "c", chapters: [readerChapter("a", "1")], startAt: "a")
        reader.prevChapter()
        #expect(reader.chapterIndex == 0)
        reader.nextChapter()
        #expect(reader.chapterIndex == 0)
    }

    @MainActor
    @Test func pageVisibilityRecordsPositionAndMarksReadOnLast() {
        let (reader, library) = makeReaderFixture()
        reader.startSession(mangaId: "m1", title: "T", coverURL: "c", chapters: [readerChapter("a", "1")], startAt: "a")
        reader.installPages(["p0", "p1", "p2"], resumeAt: nil)

        reader.pageBecameVisible(1)
        #expect(reader.currentPage == 1)
        #expect(library.entry(for: "m1")?.lastReadPage == 1)
        #expect(library.entry(for: "m1")?.readChapterIds.isEmpty == true)

        reader.pageBecameVisible(2)
        #expect(library.entry(for: "m1")?.readChapterIds == ["a"])
    }

    @MainActor
    @Test func jumpToPageClampsAndMarksLastRead() {
        let (reader, library) = makeReaderFixture()
        reader.startSession(mangaId: "m1", title: "T", coverURL: "c", chapters: [readerChapter("a", "1")], startAt: "a")
        reader.installPages(["p0", "p1", "p2"], resumeAt: nil)

        reader.jumpToPage(999)
        #expect(reader.currentPage == 2)
        #expect(library.entry(for: "m1")?.readChapterIds == ["a"])

        reader.jumpToPage(0)
        #expect(reader.currentPage == 0)
    }

    @MainActor
    @Test func stepAdvancesByModeStride() {
        let (reader, _) = makeReaderFixture()
        reader.startSession(mangaId: "m1", title: "T", coverURL: "c", chapters: [readerChapter("a", "1")], startAt: "a")
        reader.installPages(["p0", "p1", "p2", "p3"], resumeAt: nil)

        reader.pageMode = .single
        reader.step(forward: true)
        #expect(reader.currentPage == 1)
        reader.step(forward: false)
        #expect(reader.currentPage == 0)

        reader.pageMode = .double
        reader.step(forward: true)
        #expect(reader.currentPage == 2)
    }

    @MainActor
    @Test func stepWorksInScrollModes() {
        let (reader, _) = makeReaderFixture()
        reader.startSession(
            mangaId: "m1", title: "T", coverURL: "c",
            chapters: [readerChapter("a", "1"), readerChapter("b", "2")],
            startAt: "a"
        )
        reader.installPages(["p0", "p1"], resumeAt: nil)

        reader.pageMode = .verticalScroll
        reader.step(forward: true)
        #expect(reader.currentPage == 1)

        reader.step(forward: true)
        #expect(reader.chapterIndex == 1)

        reader.installPages(["c0", "c1"], resumeAt: nil)
        #expect(reader.currentPage == 0)

        reader.step(forward: false)
        #expect(reader.chapterIndex == 0)
    }


    @MainActor
    @Test func installPagesClampsResume() {
        let (reader, _) = makeReaderFixture()
        reader.startSession(mangaId: "m1", title: "T", coverURL: "c", chapters: [readerChapter("a", "1")], startAt: "a")
        reader.installPages(["p0", "p1"], resumeAt: 5)
        #expect(reader.currentPage == 1)
    }

    @MainActor
    @Test func closeResetsState() {
        let (reader, _) = makeReaderFixture()
        reader.startSession(mangaId: "m1", title: "T", coverURL: "c", chapters: [readerChapter("a", "1")], startAt: "a")
        reader.installPages(["p0"], resumeAt: nil)
        reader.close()
        #expect(!reader.isOpen)
        #expect(reader.pageURLs.isEmpty)
    }
}

@MainActor
private func makeInMemoryRepo() -> SwiftDataLibraryRepository {
    let container = try! ModelContainer(
        for: LibraryTitle.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    return SwiftDataLibraryRepository(container: container)
}

@Suite("Library persistence")
struct LibraryPersistenceTests {
    @MainActor
    @Test func upsertRoundTrip() {
        let repo = makeInMemoryRepo()
        let date = Date(timeIntervalSince1970: 1000)
        repo.upsert(LibraryEntry(
            mangaId: "m1", title: "T", coverUrl: "c",
            knownChapterIds: ["a", "b"], readChapterIds: ["a"],
            latestChapterNumber: 10, lastReadAt: date, lastReadChapterId: "a", lastReadPage: 5
        ))
        let all = repo.fetchAll()
        #expect(all.count == 1)
        let e = all[0]
        #expect(e.mangaId == "m1")
        #expect(e.knownChapterIds.sorted() == ["a", "b"])
        #expect(e.readChapterIds == ["a"])
        #expect(e.latestChapterNumber == 10)
        #expect(e.lastReadAt == date)
        #expect(e.lastReadChapterId == "a")
        #expect(e.lastReadPage == 5)
    }

    @MainActor
    @Test func upsertIsUniqueByMangaId() {
        let repo = makeInMemoryRepo()
        repo.upsert(LibraryEntry(mangaId: "m1", title: "First", coverUrl: "c", knownChapterIds: ["a"]))
        repo.upsert(LibraryEntry(mangaId: "m1", title: "Second", coverUrl: "c2", knownChapterIds: ["a", "b"]))
        let all = repo.fetchAll()
        #expect(all.count == 1)
        #expect(all[0].title == "Second")
        #expect(all[0].knownChapterIds.sorted() == ["a", "b"])
    }

    @MainActor
    @Test func recordReadPositionDefersPersistUntilFlush() {
        let repo = makeInMemoryRepo()
        let client = MangaDexClient()
        let settings = SettingsStore(defaults: UserDefaults(suiteName: "test.debounce.\(UUID().uuidString)")!)
        let library = LibraryModel(client: client, queue: DownloadQueue(client: client, settings: settings), repository: repo)
        library.record(mangaId: "m1", title: "T", coverURL: "c", chapterIds: ["a"])

        library.recordReadPosition(mangaId: "m1", chapterId: "a", page: 7)
        #expect(library.entry(for: "m1")?.lastReadPage == 7)
        #expect(repo.fetchAll().first?.lastReadPage == nil)

        library.flushReadPosition()
        #expect(repo.fetchAll().first?.lastReadPage == 7)
    }

    @MainActor
    @Test func flushWithNothingPendingIsNoOp() {
        let repo = makeInMemoryRepo()
        let client = MangaDexClient()
        let settings = SettingsStore(defaults: UserDefaults(suiteName: "test.debounce.\(UUID().uuidString)")!)
        let library = LibraryModel(client: client, queue: DownloadQueue(client: client, settings: settings), repository: repo)
        library.flushReadPosition()
        #expect(repo.fetchAll().isEmpty)
    }
}

@Suite("Library migration")
struct LibraryMigrationTests {
    private func writeLegacyFile() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(UUID().uuidString).json")
        let json = """
        {"version":1,"titles":[{"mangaId":"m1","title":"Legacy","coverUrl":"c","knownChapterIds":["a","b"]}]}
        """
        try! Data(json.utf8).write(to: url)
        return url
    }

    @MainActor
    @Test func importsLegacyEntriesIntoEmptyStore() {
        let url = writeLegacyFile()
        defer { try? FileManager.default.removeItem(at: url) }
        let repo = makeInMemoryRepo()
        LibraryMigrator.migrateIfNeeded(repository: repo, legacy: LegacyJSONLibraryStore(url: url))
        let all = repo.fetchAll()
        #expect(all.count == 1)
        #expect(all[0].mangaId == "m1")
        #expect(all[0].title == "Legacy")
        #expect(all[0].readChapterIds.isEmpty)
    }

    @MainActor
    @Test func migrationIsIdempotent() {
        let url = writeLegacyFile()
        defer { try? FileManager.default.removeItem(at: url) }
        let repo = makeInMemoryRepo()
        let legacy = LegacyJSONLibraryStore(url: url)
        LibraryMigrator.migrateIfNeeded(repository: repo, legacy: legacy)
        LibraryMigrator.migrateIfNeeded(repository: repo, legacy: legacy)
        #expect(repo.fetchAll().count == 1)
    }

    @MainActor
    @Test func noOpWhenStoreNotEmpty() {
        let url = writeLegacyFile()
        defer { try? FileManager.default.removeItem(at: url) }
        let repo = makeInMemoryRepo()
        repo.upsert(LibraryEntry(mangaId: "existing", title: "Existing", coverUrl: "c", knownChapterIds: []))
        LibraryMigrator.migrateIfNeeded(repository: repo, legacy: LegacyJSONLibraryStore(url: url))
        let ids = repo.fetchAll().map(\.mangaId).sorted()
        #expect(ids == ["existing"])
    }

    @Test func noOpWhenLegacyFileMissing() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(UUID().uuidString).json")
        #expect(LegacyJSONLibraryStore(url: url).load().isEmpty)
        #expect(LegacyJSONLibraryStore(url: url).fileExists() == false)
    }
}

@Suite("Library progress")
struct LibraryProgressTests {
    private func entry(read: Int, latest: Double?, lastReadAt: Date? = nil, title: String = "T") -> LibraryEntry {
        LibraryEntry(
            mangaId: UUID().uuidString, title: title, coverUrl: "",
            knownChapterIds: [], readChapterIds: (0..<read).map { "\($0)" },
            latestChapterNumber: latest, lastReadAt: lastReadAt
        )
    }

    @Test func fractionMath() {
        #expect(LibraryProgress.fraction(readCount: 271, latest: 271) == 1)
        #expect(LibraryProgress.fraction(readCount: 0, latest: 271) == 0)
        #expect(abs(LibraryProgress.fraction(readCount: 45, latest: 168) - 0.2678) < 0.001)
        #expect(LibraryProgress.fraction(readCount: 5, latest: nil) == 1)
        #expect(LibraryProgress.fraction(readCount: 0, latest: nil) == 0)
        #expect(LibraryProgress.fraction(readCount: 300, latest: 271) == 1)
    }

    @Test func filterClassification() {
        #expect(LibraryProgress.matches(entry(read: 0, latest: 100), .unread))
        #expect(!LibraryProgress.matches(entry(read: 5, latest: 100), .unread))
        #expect(LibraryProgress.matches(entry(read: 100, latest: 100), .completed))
        #expect(LibraryProgress.matches(entry(read: 5, latest: 100), .reading))
        #expect(!LibraryProgress.matches(entry(read: 100, latest: 100), .reading))
        #expect(LibraryProgress.matches(entry(read: 0, latest: 100), .all))
    }

    @Test func sortByProgressDescending() {
        let low = entry(read: 10, latest: 100, title: "Low")
        let high = entry(read: 90, latest: 100, title: "High")
        let result = LibraryProgress.sorted([low, high], by: .progress)
        #expect(result.map(\.title) == ["High", "Low"])
    }

    @Test func sortByRecentPutsNilLast() {
        let recent = entry(read: 1, latest: 10, lastReadAt: Date(timeIntervalSince1970: 2000), title: "Recent")
        let never = entry(read: 1, latest: 10, lastReadAt: nil, title: "Never")
        let result = LibraryProgress.sorted([never, recent], by: .recent)
        #expect(result.map(\.title) == ["Recent", "Never"])
    }

    @Test func sortByUnreadFirst() {
        let read = entry(read: 5, latest: 10, title: "Read")
        let unread = entry(read: 0, latest: 10, title: "Unread")
        let result = LibraryProgress.sorted([read, unread], by: .unread)
        #expect(result.map(\.title) == ["Unread", "Read"])
    }
}
