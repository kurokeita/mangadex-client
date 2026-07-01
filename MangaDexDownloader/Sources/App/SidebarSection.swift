import Foundation

enum SidebarSection: String, CaseIterable, Identifiable {
    case browse
    case queue
    case library
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .browse: "Browse"
        case .queue: "Queue"
        case .library: "Library"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .browse: "books.vertical"
        case .queue: "arrow.down.circle"
        case .library: "books.vertical"
        case .settings: "gearshape"
        }
    }
}
