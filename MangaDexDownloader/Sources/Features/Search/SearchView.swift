import SwiftUI

struct SearchView: View {
    @Environment(AppModel.self) private var model
    @State private var path: [String] = []

    private let columns = [GridItem(.adaptive(minimum: 160), spacing: 16)]

    var body: some View {
        @Bindable var browse = model.browse
        NavigationStack(path: $path) {
            ScrollView {
                if browse.results.isEmpty && !browse.searchBusy {
                    ContentUnavailableView(
                        "Search MangaDex",
                        systemImage: "magnifyingglass",
                        description: Text("Type a title and press return")
                    )
                    .padding(.top, 80)
                } else {
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(browse.results) { card in
                            Button {
                                browse.openManga(card.id)
                                path.append(card.id)
                            } label: {
                                MangaCardView(card: card)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding()
                    if browse.canLoadMore {
                        Button("Load more") { browse.loadMore() }
                            .padding(.bottom)
                    }
                }
            }
            .navigationTitle("Search")
            .navigationDestination(for: String.self) { _ in
                TitleDetailView()
            }
            .searchable(text: $browse.searchText, prompt: "Search titles")
            .onSubmit(of: .search) { browse.search(browse.searchText) }
            .overlay {
                if browse.searchBusy { ProgressView() }
            }
            .safeAreaInset(edge: .bottom) {
                if !browse.error.isEmpty {
                    Text(browse.error)
                        .font(.callout)
                        .foregroundStyle(.red)
                        .padding(8)
                }
            }
        }
    }
}

struct MangaCardView: View {
    let card: MangaCard

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CoverImage(url: card.coverURL, aspectRatio: 2.0 / 3.0)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            Text(card.title)
                .font(.caption)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !card.status.isEmpty {
                Text(card.status.capitalized)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct CoverImage: View {
    let url: String
    var aspectRatio: CGFloat = 2.0 / 3.0

    var body: some View {
        AsyncImage(url: URL(string: url)) { phase in
            switch phase {
            case let .success(image):
                image.resizable().scaledToFill()
            case .failure:
                placeholder(systemImage: "photo")
            case .empty:
                placeholder(systemImage: nil)
            @unknown default:
                placeholder(systemImage: "photo")
            }
        }
        .aspectRatio(aspectRatio, contentMode: .fit)
    }

    @ViewBuilder
    private func placeholder(systemImage: String?) -> some View {
        ZStack {
            Rectangle().fill(.quaternary)
            if let systemImage {
                Image(systemName: systemImage).foregroundStyle(.secondary)
            } else {
                ProgressView()
            }
        }
    }
}

#if DEBUG
#Preview {
    SearchView()
        .environment(AppModel())
        .frame(width: 900, height: 600)
}
#endif
