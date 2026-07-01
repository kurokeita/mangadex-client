import Foundation

enum SidebarSection: String, CaseIterable, Identifiable {
    case search
    case queue
    case library
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .search: "Browse"
        case .queue: "Queue"
        case .library: "Library"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .search: "books.vertical"
        case .queue: "arrow.down.circle"
        case .library: "books.vertical"
        case .settings: "gearshape"
        }
    }
}
