import Foundation

enum ReaderPageMode: String, CaseIterable, Identifiable {
    case single, double, verticalScroll, horizontalScroll
    var id: String { rawValue }
    var title: String {
        switch self {
        case .single: return "Single Page"
        case .double: return "Double Page"
        case .verticalScroll: return "Vertical Scroll"
        case .horizontalScroll: return "Horizontal Scroll"
        }
    }
    var isPaged: Bool { self == .single || self == .double }
}

enum ReaderFitMode: String, CaseIterable, Identifiable {
    case fit, original
    var id: String { rawValue }
    var title: String {
        switch self {
        case .fit: return "Fit"
        case .original: return "Original"
        }
    }
}

@MainActor
@Observable
final class ReaderModel {
    private(set) var isOpen = false
    private(set) var mangaId = ""
    private(set) var mangaTitle = ""
    private(set) var chapters: [Chapter] = []
    private(set) var chapterIndex = 0
    private(set) var pageURLs: [String] = []
    private(set) var loadingPages = false
    private(set) var error = ""

    var currentPage = 0
    var pageMode: ReaderPageMode = .verticalScroll { didSet { if !isSettingUp { persistSettings() } } }
    var fitMode: ReaderFitMode = .fit { didSet { if !isSettingUp { persistSettings() } } }
    var isRTL = false { didSet { if !isSettingUp { persistSettings() } } }
    var showProgressBar = true { didSet { if !isSettingUp { persistSettings() } } }
    var sidebarCollapsed = false

    @ObservationIgnored private let loader: ReaderPageLoader
    @ObservationIgnored private let library: LibraryModel
    @ObservationIgnored private let globalSettings: SettingsStore
    @ObservationIgnored private let settingsStore: ReaderSettingsStore
    @ObservationIgnored private var loadToken = 0
    @ObservationIgnored private var isSettingUp = false

    init(loader: ReaderPageLoader, library: LibraryModel, globalSettings: SettingsStore, settingsStore: ReaderSettingsStore = ReaderSettingsStore()) {
        self.loader = loader
        self.library = library
        self.globalSettings = globalSettings
        self.settingsStore = settingsStore
    }

    private func persistSettings() {
        guard !mangaId.isEmpty else { return }
        settingsStore.save(mangaId, pageMode: pageMode, fitMode: fitMode, isRTL: isRTL, showProgressBar: showProgressBar)
    }

    var currentChapter: Chapter? {
        chapters.indices.contains(chapterIndex) ? chapters[chapterIndex] : nil
    }

    var chapterLabel: String {
        guard let number = currentChapter?.chapter else { return "Oneshot" }
        return "Chapter \(number)"
    }

    var hasNextChapter: Bool { chapterIndex + 1 < chapters.count }
    var hasPrevChapter: Bool { chapterIndex > 0 }

    func open(mangaId: String, title: String, coverURL: String, chapters: [Chapter], startAt chapterId: String) {
        guard startSession(mangaId: mangaId, title: title, coverURL: coverURL, chapters: chapters, startAt: chapterId) else { return }
        loadCurrentChapter()
    }

    @discardableResult
    func startSession(mangaId: String, title: String, coverURL: String, chapters: [Chapter], startAt chapterId: String) -> Bool {
        let readable = chapters.filter { ($0.externalURL ?? "").isEmpty }
        guard let index = readable.firstIndex(where: { $0.id == chapterId }) else { return false }
        self.isSettingUp = true
        self.mangaId = mangaId
        let saved = settingsStore.load(mangaId)
        self.pageMode = saved?.pageMode ?? globalSettings.readerPageMode
        self.fitMode = saved?.fitMode ?? globalSettings.readerFitMode
        self.isRTL = saved?.isRTL ?? globalSettings.readerIsRTL
        self.showProgressBar = saved?.showProgressBar ?? globalSettings.readerShowProgressBar
        self.isSettingUp = false
        self.mangaTitle = title
        self.chapters = readable
        self.chapterIndex = index
        self.isOpen = true
        self.pageURLs = []
        self.currentPage = 0
        library.recordOnOpen(mangaId: mangaId, title: title, coverURL: coverURL)
        return true
    }

