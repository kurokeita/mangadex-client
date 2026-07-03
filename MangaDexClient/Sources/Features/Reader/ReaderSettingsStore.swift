import Foundation

@MainActor
final class ReaderSettingsStore {
    private struct Settings: Codable {
        var pageMode: String
        var fitMode: String
        var isRTL: Bool
        var showProgressBar: Bool?
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load(_ mangaId: String) -> (pageMode: ReaderPageMode, fitMode: ReaderFitMode, isRTL: Bool, showProgressBar: Bool?)? {
        guard let data = defaults.data(forKey: key(mangaId)),
              let settings = try? JSONDecoder().decode(Settings.self, from: data),
              let pageMode = ReaderPageMode(rawValue: settings.pageMode),
              let fitMode = ReaderFitMode(rawValue: settings.fitMode) else {
            return nil
        }
        return (pageMode, fitMode, settings.isRTL, settings.showProgressBar)
    }

    func save(_ mangaId: String, pageMode: ReaderPageMode, fitMode: ReaderFitMode, isRTL: Bool, showProgressBar: Bool) {
        let settings = Settings(pageMode: pageMode.rawValue, fitMode: fitMode.rawValue, isRTL: isRTL, showProgressBar: showProgressBar)
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: key(mangaId))
    }

    private func key(_ mangaId: String) -> String { "readerSettings.\(mangaId)" }
}
