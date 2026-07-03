import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var selection: SidebarSection? = .browse

    var body: some View {
        if model.reader.isOpen {
            ReaderView()
        } else {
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
    }

    @ViewBuilder
    private var detail: some View {
        switch selection ?? .browse {
        case .browse: BrowseView()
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
