import Foundation

struct DetailSnapshot: Codable {
    var title: String
    var status: String
    var description: String
    var coverURL: String
    var chapters: [Chapter]
}

@MainActor
final class DetailCacheStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load(_ mangaId: String) -> DetailSnapshot? {
        guard let data = defaults.data(forKey: key(mangaId)) else { return nil }
        return try? JSONDecoder().decode(DetailSnapshot.self, from: data)
    }

    func save(_ mangaId: String, _ snapshot: DetailSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: key(mangaId))
    }

    func delete(_ mangaId: String) {
        defaults.removeObject(forKey: key(mangaId))
    }

    private func key(_ mangaId: String) -> String { "detailCache.\(mangaId)" }
}
