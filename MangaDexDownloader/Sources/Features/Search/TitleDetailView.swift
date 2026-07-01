import SwiftUI

struct TitleDetailView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let browse = model.browse
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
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
                chapterList(browse)
            }
            .padding()
        }
        .navigationTitle(browse.mangaTitle.isEmpty ? "Title" : browse.mangaTitle)
        .overlay {
            if browse.detailBusy { ProgressView() }
        }
    }

    @ViewBuilder
    private func header(_ browse: BrowseModel) -> some View {
        HStack(alignment: .top, spacing: 16) {
            CoverImage(url: browse.mangaCoverURL)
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
            Button("Download (\(browse.selectedCount))") { browse.downloadSelected() }
                .buttonStyle(.borderedProminent)
                .disabled(browse.selectedCount == 0)
        }
    }

    @ViewBuilder
    private func chapterList(_ browse: BrowseModel) -> some View {
        VStack(spacing: 2) {
            ForEach(browse.chapters) { chapter in
                HStack {
                    Toggle(isOn: Binding(
                        get: { browse.selectedIds.contains(chapter.id) },
                        set: { _ in browse.toggleChapter(chapter.id) }
                    )) {
                        Text(chapter.label + (chapter.external ? "  (external)" : ""))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .toggleStyle(.checkbox)
                    .disabled(chapter.external)
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 8)
                .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 6))
            }
        }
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

#if DEBUG
#Preview {
    NavigationStack {
        TitleDetailView()
            .environment(AppModel())
    }
    .frame(width: 800, height: 600)
}
#endif
