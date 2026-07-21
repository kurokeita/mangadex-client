import Foundation
import Observation

struct DownloadTaskVM: Identifiable, Sendable {
    let id: UUID
    let chapterIds: [String]
    let title: String
    var status: TaskStatus
    var pagesDone: Int
    var pagesTotal: Int
    var error: String?

    var progress: Double {
        pagesTotal > 0 ? Double(pagesDone) / Double(pagesTotal) : 0
    }
}

@MainActor
@Observable
final class DownloadQueue {
    private(set) var tasks: [DownloadTaskVM] = []
    private(set) var active = false
    private(set) var paused = false

    @ObservationIgnored private let client: MangaDexClient
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private var jobs: [UUID: DownloadJob] = [:]
    @ObservationIgnored private var taskIndex: [UUID: Int] = [:]
    @ObservationIgnored private var pauseGate = PauseGate()
    @ObservationIgnored private var engineTask: Task<Void, Never>?
    @ObservationIgnored private var cancelled = false

    private static let terminal: Set<TaskStatus> = [.done, .skipped, .failed, .cancelled]

    init(client: MangaDexClient, settings: SettingsStore) {
        self.client = client
        self.settings = settings
    }

    var mergeVolumeCbz: Bool { settings.volumeCbz }

    func enqueue(_ newJobs: [DownloadJob]) {
        guard !newJobs.isEmpty else { return }
        for job in newJobs {
            jobs[job.id] = job
            taskIndex[job.id] = tasks.count
            let label = job.mergedVolume.map { Naming.volumeLabel($0, padWidth: job.volumePadWidth) }
                ?? Naming.chapterBasename(job.chapter)
            tasks.append(
                DownloadTaskVM(
                    id: job.id,
                    chapterIds: job.chapters.map(\.id),
                    title: "\(job.mangaTitle) — \(label)",
                    status: .pending,
                    pagesDone: 0,
                    pagesTotal: 0,
                    error: nil
                )
            )
        }
        maybeStart()
    }

    func pauseAll() {
        paused = true
        let gate = pauseGate
        Task { await gate.pause() }
    }

    func resumeAll() {
        paused = false
        let gate = pauseGate
        Task { await gate.resume() }
    }

    func cancelAll() {
        cancelled = true
        engineTask?.cancel()
        let gate = pauseGate
        Task { await gate.resume() }
        for index in tasks.indices where tasks[index].status == .pending {
            tasks[index].status = .cancelled
        }
    }

    func retryFailed() {
        for index in tasks.indices where tasks[index].status == .failed || tasks[index].status == .cancelled {
            tasks[index].status = .pending
            tasks[index].pagesDone = 0
            tasks[index].error = nil
        }
        maybeStart()
    }

    private func maybeStart() {
        guard !active else { return }
        active = true
        engineTask = Task { await runLoop() }
    }

    private func runLoop() async {
        while true {
            let batch = tasks.filter { $0.status == .pending }.compactMap { jobs[$0.id] }
            if batch.isEmpty { break }

            let engine = DownloadEngine(client: client, options: settings.downloadOptions)
            let gate = PauseGate()
            pauseGate = gate
            if paused { await gate.pause() }

            let (stream, continuation) = AsyncStream.makeStream(of: TaskProgress.self)
            let worker = Task.detached {
                await engine.run(jobs: batch, pauseGate: gate) { progress in
                    continuation.yield(progress)
                }
                continuation.finish()
            }
            for await progress in stream {
                apply(progress)
            }
            await worker.value

            if cancelled {
                for index in tasks.indices where !Self.terminal.contains(tasks[index].status) {
                    tasks[index].status = .cancelled
                }
                cancelled = false
                break
            }
        }
        active = false
    }

    private func apply(_ progress: TaskProgress) {
        guard let index = taskIndex[progress.id] else { return }
        tasks[index].status = progress.status
        tasks[index].pagesDone = progress.pagesDone
        tasks[index].pagesTotal = progress.pagesTotal
        tasks[index].error = progress.error
    }
}
