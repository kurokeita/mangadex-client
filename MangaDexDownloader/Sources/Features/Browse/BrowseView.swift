import SwiftUI

struct BrowseView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var browse = model.browse
        NavigationStack(path: $browse.navigationPath) {
            ScrollView {
                content(browse)
                    .padding(24)
                    .animation(.smooth(duration: 0.25), value: browse.mode)
            }
            .navigationTitle(navigationTitle(browse))
            .navigationSubtitle(browse.mode == .search ? "\(browse.results.count) found" : "")
            .toolbar {
                if browse.mode != .landing {
                    ToolbarItem(placement: .navigation) {
                        Button {
                            if browse.mode == .search {
                                browse.clearSearch()
                            } else {
                                browse.goToLanding()
                            }
                        } label: {
                            Image(systemName: "chevron.backward")
                        }
                        .help("Back to Browse")
                        .accessibilityLabel("Back to Browse")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        browse.refresh()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .help("Refresh")
                    .accessibilityLabel("Refresh")
                    .disabled(browse.discoveryBusy || browse.searchBusy || browse.sectionBusy)
                }
            }
            .navigationDestination(for: String.self) { _ in
                TitleDetailView()
            }
            .searchable(text: $browse.searchText, prompt: "Search titles")
            .onSubmit(of: .search) { browse.search(browse.searchText) }
            .onChange(of: browse.searchText) { _, newValue in
                if newValue.isEmpty, browse.mode == .search { browse.clearSearch() }
            }
            .task {
                if browse.mode == .landing, browse.latest.isEmpty { browse.loadDiscovery() }
            }
            .overlay {
                if (browse.searchBusy && browse.results.isEmpty)
                    || (browse.sectionBusy && browse.sectionItems.isEmpty)
                    || (browse.discoveryBusy && browse.latest.isEmpty) {
                    ProgressView()
                }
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

    private func navigationTitle(_ browse: BrowseModel) -> String {
        switch browse.mode {
        case .landing: "Browse"
        case .search: "Search Results"
        case let .section(kind): kind.title
        }
    }

    @ViewBuilder
    private func content(_ browse: BrowseModel) -> some View {
        switch browse.mode {
        case .landing:
            landing(browse)
        case .search:
            search(browse)
        case let .section(kind):
            section(browse, kind: kind)
        }
    }

    @ViewBuilder
    private func landing(_ browse: BrowseModel) -> some View {
        VStack(spacing: 24) {
            DiscoverySection(kind: .latest, cards: browse.latest, onShowMore: { browse.showSection(.latest) }, onOpen: { open($0, browse) })
            DiscoverySection(kind: .recommended, cards: browse.recommended, onShowMore: { browse.showSection(.recommended) }, onOpen: { open($0, browse) })
            DiscoverySection(kind: .recentlyAdded, cards: browse.recentlyAdded, onShowMore: { browse.showSection(.recentlyAdded) }, onOpen: { open($0, browse) })
        }
    }

    @ViewBuilder
    private func search(_ browse: BrowseModel) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            FilterBar(browse: browse)
            if browse.results.isEmpty, !browse.searchBusy {
                ContentUnavailableView(
                    "No results found",
                    systemImage: "magnifyingglass",
                    description: Text("Try different keywords or filters")
                )
                .padding(.top, 40)
            } else {
                MangaGrid(cards: browse.results, onOpen: { open($0, browse) }, onReachEnd: { browse.loadMore() })
                if browse.canLoadMore {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
            }
        }
    }

    @ViewBuilder
    private func section(_ browse: BrowseModel, kind: SectionKind) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            MangaGrid(cards: browse.sectionItems, onOpen: { open($0, browse) }, onReachEnd: { browse.loadMoreSection() })
            if browse.canLoadMoreSection {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
        }
    }

    private func open(_ id: String, _ browse: BrowseModel) {
        browse.openManga(id)
        browse.navigationPath.append(id)
    }
}

private let gridColumns = [GridItem(.adaptive(minimum: 140), spacing: 16)]

struct MangaGrid: View {
    let cards: [MangaCard]
    let onOpen: (String) -> Void
    var onReachEnd: (() -> Void)? = nil

