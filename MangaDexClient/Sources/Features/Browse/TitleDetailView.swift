import SwiftUI

struct TitleDetailView: View {
    @Environment(AppModel.self) private var model
    @State private var showToast = false
    @State private var showResetConfirm = false
    @State private var progressResetToken = 0
    @State private var collapsedVolumes: Set<String> = []

    var body: some View {
        let browse = model.browse
        let _ = progressResetToken
        let entry = model.library.entry(for: browse.mangaId)
        let readSet = Set(entry?.readChapterIds ?? [])
        List {
            Group {
                header(browse)
                if !browse.languages.isEmpty {
                    filterSection(title: "Languages") {
                        ForEach(browse.languages) { language in
                            FilterChip(label: language.code, selected: language.selected) {
                                browse.toggleLanguage(language.code)
                            }
                        }
                    }
                }
                if !browse.groups.isEmpty {
                    filterSection(title: "Groups") {
                        ForEach(browse.groups) { group in
                            FilterChip(label: group.name, selected: group.selected) {
                                browse.toggleGroup(group.id)
                            }
                        }
                    }
                }
                chapterControls(browse)
                chapterFilterPicker(browse)
            }
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            .listRowBackground(Color.clear)

            if browse.chapters.contains(where: { $0.volume != nil }) {
                ForEach(volumeGroups(browse.chapters), id: \.key) { group in
                    Section {
                        if !collapsedVolumes.contains(group.key) {
                            ForEach(group.chapters) { chapter in
                                chapterItem(chapter: chapter, entry: entry, readSet: readSet, browse: browse)
                            }
                        }
                    } header: {
                        volumeHeader(key: group.key, title: group.title, chapters: group.chapters, browse: browse)
                    }
                }
            } else {
                ForEach(browse.chapters) { chapter in
                    chapterItem(chapter: chapter, entry: entry, readSet: readSet, browse: browse)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .coordinateSpace(.named("detailScroll"))
        .navigationTitle(browse.mangaTitle.isEmpty ? "Title" : browse.mangaTitle)
        .toolbar {
            ToolbarItem {
                Button("Reset Progress", systemImage: "arrow.counterclockwise") { showResetConfirm = true }
                    .disabled(entry == nil)
                    .help("Reset reading progress")
            }
            ToolbarItem {
                Button("Refresh", systemImage: "arrow.clockwise") { browse.refreshDetail() }
                    .disabled(browse.detailBusy)
                    .help("Refresh details and chapters")
            }
        }
        .confirmationDialog("Reset reading progress for this title?", isPresented: $showResetConfirm, titleVisibility: .visible) {
            Button("Reset Progress", role: .destructive) {
                model.library.resetProgress(browse.mangaId)
                progressResetToken += 1
            }
        }
        .overlay {
            if browse.detailBusy { ProgressView() }
        }
        .overlay(alignment: .bottom) {
            if showToast {
                Text("Download started")
                    .padding()
                    .background(Color(nsColor: .windowBackgroundColor).opacity(0.9))
                    .cornerRadius(8)
                    .shadow(radius: 4)
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    @ViewBuilder
    private func header(_ browse: BrowseModel) -> some View {
        HStack(alignment: .top, spacing: 16) {
            ParallaxCover(url: browse.mangaCoverURL)
                .frame(width: 160)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 8) {
                Text(browse.mangaTitle).font(.title2).bold()
                if !browse.mangaStatus.isEmpty {
                    Text(browse.mangaStatus.capitalized).foregroundStyle(.secondary)
                }
                Text(browse.mangaDescription)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    if browse.isInLibrary {
                        model.library.remove(browse.mangaId)
                    } else {
                        browse.addToLibrary()
                    }
                } label: {
                    Label(browse.isInLibrary ? "Remove from library" : "Add to library",
                          systemImage: browse.isInLibrary ? "minus.circle" : "plus.circle")
                }
                .buttonStyle(.bordered)
                .tint(browse.isInLibrary ? .red : .accentColor)
                .padding(.top, 4)

                if let entry = model.library.entry(for: browse.mangaId),
                   let resume = getResumeChapter(entry: entry, chapters: browse.chapters) {
                    Button(action: {
                        browse.openInReader(model.reader, startAt: resume.chapter.id)
                    }) {
                        Label("Resume Reading (\(resume.chapter.label) - Page \(resume.page + 1))", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .padding(.top, 4)
                }
            }
        }
    }

    @ViewBuilder
    private func filterSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            FlowLayout(spacing: 6) { content() }
        }
    }

    @ViewBuilder
    private func chapterControls(_ browse: BrowseModel) -> some View {
        HStack {
            Text("Chapters").font(.headline)
            Button("Select all") { browse.selectAll() }
            Button("Clear") { browse.clearSelection() }
            Spacer()
            Button("Delete Selected") { browse.deleteSelected() }
                .tint(.red)
                .disabled(browse.selectedCount == 0)
            Button("Delete All") { browse.deleteAllDownloaded() }
                .tint(.red)
            Button("Download (\(browse.selectedCount))") {
                browse.downloadSelected()
                withAnimation { showToast = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    withAnimation { showToast = false }
                }
            }
                .buttonStyle(.borderedProminent)
                .disabled(browse.selectedCount == 0)
        }
    }

    @ViewBuilder
    private func chapterFilterPicker(_ browse: BrowseModel) -> some View {
        Picker("Show", selection: Binding(
            get: { browse.chapterStatusFilter },
            set: { browse.setChapterStatusFilter($0) }
        )) {
            ForEach(ChapterStatusFilter.allCases) { option in
                if option != .new || browse.isInLibrary {
                    Text(option.label).tag(option)
                }
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }

    private func getResumeChapter(entry: LibraryEntry, chapters: [ChapterRow]) -> (chapter: ChapterRow, page: Int)? {
        if let lastId = entry.lastReadChapterId,
           let page = entry.lastReadPage,
           let chapter = chapters.first(where: { $0.id == lastId }) {
            if page > 0 || chapter.pages == 1 {
                return (chapter, page)
            }
        }
        
        for chapter in chapters.reversed() {
            if let page = entry.readPositions[chapter.id] {
                if page > 0 || chapter.pages == 1 {
                    return (chapter, page)
                }
            }
        }
        
        return nil
    }

    @ViewBuilder
    private func chapterStatusView(chapter: ChapterRow, entry: LibraryEntry?, readSet: Set<String>) -> some View {
        if let entry = entry {
            if readSet.contains(chapter.id) {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("Read")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else if let page = entry.readPositions[chapter.id], page > 0 || chapter.pages == 1 {
                HStack(spacing: 4) {
                    Image(systemName: "circle.dashed")
                        .foregroundStyle(.orange)
                    Text("Page \(page + 1)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else if entry.lastReadChapterId == chapter.id, let page = entry.lastReadPage, page > 0 || chapter.pages == 1 {
                HStack(spacing: 4) {
                    Image(systemName: "circle.dashed")
                        .foregroundStyle(.orange)
                    Text("Page \(page + 1)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Image(systemName: "circle.fill")
                    .font(.system(size: 6))
                    .foregroundStyle(.blue)
            }
        }
    }

    private func volumeGroups(_ chapters: [ChapterRow]) -> [(key: String, title: String, chapters: [ChapterRow])] {
        var order: [String] = []
        var map: [String: [ChapterRow]] = [:]
        for chapter in chapters {
            let key = chapter.volume ?? ""
            if map[key] == nil { order.append(key); map[key] = [] }
            map[key]?.append(chapter)
        }
        return order.map { key in
            (key: key, title: key.isEmpty ? "No Volume" : "Volume \(key)", chapters: map[key] ?? [])
        }
    }

    private func volumeHeader(key: String, title: String, chapters: [ChapterRow], browse: BrowseModel) -> some View {
        let collapsed = collapsedVolumes.contains(key)
        let downloadableIds = Set(chapters.filter { !$0.external }.map(\.id))
        let allDownloaded = downloadableIds.isEmpty
            || chapters.allSatisfy { $0.external || $0.downloaded }
        return HStack {
            Button {
                if collapsed { collapsedVolumes.remove(key) } else { collapsedVolumes.insert(key) }
            } label: {
                HStack {
                    Text(title).font(.headline)
                    Spacer()
                    Text("\(chapters.count)").font(.caption).foregroundStyle(.secondary)
                    Image(systemName: collapsed ? "chevron.down" : "chevron.up")
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !allDownloaded {
                Button {
                    browse.downloadChapters(ids: downloadableIds)
                    withAnimation { showToast = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        withAnimation { showToast = false }
                    }
                } label: {
                    Image(systemName: "arrow.down.circle")
                }
                .buttonStyle(.plain)
                .disabled(downloadableIds.isEmpty)
                .help("Download volume")
            }
        }
        .textCase(nil)
        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 4, trailing: 16))
    }

    @ViewBuilder
    private func chapterItem(chapter: ChapterRow, entry: LibraryEntry?, readSet: Set<String>, browse: BrowseModel) -> some View {
        chapterRow(chapter: chapter, entry: entry, readSet: readSet, browse: browse)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 1, leading: 16, bottom: 1, trailing: 16))
            .listRowBackground(Color.clear)
    }

    private func chapterRow(chapter: ChapterRow, entry: LibraryEntry?, readSet: Set<String>, browse: BrowseModel) -> some View {
        let selected = browse.selectedIds.contains(chapter.id)
        return HStack(spacing: 8) {
            Button {
                browse.toggleChapter(chapter.id)
            } label: {
                Image(systemName: selected ? "checkmark.square.fill" : "square")
                    .foregroundStyle(selected ? Color.accentColor : .secondary)
            }
            .buttonStyle(.plain)
            .disabled(chapter.external)

            Button {
                browse.openInReader(model.reader, startAt: chapter.id)
            } label: {
                HStack {
                    Text(chapter.label + (chapter.external ? "  (external)" : ""))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Spacer()

                    if chapter.isNew { ChapterNewBadge() }

                    ChapterDownloadMarker(chapter: chapter)

                    chapterStatusView(chapter: chapter, entry: entry, readSet: readSet)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(chapter.external)
        }
        .frame(height: 24)
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
        .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 6))
    }
}

struct FilterChip: View {
    let label: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.caption)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
        }
        .buttonStyle(.borderless)
        .background(
            selected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary),
            in: Capsule()
        )
        .foregroundStyle(selected ? Color.white : Color.primary)
    }
}

/// Scoped to the detail header on purpose; the shared `CoverImage` (grid, list)
/// must stay static. `overscale` supplies bleed room and `drift` is clamped to
/// that bleed so parallax never exposes empty edges.
struct ParallaxCover: View {
    let url: String
    var aspectRatio: CGFloat = 2.0 / 3.0
    var magnitude: CGFloat = 0.15
    var overscale: CGFloat = 1.25

    var body: some View {
        Color.clear
            .aspectRatio(aspectRatio, contentMode: .fit)
            .overlay {
                CoverImage(url: url, aspectRatio: aspectRatio)
                    .scaleEffect(overscale)
                    .visualEffect { content, proxy in
                        let minY = proxy.frame(in: .named("detailScroll")).minY
                        let bleed = proxy.size.height * (overscale - 1) / 2
                        let drift = (minY * magnitude).clamped(to: -bleed...bleed)
                        return content.offset(y: drift)
                    }
            }
            .clipped()
    }
}

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

struct ChapterNewBadge: View {
    var body: some View {
        Text("NEW")
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.accentColor, in: Capsule())
            .foregroundStyle(.white)
    }
}

struct ChapterDownloadMarker: View {
    let chapter: ChapterRow

    var body: some View {
        if chapter.downloaded {
            Image(systemName: "arrow.down.circle.fill")
                .foregroundStyle(.green)
        } else if chapter.queued {
            Image(systemName: "arrow.down.circle.fill")
                .foregroundStyle(.tertiary)
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        TitleDetailView()
            .environment(AppModel())
    }
    .frame(width: 800, height: 600)
}
#endif
