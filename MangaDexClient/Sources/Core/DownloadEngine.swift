import Foundation

struct DownloadOptions: Sendable {
    var threads: Int
    var delayMs: Int
    var destination: String
    var overwrite: OverwritePolicy
    var cbz: Bool
    var folder: Bool
    var volumeCbz: Bool
}

enum TaskStatus: String, Sendable {
    case pending
    case running
    case done
    case skipped
    case failed
    case cancelled
}

struct DownloadJob: Sendable, Identifiable {
    let id: UUID
    let mangaID: String
    let mangaTitle: String
    let chapters: [Chapter]
    let mergedVolume: String?
    let volumePadWidth: Int

    var chapter: Chapter { chapters[0] }

    init(id: UUID, mangaID: String, mangaTitle: String, chapter: Chapter) {
        self.id = id
        self.mangaID = mangaID
        self.mangaTitle = mangaTitle
        self.chapters = [chapter]
        self.mergedVolume = nil
        self.volumePadWidth = 1
    }

    init(id: UUID, mangaID: String, mangaTitle: String, volume: String, chapters: [Chapter], volumePadWidth: Int) {
        self.id = id
        self.mangaID = mangaID
        self.mangaTitle = mangaTitle
        self.chapters = chapters
        self.mergedVolume = volume
        self.volumePadWidth = volumePadWidth
    }

    static func group(mangaID: String, mangaTitle: String, chapters: [Chapter], mergeVolume: Bool, volumeWidth: Int) -> [DownloadJob] {
        guard mergeVolume else {
            return chapters.map { DownloadJob(id: UUID(), mangaID: mangaID, mangaTitle: mangaTitle, chapter: $0) }
        }
        var jobs: [DownloadJob] = []
        var byVolume: [String: [Chapter]] = [:]
        var order: [String] = []
        for chapter in chapters {
            let volume = chapter.volume ?? ""
            if volume.isEmpty {
                jobs.append(DownloadJob(id: UUID(), mangaID: mangaID, mangaTitle: mangaTitle, chapter: chapter))
            } else {
                if byVolume[volume] == nil { order.append(volume) }
                byVolume[volume, default: []].append(chapter)
            }
        }
        for volume in order {
            let sorted = (byVolume[volume] ?? []).sorted { sortKey($0) < sortKey($1) }
            jobs.append(DownloadJob(
                id: UUID(),
                mangaID: mangaID,
                mangaTitle: mangaTitle,
                volume: volume,
                chapters: sorted,
                volumePadWidth: volumeWidth
            ))
        }
        return jobs
    }

    private static func sortKey(_ chapter: Chapter) -> Double {
        chapter.chapter.flatMap(Double.init) ?? .greatestFiniteMagnitude
    }
}

struct TaskProgress: Sendable {
    let id: UUID
    var status: TaskStatus
    var pagesDone: Int
    var pagesTotal: Int
    var error: String?
    var outputs: [String]
}

actor PauseGate {
    private var paused = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func pause() { paused = true }

    func resume() {
        paused = false
        let pending = waiters
        waiters.removeAll()
        for waiter in pending { waiter.resume() }
    }

    func wait() async {
        if !paused { return }
        await withCheckedContinuation { waiters.append($0) }
    }
}

struct DownloadEngine: Sendable {
    let client: MangaDexClient
    let options: DownloadOptions
    private let session: URLSession
    private let maxRetries: Int
    private let backoffBase: Double

    init(client: MangaDexClient, options: DownloadOptions, maxRetries: Int = 4, backoffBase: Double = 0.5) {
        self.client = client
        self.options = options
        self.maxRetries = maxRetries
        self.backoffBase = backoffBase
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 60
        config.httpAdditionalHeaders = ["User-Agent": MangaDexClient.defaultUserAgent]
        self.session = URLSession(configuration: config)
    }

