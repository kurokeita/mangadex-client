import Foundation

struct DownloadOptions: Sendable {
    var threads: Int
    var delayMs: Int
    var destination: String
    var overwrite: OverwritePolicy
    var cbz: Bool
    var folder: Bool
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
    let mangaTitle: String
    let chapter: Chapter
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
