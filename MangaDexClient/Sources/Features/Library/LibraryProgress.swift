import Foundation

enum LibraryFilter: String, CaseIterable, Identifiable {
    case all, reading, completed, unread
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: return "All"
        case .reading: return "Reading"
        case .completed: return "Completed"
        case .unread: return "Unread"
        }
    }
}

enum LibrarySort: String, CaseIterable, Identifiable {
    case recent, title, progress, unread
    var id: String { rawValue }
    var title: String {
        switch self {
        case .recent: return "Recently Read"
        case .title: return "Title (A-Z)"
        case .progress: return "Progress (High to Low)"
        case .unread: return "Unread First"
        }
    }
}

enum LibraryProgress {
    static func fraction(readCount: Int, latest: Double?) -> Double {
        guard let latest, latest > 0 else { return readCount > 0 ? 1 : 0 }
        return min(1, Double(readCount) / latest)
    }

    static func isCompleted(readCount: Int, latest: Double?) -> Bool {
        guard let latest, latest > 0 else { return false }
        return Double(readCount) >= latest
    }

    static func isUnread(readCount: Int) -> Bool {
        readCount == 0
    }

    static func matches(_ entry: LibraryEntry, _ filter: LibraryFilter) -> Bool {
        let read = entry.readChapterIds.count
        switch filter {
        case .all:
            return true
        case .unread:
            return isUnread(readCount: read)
        case .completed:
            return isCompleted(readCount: read, latest: entry.latestChapterNumber)
        case .reading:
            return read > 0 && !isCompleted(readCount: read, latest: entry.latestChapterNumber)
        }
    }

    static func sorted(_ entries: [LibraryEntry], by sort: LibrarySort) -> [LibraryEntry] {
        switch sort {
        case .title:
            return entries.sorted { titleAscending($0, $1) }
        case .recent:
            return entries.sorted { lhs, rhs in
                switch (lhs.lastReadAt, rhs.lastReadAt) {
                case let (l?, r?): return l == r ? titleAscending(lhs, rhs) : l > r
                case (_?, nil): return true
                case (nil, _?): return false
                case (nil, nil): return titleAscending(lhs, rhs)
                }
            }
        case .progress:
            return entries.sorted { lhs, rhs in
                let lp = fraction(readCount: lhs.readChapterIds.count, latest: lhs.latestChapterNumber)
                let rp = fraction(readCount: rhs.readChapterIds.count, latest: rhs.latestChapterNumber)
                return lp == rp ? titleAscending(lhs, rhs) : lp > rp
            }
        case .unread:
            return entries.sorted { lhs, rhs in
                let lu = isUnread(readCount: lhs.readChapterIds.count)
                let ru = isUnread(readCount: rhs.readChapterIds.count)
                return lu == ru ? titleAscending(lhs, rhs) : lu && !ru
            }
        }
    }

    private static func titleAscending(_ lhs: LibraryEntry, _ rhs: LibraryEntry) -> Bool {
        lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
    }
}
