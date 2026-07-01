import SwiftUI

struct RootView: View {
    @State private var selection: SidebarSection? = .search

    var body: some View {
        NavigationSplitView {
            List(SidebarSection.allCases, selection: $selection) { section in
                Label(section.title, systemImage: section.systemImage)
                    .tag(section)
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220)
        } detail: {
            detail
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch selection ?? .search {
        case .search: SearchView()
        case .queue: QueueView()
        case .library: LibraryView()
        case .settings: SettingsView()
        }
    }
}

#if DEBUG
#Preview {
    RootView()
        .environment(AppModel())
}
#endif