    func run(
        jobs: [DownloadJob],
        pauseGate: PauseGate,
        progress: @Sendable @escaping (TaskProgress) -> Void
    ) async {
        let limit = max(1, options.threads)
        await withTaskGroup(of: Void.self) { group in
            var index = 0
            while index < min(limit, jobs.count) {
                let job = jobs[index]
                group.addTask { await runJob(job, pauseGate: pauseGate, progress: progress) }
                index += 1
            }
            while await group.next() != nil {
                if index < jobs.count {
                    let job = jobs[index]
                    group.addTask { await runJob(job, pauseGate: pauseGate, progress: progress) }
                    index += 1
                }
            }
        }
    }

    private func runJob(
        _ job: DownloadJob,
        pauseGate: PauseGate,
        progress: @Sendable (TaskProgress) -> Void
    ) async {
        if Task.isCancelled { return }
        if let volume = job.mergedVolume {
            await runVolumeJob(job, volume: volume, pauseGate: pauseGate, progress: progress)
            return
        }
        let chapter = job.chapter
        var state = TaskProgress(id: job.id, status: .running, pagesDone: 0, pagesTotal: 0, error: nil, outputs: [])

        if let external = chapter.externalURL, !external.isEmpty {
            state.status = .skipped
            state.error = "external chapter"
            progress(state)
            return
        }

        do {
            progress(state)
            await pauseGate.wait()

            let root = URL(fileURLWithPath: options.destination)
                .appendingPathComponent(Naming.seriesDirname(job.mangaTitle))
            let base = Naming.chapterBasename(chapter)
            let policy = options.overwrite
            let cbzTarget = options.cbz
                ? OutputWriter.resolveTarget(root.appendingPathComponent("\(base).cbz"), policy: policy)
                : nil
            let folderTarget = options.folder
                ? OutputWriter.resolveTarget(root.appendingPathComponent(base), policy: policy)
                : nil

            let cbzInvalid = options.cbz && cbzTarget == nil
            let folderInvalid = options.folder && folderTarget == nil
            let cbzHandled = !options.cbz || cbzInvalid
            let folderHandled = !options.folder || folderInvalid

            if cbzHandled && folderHandled {
                state.status = .skipped
                progress(state)
                return
            }

            let server = try await client.getAtHomeServer(chapter.id)
            let urls = server.pageURLs()
            state.pagesTotal = urls.count
            progress(state)

            var pages: [Page] = []
            for (offset, url) in urls.enumerated() {
                await pauseGate.wait()
                if Task.isCancelled { return }
                let data = try await downloadPage(url)
                pages.append(Page(name: Naming.pageFilename(index: offset + 1, url: url), data: data))
                state.pagesDone = offset + 1
                progress(state)
            }

            let comicInfo = ComicInfo.build(mangaTitle: job.mangaTitle, chapter: chapter, pageCount: pages.count)
            if let cbzTarget {
                try OutputWriter.writeCBZ(cbzTarget, pages: pages, comicInfo: comicInfo)
                state.outputs.append(cbzTarget.path)
            }
            if let folderTarget {
                if policy == .overwrite {
                    try? FileManager.default.removeItem(at: folderTarget)
                }
                try OutputWriter.writeFolder(folderTarget, pages: pages, comicInfo: comicInfo)
                state.outputs.append(folderTarget.path)
            }

            state.status = .done
            progress(state)
        } catch {
            state.status = .failed
            state.error = error.localizedDescription
            progress(state)
        }
    }

