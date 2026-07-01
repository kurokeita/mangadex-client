import Foundation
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

        store.maxConcurrentDownloads = 12
        store.delayMs = 1000
        store.destination = "/tmp/custom"
        store.overwritePolicy = .overwrite
        store.outputCbz = true
        store.outputFolder = false
        store.dataSaver = true
        store.showNSFW = true

        store.resetToDefaults()

        #expect(store.maxConcurrentDownloads == 4)
        #expect(store.delayMs == 300)
        #expect(store.destination == SettingsStore.defaultDestination())
        #expect(store.overwritePolicy == .skip)
        #expect(store.outputCbz == false)
        #expect(store.outputFolder == true)
        #expect(store.dataSaver == false)
        #expect(store.showNSFW == false)
    }

    @MainActor
    @Test func clampsConcurrencyToUpperBound() {
        let (store, suiteName, defaults) = makeStore()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        store.maxConcurrentDownloads = 999
        #expect(store.maxConcurrentDownloads == 20)
    }

    @MainActor
    @Test func defaultOutputIsImageFolderOnly() {
        let (store, suiteName, defaults) = makeStore()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        #expect(store.outputFolder == true)
        #expect(store.outputCbz == false)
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
