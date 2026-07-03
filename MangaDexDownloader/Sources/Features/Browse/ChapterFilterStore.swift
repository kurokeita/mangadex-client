import Foundation

@MainActor
final class ChapterFilterStore {
    private struct Selection: Codable {
        var languages: [String]
        var groups: [String]
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func hasSelection(_ mangaId: String) -> Bool {
        defaults.data(forKey: key(mangaId)) != nil
    }

    func load(_ mangaId: String) -> (languages: Set<String>, groups: Set<String>) {
        guard let data = defaults.data(forKey: key(mangaId)),
              let selection = try? JSONDecoder().decode(Selection.self, from: data) else {
            return ([], [])
        }
        return (Set(selection.languages), Set(selection.groups))
    }

    func save(_ mangaId: String, languages: Set<String>, groups: Set<String>) {
        let selection = Selection(languages: Array(languages), groups: Array(groups))
        guard let data = try? JSONEncoder().encode(selection) else { return }
        defaults.set(data, forKey: key(mangaId))
    }

    private func key(_ mangaId: String) -> String { "chapterFilters.\(mangaId)" }
}
