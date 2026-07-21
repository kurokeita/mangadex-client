import Foundation
import Observation

struct LibraryRow: Identifiable, Sendable {
    let id: String
    let title: String
    let coverURL: String
    let chapterCount: Int
    let readCount: Int
    let latestChapterNumber: Double?
    let newCount: Int
    let lastReadAt: Date?
}

@MainActor
@Observable
final class LibraryModel {
    private(set) var titles: [LibraryRow] = []
    private(set) var memberIds: Set<String> = []
    private(set) var busy = false
    private(set) var error = ""
    var filter: LibraryFilter = .all { didSet { reload() } }
    var sort: LibrarySort = .recent { didSet { reload() } }
    var navigationPath: [String] = []

    @ObservationIgnored private let client: MangaDexClient
    @ObservationIgnored private let queue: DownloadQueue
    @ObservationIgnored private let repository: LibraryRepository
    @ObservationIgnored private var entries: [String: LibraryEntry] = [:]
    @ObservationIgnored private var newChapters: [String: [Chapter]] = [:]
    @ObservationIgnored private var pending = 0
    @ObservationIgnored private var pendingWriteId: String?
    @ObservationIgnored private var writeDebounce: Task<Void, Never>?

    private static let writeDebounceInterval: Duration = .seconds(2)

    init(client: MangaDexClient, queue: DownloadQueue, repository: LibraryRepository) {
        self.client = client
        self.queue = queue
        self.repository = repository
        for entry in repository.fetchAll() {
            entries[entry.mangaId] = entry
        }
        reload()
    }

    func record(mangaId: String, title: String, coverURL: String, chapterIds: [String]) {
        guard !mangaId.isEmpty else { return }
        var entry = entries[mangaId] ?? LibraryEntry(mangaId: mangaId, title: title, coverUrl: coverURL, knownChapterIds: [])
        var known = Set(entry.knownChapterIds)
        known.formUnion(chapterIds)
        entry = LibraryEntry(
            mangaId: mangaId,
            title: title,
            coverUrl: coverURL,
            knownChapterIds: Array(known),
            readChapterIds: entry.readChapterIds,
            latestChapterNumber: entry.latestChapterNumber,
            lastReadAt: entry.lastReadAt,
            lastReadChapterId: entry.lastReadChapterId,
            lastReadPage: entry.lastReadPage,
            readPositions: entry.readPositions
        )
        store(entry)
    }

    func recordOnOpen(mangaId: String, title: String, coverURL: String) {
        guard !mangaId.isEmpty, entries[mangaId] == nil else { return }
        store(LibraryEntry(mangaId: mangaId, title: title, coverUrl: coverURL, knownChapterIds: []))
    }

    func seedBaselineIfEmpty(mangaId: String, chapterIds: [String]) {
        guard var entry = entries[mangaId], entry.knownChapterIds.isEmpty, !chapterIds.isEmpty else { return }
        entry.knownChapterIds = chapterIds
        store(entry)
    }

    func entry(for mangaId: String) -> LibraryEntry? {
        entries[mangaId]
    }

    func resetProgress(_ mangaId: String) {
        guard var entry = entries[mangaId] else { return }
        entry.readChapterIds = []
        entry.readPositions = [:]
        entry.lastReadChapterId = nil
        entry.lastReadPage = nil
        entry.lastReadAt = nil
        store(entry)
    }

    func remove(_ mangaId: String) {
        entries[mangaId] = nil
        newChapters[mangaId] = nil
        repository.delete(mangaId)
        reload()
    }

    func markChapterRead(mangaId: String, chapterId: String) {
        guard var entry = entries[mangaId] else { return }
        var read = Set(entry.readChapterIds)
        read.insert(chapterId)
        entry.readChapterIds = Array(read)
        entry.lastReadAt = Date()
        store(entry)
    }

    func recordReadPosition(mangaId: String, chapterId: String, page: Int) {
        guard var entry = entries[mangaId] else { return }
        entry.lastReadChapterId = chapterId
        entry.lastReadPage = page
        entry.readPositions[chapterId] = page
        entry.lastReadAt = Date()
        entries[mangaId] = entry
        pendingWriteId = mangaId
        writeDebounce?.cancel()
        writeDebounce = Task { [weak self] in
            try? await Task.sleep(for: Self.writeDebounceInterval)
            if Task.isCancelled { return }
            self?.flushReadPosition()
        }
    }

    func flushReadPosition() {
        writeDebounce?.cancel()
        writeDebounce = nil
        guard let id = pendingWriteId, let entry = entries[id] else { return }
        pendingWriteId = nil
        repository.upsert(entry)
        reload()
    }

    func checkAll() {
        for id in entries.keys { startScan(id) }
    }

    func checkOne(_ mangaId: String) {
        startScan(mangaId)
    }

    func queueNew(_ mangaId: String) {
        guard let chapters = newChapters[mangaId], !chapters.isEmpty else { return }
        guard var entry = entries[mangaId] else { return }
        let jobs = DownloadJob.group(
            mangaID: entry.mangaId,
            mangaTitle: entry.title,
            chapters: chapters.filter { ($0.externalURL ?? "").isEmpty },
            mergeVolume: queue.mergeVolumeCbz,
            volumeWidth: Naming.volumeNumberWidth(chapters.compactMap(\.volume))
        )
        if !jobs.isEmpty { queue.enqueue(jobs) }
        var known = Set(entry.knownChapterIds)
        known.formUnion(chapters.map(\.id))
        entry.knownChapterIds = Array(known)
        newChapters[mangaId] = []
        store(entry)
    }

    private func store(_ entry: LibraryEntry) {
        entries[entry.mangaId] = entry
        repository.upsert(entry)
        reload()
    }

    private func startScan(_ mangaId: String) {
        guard entries[mangaId] != nil else { return }
        error = ""
        pending += 1
        busy = true
        Task { await scan(mangaId) }
    }

    private func scan(_ mangaId: String) async {
        defer {
            pending = max(0, pending - 1)
            if pending == 0 { busy = false }
        }
        do {
            let known = Set(entries[mangaId]?.knownChapterIds ?? [])
            let feed = try await client.getMangaFeed(mangaId)
            let fresh = feed.filter { !known.contains($0.id) }
            newChapters[mangaId] = fresh
            if var entry = entries[mangaId] {
                entry.latestChapterNumber = feed.compactMap { Double($0.chapter ?? "") }.max()
                entries[mangaId] = entry
                repository.upsert(entry)
            }
            reload()
        } catch {
            self.error = (error as? APIError)?.errorDescription ?? "\(error)"
        }
    }

    private func reload() {
        memberIds = Set(entries.keys)
        let matched = entries.values.filter { LibraryProgress.matches($0, filter) }
        titles = LibraryProgress.sorted(matched, by: sort).map { entry in
            LibraryRow(
                id: entry.mangaId,
                title: entry.title,
                coverURL: entry.coverUrl,
                chapterCount: entry.knownChapterIds.count,
                readCount: entry.readChapterIds.count,
                latestChapterNumber: entry.latestChapterNumber,
                newCount: newChapters[entry.mangaId]?.count ?? 0,
                lastReadAt: entry.lastReadAt
            )
        }
    }
}
