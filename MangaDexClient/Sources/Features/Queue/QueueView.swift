import SwiftUI

struct QueueView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let queue = model.queue
        Group {
            if queue.tasks.isEmpty {
                ContentUnavailableView(
                    "Queue is empty",
                    systemImage: "arrow.down.circle",
                    description: Text("Select chapters from a title to start downloading")
                )
            } else {
                List(queue.tasks) { task in
                    QueueRow(task: task)
                }
            }
        }
        .navigationTitle("Queue")
        .toolbar {
            ToolbarItemGroup {
                if queue.paused {
                    Button("Resume", systemImage: "play.fill") { queue.resumeAll() }
                } else {
                    Button("Pause", systemImage: "pause.fill") { queue.pauseAll() }
                        .disabled(!queue.active)
                }
                Button("Cancel", systemImage: "stop.fill") { queue.cancelAll() }
                    .disabled(!queue.active)
                Button("Retry failed", systemImage: "arrow.clockwise") { queue.retryFailed() }
            }
        }
    }
}

struct QueueRow: View {
    let task: DownloadTaskVM

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(task.title).lineLimit(1)
                Spacer()
                Text(task.status.rawValue.capitalized)
                    .font(.caption)
                    .foregroundStyle(statusColor)
            }
            if task.status == .running && task.pagesTotal > 0 {
                ProgressView(value: task.progress) {
                    Text("\(task.pagesDone) / \(task.pagesTotal)").font(.caption2)
                }
            }
            if let error = task.error, !error.isEmpty {
                Text(error).font(.caption2).foregroundStyle(.red).lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }

    private var statusColor: Color {
        switch task.status {
        case .done: .green
        case .failed: .red
        case .cancelled, .skipped: .secondary
        default: .primary
        }
    }
}

#if DEBUG
#Preview {
    QueueView()
        .environment(AppModel())
        .frame(width: 700, height: 500)
}
#endif
