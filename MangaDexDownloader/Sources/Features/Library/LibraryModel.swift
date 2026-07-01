import Foundation
import Observation

struct LibraryRow: Identifiable, Sendable {
    let id: String
    let title: String
    let coverURL: String
    let chapterCount: Int
    let newCount: Int
}

@MainActor
@Observable
final class LibraryModel {
    private(set) var titles: [LibraryRow] = []
    private(set) var busy = false
    private(set) var error = ""

    @ObservationIgnored private let client: MangaDexClient
    @ObservationIgnored private let queue: DownloadQueue
    @ObservationIgnored private let repository: LibraryRepository
    @ObservationIgnored private var entries: [String: LibraryEntry] = [:]
    @ObservationIgnored private var newChapters: [String: [Chapter]] = [:]
    @ObservationIgnored private var pending = 0

    init(client: MangaDexClient, queue: DownloadQueue, repository: LibraryRepository) {
        self.client = client
        self.queue = queue
        self.repository = repository
        for entry in repository.load() {
            entries[entry.mangaId] = entry
        }
        reload()
    }

    func record(mangaId: String, title: String, coverURL: String, chapterIds: [String]) {
        guard !mangaId.isEmpty else { return }
        var known = Set(entries[mangaId]?.knownChapterIds ?? [])
        known.formUnion(chapterIds)
        entries[mangaId] = LibraryEntry(
            mangaId: mangaId,
            title: title,
            coverUrl: coverURL,
            knownChapterIds: Array(known)
        )
        persist()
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
        let entry = entries[mangaId]
        let title = entry?.title ?? ""
        let jobs = chapters
            .filter { ($0.externalURL ?? "").isEmpty }
            .map { DownloadJob(id: UUID(), mangaTitle: title, chapter: $0) }
        if !jobs.isEmpty { queue.enqueue(jobs) }
        var known = Set(entry?.knownChapterIds ?? [])
        known.formUnion(chapters.map(\.id))
        entries[mangaId] = LibraryEntry(
            mangaId: mangaId,
            title: title,
            coverUrl: entry?.coverUrl ?? "",
            knownChapterIds: Array(known)
        )
        newChapters[mangaId] = []
        persist()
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
            reload()
        } catch {
            self.error = (error as? APIError)?.errorDescription ?? "\(error)"
        }
    }

    private func persist() {
        repository.save(Array(entries.values))
    }

    private func reload() {
        titles = entries.values
            .map { entry in
                LibraryRow(
                    id: entry.mangaId,
                    title: entry.title,
                    coverURL: entry.coverUrl,
                    chapterCount: entry.knownChapterIds.count,
                    newCount: newChapters[entry.mangaId]?.count ?? 0
                )
            }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }
}
