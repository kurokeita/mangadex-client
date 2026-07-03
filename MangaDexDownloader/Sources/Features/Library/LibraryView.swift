import SwiftUI

private let libraryGridColumns = [GridItem(.adaptive(minimum: 150), spacing: 20)]

struct LibraryView: View {
    @Environment(AppModel.self) private var model
    @State private var isGrid = false

    var body: some View {
        @Bindable var library = model.library
        NavigationStack(path: $library.navigationPath) {
            VStack(alignment: .leading, spacing: 0) {
                header(library)
                filterChips(library)
                content(library)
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
            .navigationDestination(for: String.self) { _ in
                TitleDetailView()
            }
        }
    }

    private func open(_ id: String) {
        model.browse.openManga(id, fromLibrary: true)
        model.library.navigationPath.append(id)
    }

    @ViewBuilder
    private func header(_ library: LibraryModel) -> some View {
        @Bindable var library = library
        HStack(spacing: 12) {
            Text("Library").font(.largeTitle.weight(.semibold))
            Spacer()
            Picker("Sort", selection: $library.sort) {
                ForEach(LibrarySort.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
            Picker("View", selection: $isGrid) {
                Image(systemName: "list.bullet").tag(false)
                Image(systemName: "square.grid.2x2").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private func filterChips(_ library: LibraryModel) -> some View {
        HStack(spacing: 8) {
            ForEach(LibraryFilter.allCases) { option in
                FilterChip(label: option.title, selected: library.filter == option) {
                    library.filter = option
                }
            }
            Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private func content(_ library: LibraryModel) -> some View {
        if library.titles.isEmpty {
            ContentUnavailableView(
                "Library is empty",
                systemImage: "books.vertical",
                description: Text("Titles you download or read are tracked here")
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                if isGrid {
                    LazyVGrid(columns: libraryGridColumns, spacing: 20) {
                        ForEach(library.titles) { row in
                            LibraryGridCard(row: row)
                                .contentShape(Rectangle())
                                .onTapGesture { open(row.id) }
                                .contextMenu {
                                    Button("Remove from Library", role: .destructive) {
                                        model.library.remove(row.id)
                                        model.browse.clearDetailCache(row.id)
                                    }
                                }
                        }
                    }
                    .padding(24)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(library.titles.enumerated()), id: \.element.id) { index, row in
                            if index > 0 { Divider() }
                            LibraryListRow(row: row) { library.checkOne(row.id) }
                                .contentShape(Rectangle())
                                .onTapGesture { open(row.id) }
                                .contextMenu {
                                    Button("Remove from Library", role: .destructive) {
                                        library.remove(row.id)
                                        model.browse.clearDetailCache(row.id)
                                    }
                                }
                        }
                    }
                    .glassCard(in: RoundedRectangle(cornerRadius: 14))
                    .padding(24)
                }
            }
        }
    }
}

private func progressTotal(_ row: LibraryRow) -> Int {
    row.latestChapterNumber.map { Int($0) } ?? row.chapterCount
}

private func isCompleted(_ row: LibraryRow) -> Bool {
    LibraryProgress.isCompleted(readCount: row.readCount, latest: row.latestChapterNumber)
}

private struct ProgressBadges: View {
    let row: LibraryRow

    var body: some View {
        if isCompleted(row) {
            badge("Completed", color: .green)
        }
        if row.newCount > 0 {
            badge("New", color: .accentColor)
        }
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 6))
            .foregroundStyle(color)
    }
}

private struct LibraryListRow: View {
    let row: LibraryRow
    let check: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            CoverImage(url: row.coverURL)
                .frame(width: 44, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(row.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    ProgressBadges(row: row)
                }
                HStack(spacing: 10) {
                    ProgressView(value: LibraryProgress.fraction(readCount: row.readCount, latest: row.latestChapterNumber))
                        .tint(isCompleted(row) ? .green : .accentColor)
                        .frame(maxWidth: 240)
                    Text("\(row.readCount) / \(progressTotal(row)) ch")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
            }
            Spacer()
            Button(action: check) {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }
}

private struct LibraryGridCard: View {
    let row: LibraryRow

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CoverImage(url: row.coverURL, aspectRatio: 0.7)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(alignment: .topTrailing) {
                    if isCompleted(row) {
                        Text("Done")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 5))
                            .foregroundStyle(.green)
                            .padding(6)
                    }
                }
            Text(row.title).font(.system(size: 12, weight: .semibold)).lineLimit(2)
            ProgressView(value: LibraryProgress.fraction(readCount: row.readCount, latest: row.latestChapterNumber))
                .tint(isCompleted(row) ? .green : .accentColor)
            Text("\(row.readCount) / \(progressTotal(row)) ch")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

#if DEBUG
#Preview {
    LibraryView()
        .environment(AppModel())
        .frame(width: 800, height: 600)
}
#endif