    func close() {
        library.flushReadPosition()
        isOpen = false
        pageURLs = []
        chapters = []
        error = ""
        currentPage = 0
        chapterIndex = 0
    }

    func openChapter(at index: Int, landOnLastPage: Bool = false) {
        guard chapters.indices.contains(index) else { return }
        library.flushReadPosition()
        chapterIndex = index
        currentPage = 0
        loadCurrentChapter(landOnLastPage: landOnLastPage)
    }

    private func loadCurrentChapter(landOnLastPage: Bool = false) {
        guard let chapter = currentChapter else { return }
        pageURLs = []
        error = ""
        loadingPages = true
        let resume: Int? = landOnLastPage ? Int.max : resumePage(for: chapter.id)
        loadToken += 1
        let token = loadToken
        Task { await loadPages(chapter: chapter, resumeAt: resume, token: token) }
    }

    func nextChapter() { openChapter(at: chapterIndex + 1) }
    func prevChapter() { openChapter(at: chapterIndex - 1) }

    func step(forward: Bool) {
        guard !pageURLs.isEmpty else { return }
        let stride = pageMode == .double ? 2 : 1
        if forward {
            let next = currentPage + stride
            if next >= pageURLs.count {
                if hasNextChapter { nextChapter() }
            } else {
                currentPage = next
            }
        } else {
            let previous = currentPage - stride
            if previous < 0 {
                if hasPrevChapter { openChapter(at: chapterIndex - 1, landOnLastPage: true) }
            } else {
                currentPage = previous
            }
        }
    }

    func jumpToPage(_ number: Int) {
        guard !pageURLs.isEmpty else { return }
        let clamped = min(max(number - 1, 0), pageURLs.count - 1)
        pageBecameVisible(clamped)
    }

    func pageBecameVisible(_ index: Int) {
        guard let chapter = currentChapter, pageURLs.indices.contains(index) else { return }
        currentPage = index
        library.recordReadPosition(mangaId: mangaId, chapterId: chapter.id, page: index)
        if index == pageURLs.count - 1 {
            library.markChapterRead(mangaId: mangaId, chapterId: chapter.id)
        }
    }

    func pageData(at index: Int) async throws -> Data {
        guard pageURLs.indices.contains(index) else {
            throw URLError(.cancelled)
        }
        let url = pageURLs[index]
        return try await loader.pageData(at: url)
    }

    func installPages(_ urls: [String], resumeAt: Int?) {
        pageURLs = urls
        loadingPages = false
        currentPage = min(max(resumeAt ?? 0, 0), max(urls.count - 1, 0))
    }

    private func loadPages(chapter: Chapter, resumeAt: Int?, token: Int) async {
        do {
            let urls = try await loader.pageURLs(for: chapter, mangaTitle: mangaTitle, destinationURL: URL(fileURLWithPath: globalSettings.destination))
            guard token == loadToken else { return }
            installPages(urls, resumeAt: resumeAt)
        } catch {
            guard token == loadToken else { return }
            loadingPages = false
            self.error = (error as? APIError)?.errorDescription ?? "\(error)"
        }
    }

    private func resumePage(for chapterId: String) -> Int? {
        guard let entry = library.entry(for: mangaId) else { return nil }
        if let page = entry.readPositions[chapterId] {
            return page
        }
        if entry.lastReadChapterId == chapterId {
            return entry.lastReadPage
        }
        return nil
    }
}

#if DEBUG
extension AppModel {
    @MainActor
    static func readerPreview(pageMode: ReaderPageMode = .single) -> AppModel {
        let model = AppModel(inMemory: true)
        let chapters = (1...6).map {
            Chapter(id: "c\($0)", volume: nil, chapter: "\($0)", title: nil, language: "en",
                    pages: 16, externalURL: nil, groupIDs: [], groupNames: [], publishedAt: nil)
        }
        model.reader.startSession(mangaId: "preview", title: "Maiko-san Chi no Makanai-san",
                                  coverURL: "", chapters: chapters, startAt: "c1")
        model.reader.installPages((1...16).map { "preview://page/\($0)" }, resumeAt: 7)
        model.reader.pageMode = pageMode
        return model
    }
}
#endif