    var body: some View {
        LazyVGrid(columns: gridColumns, spacing: 16) {
            ForEach(cards) { card in
                Button {
                    onOpen(card.id)
                } label: {
                    MangaCardView(card: card)
                        .frame(maxHeight: .infinity, alignment: .top)
                }
                .buttonStyle(.plain)
                .accessibilityLabel([card.title, card.author, card.status].filter { !$0.isEmpty }.joined(separator: ", "))
                .onAppear {
                    if card.id == cards.last?.id { onReachEnd?() }
                }
            }
        }
    }
}

struct DiscoverySection: View {
    let kind: SectionKind
    let cards: [MangaCard]
    let onShowMore: () -> Void
    let onOpen: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text(kind.title)
                    .font(.headline)
                Spacer()
                Button("Show more", action: onShowMore)
                    .buttonStyle(.plain)
                    .font(.subheadline)
                    .foregroundStyle(.tint)
                    .accessibilityLabel("Show more, \(kind.title)")
            }
            MangaGrid(cards: Array(cards.prefix(6)), onOpen: onOpen)
        }
        .padding(20)
        .glassCard(in: RoundedRectangle(cornerRadius: 16))
    }
}

struct FilterBar: View {
    let browse: BrowseModel

    var body: some View {
        HStack(spacing: 16) {
            Picker("Status", selection: Binding(
                get: { browse.statusFilter },
                set: { browse.setStatus($0) }
            )) {
                Text("All Status").tag("")
                Text("Ongoing").tag("ongoing")
                Text("Completed").tag("completed")
                Text("Hiatus").tag("hiatus")
                Text("Cancelled").tag("cancelled")
            }
            .pickerStyle(.menu)

            Picker("Sort", selection: Binding(
                get: { browse.sortOrder },
                set: { browse.setSort($0) }
            )) {
                ForEach(SearchSort.allCases) { sort in
                    Text(sort.label).tag(sort)
                }
            }
            .pickerStyle(.menu)

            Spacer()
        }
        .padding(16)
        .glassCard(in: RoundedRectangle(cornerRadius: 16))
    }
}

struct MangaCardView: View {
    let card: MangaCard

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CoverImage(url: card.coverURL, aspectRatio: 2.0 / 3.0)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            Text(card.title)
                .font(.caption).bold()
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !card.author.isEmpty {
                Text(card.author)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !card.status.isEmpty {
                Text(card.status.capitalized)
                    .font(.caption2)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.quaternary, in: Capsule())
            }
        }
    }
}

nonisolated(unsafe) private let coverMemoryCache = NSCache<NSString, NSImage>()

struct CoverImage: View {
    let url: String
    var aspectRatio: CGFloat = 2.0 / 3.0
    @State private var image: NSImage?
    @State private var failed = false

    init(url: String, aspectRatio: CGFloat = 2.0 / 3.0) {
        self.url = url
        self.aspectRatio = aspectRatio
        _image = State(initialValue: coverMemoryCache.object(forKey: url as NSString))
    }

    var body: some View {
        Color.clear
            .aspectRatio(aspectRatio, contentMode: .fit)
            .overlay {
                if let image {
                    Image(nsImage: image).resizable().scaledToFill()
                } else if failed {
                    placeholder(systemImage: "photo")
                } else {
                    placeholder(systemImage: nil)
                }
            }
            .clipped()
            .task(id: url) { await load() }
    }

    private func load() async {
        guard image == nil else { return }
        guard !url.isEmpty, let requestURL = URL(string: url) else { failed = true; return }
        if let cached = coverMemoryCache.object(forKey: url as NSString) {
            image = cached
            return
        }
        do {
            let (data, _) = try await URLSession.shared.data(from: requestURL)
            guard let loaded = NSImage(data: data) else { failed = true; return }
            coverMemoryCache.setObject(loaded, forKey: url as NSString)
            image = loaded
            failed = false
        } catch {
            failed = true
        }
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
    BrowseView()
        .environment(AppModel())
        .frame(width: 900, height: 600)
}
#endif
