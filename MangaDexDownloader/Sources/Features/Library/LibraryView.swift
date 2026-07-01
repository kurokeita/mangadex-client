import SwiftUI

struct LibraryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let library = model.library
        Group {
            if library.titles.isEmpty {
                ContentUnavailableView(
                    "Library is empty",
                    systemImage: "books.vertical",
                    description: Text("Downloaded titles are tracked here")
                )
            } else {
                List(library.titles) { row in
                    LibraryRowView(row: row) { library.checkOne(row.id) } queueNew: { library.queueNew(row.id) }
                }
            }
        }
        .navigationTitle("Library")
        .toolbar {
            ToolbarItem {
                Button("Check all", systemImage: "arrow.clockwise") { library.checkAll() }
                    .disabled(library.titles.isEmpty || library.busy)
            }
        }
        .overlay {
            if library.busy { ProgressView() }
        }
        .safeAreaInset(edge: .bottom) {
            if !library.error.isEmpty {
                Text(library.error).font(.callout).foregroundStyle(.red).padding(8)
            }
        }
    }
}

struct LibraryRowView: View {
    let row: LibraryRow
    let check: () -> Void
    let queueNew: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            CoverImage(url: row.coverURL)
                .frame(width: 44, height: 66)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title).lineLimit(1)
                Text("\(row.chapterCount) chapters").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if row.newCount > 0 {
                Text("\(row.newCount) new")
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.accentColor, in: Capsule())
                    .foregroundStyle(.white)
                Button("Queue new") { queueNew() }
            }
            Button("Check", systemImage: "arrow.clockwise") { check() }
                .labelStyle(.iconOnly)
        }
        .padding(.vertical, 2)
    }
}

#if DEBUG
#Preview {
    LibraryView()
        .environment(AppModel())
        .frame(width: 700, height: 500)
}
#endif
