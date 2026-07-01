import Foundation
import Observation

@MainActor
@Observable
final class SettingsStore {
    static let concurrencyRange = 1...16
    static let delayRange = 0...5000

    private enum Keys {
        static let threads = "maxConcurrentDownloads"
        static let delay = "delayMs"
        static let destination = "destination"
        static let overwrite = "overwritePolicy"
        static let cbz = "outputCbz"
        static let folder = "outputFolder"
        static let dataSaver = "dataSaver"
        static let showNSFW = "showNSFW"
    }

    @ObservationIgnored private let defaults: UserDefaults

    var maxConcurrentDownloads: Int {
        didSet {
            let clamped = min(max(maxConcurrentDownloads, 1), 16)
            if clamped != maxConcurrentDownloads { maxConcurrentDownloads = clamped; return }
            defaults.set(maxConcurrentDownloads, forKey: Keys.threads)
        }
    }

    var delayMs: Int {
        didSet {
            let clamped = min(max(delayMs, 0), 5000)
            if clamped != delayMs { delayMs = clamped; return }
            defaults.set(delayMs, forKey: Keys.delay)
        }
    }

    var destination: String {
        didSet {
            if destination.isEmpty { destination = oldValue; return }
            defaults.set(destination, forKey: Keys.destination)
        }
    }

    var overwritePolicy: OverwritePolicy {
        didSet { defaults.set(overwritePolicy.rawValue, forKey: Keys.overwrite) }
    }

    var outputCbz: Bool {
        didSet { defaults.set(outputCbz, forKey: Keys.cbz) }
    }

    var outputFolder: Bool {
        didSet { defaults.set(outputFolder, forKey: Keys.folder) }
    }

    var dataSaver: Bool {
        didSet { defaults.set(dataSaver, forKey: Keys.dataSaver) }
    }

    var showNSFW: Bool {
        didSet { defaults.set(showNSFW, forKey: Keys.showNSFW) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let storedThreads = defaults.object(forKey: Keys.threads) as? Int ?? 4
        maxConcurrentDownloads = min(max(storedThreads, 1), 16)
        let storedDelay = defaults.object(forKey: Keys.delay) as? Int ?? 300
        delayMs = min(max(storedDelay, 0), 5000)
        destination = defaults.string(forKey: Keys.destination) ?? Self.defaultDestination()
        let storedPolicy = defaults.string(forKey: Keys.overwrite) ?? OverwritePolicy.skip.rawValue
        overwritePolicy = OverwritePolicy(rawValue: storedPolicy) ?? .skip
        outputCbz = defaults.object(forKey: Keys.cbz) as? Bool ?? true
        outputFolder = defaults.object(forKey: Keys.folder) as? Bool ?? false
        dataSaver = defaults.object(forKey: Keys.dataSaver) as? Bool ?? false
        showNSFW = defaults.object(forKey: Keys.showNSFW) as? Bool ?? false
    }

    var downloadOptions: DownloadOptions {
        DownloadOptions(
            threads: maxConcurrentDownloads,
            delayMs: delayMs,
            destination: destination,
            overwrite: overwritePolicy,
            cbz: outputCbz,
            folder: outputFolder,
            dataSaver: dataSaver
        )
    }

    static func defaultDestination() -> String {
        let fileManager = FileManager.default
        if let downloads = try? fileManager.url(
            for: .downloadsDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false
        ) {
            return downloads.path
        }
        return fileManager.homeDirectoryForCurrentUser.path
    }
}