    private func runVolumeJob(
        _ job: DownloadJob,
        volume: String,
        pauseGate: PauseGate,
        progress: @Sendable (TaskProgress) -> Void
    ) async {
        var state = TaskProgress(id: job.id, status: .running, pagesDone: 0, pagesTotal: 0, error: nil, outputs: [])
        let chapters = job.chapters.filter { ($0.externalURL ?? "").isEmpty }
        if chapters.isEmpty {
            state.status = .skipped
            state.error = "external chapters"
            progress(state)
            return
        }

        do {
            progress(state)
            await pauseGate.wait()

            let root = URL(fileURLWithPath: options.destination)
                .appendingPathComponent(Naming.seriesDirname(job.mangaTitle))
            let base = Naming.volumeBasename(mangaTitle: job.mangaTitle, volume: volume, padWidth: job.volumePadWidth)
            guard let cbzTarget = OutputWriter.resolveTarget(
                root.appendingPathComponent("\(base).cbz"),
                policy: options.overwrite
            ) else {
                state.status = .skipped
                progress(state)
                return
            }

            let padWidth = Naming.volumePadWidth(chapters)
            var pages: [Page] = []
            if let cover = await volumeCover(mangaID: job.mangaID, volume: volume, language: chapters.first?.language) {
                pages.append(cover)
            }

            var toDownload: [(subdir: String, urls: [String])] = []
            for chapter in chapters {
                await pauseGate.wait()
                if Task.isCancelled { return }
                let urls = try await client.getAtHomeServer(chapter.id).pageURLs()
                toDownload.append((Naming.volumeChapterSubdir(chapter, padWidth: padWidth), urls))
            }
            state.pagesDone = pages.count
            state.pagesTotal = pages.count + toDownload.reduce(0) { $0 + $1.urls.count }
            progress(state)

            for (subdir, urls) in toDownload {
                for (offset, url) in urls.enumerated() {
                    await pauseGate.wait()
                    if Task.isCancelled { return }
                    let data = try await downloadPage(url)
                    let name = "\(subdir)/\(Naming.pageFilename(index: offset + 1, url: url))"
                    pages.append(Page(name: name, data: data))
                    state.pagesDone += 1
                    progress(state)
                }
            }

            let comicInfo = ComicInfo.buildVolume(
                mangaTitle: job.mangaTitle,
                volume: volume,
                chapters: chapters,
                pageCount: pages.count
            )
            try OutputWriter.writeCBZ(cbzTarget, pages: pages, comicInfo: comicInfo)
            state.outputs.append(cbzTarget.path)
            state.status = .done
            progress(state)
        } catch {
            state.status = .failed
            state.error = error.localizedDescription
            progress(state)
        }
    }

    private func volumeCover(mangaID: String, volume: String, language: String?) async -> Page? {
        guard let covers = try? await client.getCovers(mangaID) else { return nil }
        let matching = covers.filter { $0.volume == volume }
        guard let chosen = matching.first(where: { $0.locale == language }) ?? matching.first else { return nil }
        guard let data = try? await downloadPage(client.coverURL(mangaID: mangaID, fileName: chosen.fileName)) else {
            return nil
        }
        var ext = (chosen.fileName as NSString).pathExtension
        if ext.isEmpty { ext = "jpg" }
        // "!" prefix sorts the cover ahead of the "Chapter …" subfolders in readers.
        return Page(name: "!000_cover.\(ext)", data: data)
    }

    private func backoffDelay(_ attempt: Int) -> Double {
        backoffBase * pow(2.0, Double(attempt)) + Double.random(in: 0..<0.1)
    }

    private func downloadPage(_ url: String) async throws -> Data {
        var lastError: Error?
        for attempt in 0...maxRetries {
            if options.delayMs > 0 {
                try? await Task.sleep(for: .milliseconds(options.delayMs))
            }
            guard let requestURL = URL(string: url) else { throw APIError.malformed }
            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await session.data(from: requestURL)
            } catch {
                lastError = error
                try? await Task.sleep(for: .seconds(backoffDelay(attempt)))
                continue
            }
            guard let http = response as? HTTPURLResponse else { throw APIError.malformed }
            let code = http.statusCode
            if code == 429 {
                let header = http.value(forHTTPHeaderField: "Retry-After")
                let delay = header.flatMap(Double.init) ?? backoffDelay(attempt)
                try? await Task.sleep(for: .seconds(delay))
                continue
            }
            if code >= 500 {
                lastError = APIError.status(code: code, errors: [])
                try? await Task.sleep(for: .seconds(backoffDelay(attempt)))
                continue
            }
            if code >= 400 { throw APIError.status(code: code, errors: []) }
            return data
        }
        if let apiError = lastError as? APIError { throw apiError }
        throw APIError.transport(underlying: lastError.map { String(describing: $0) } ?? url)
    }
}
