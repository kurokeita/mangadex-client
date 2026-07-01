import Foundation
import Observation

@MainActor
@Observable
final class SettingsStore {
    static let concurrencyRange = 1...20
    static let delayRange = 0...5000

    enum Defaults {
        static let maxConcurrentDownloads = 4
        static let delayMs = 300
        static let overwritePolicy = OverwritePolicy.skip
        static let outputCbz = false
        static let outputFolder = true
        static let dataSaver = false
        static let showNSFW = false
        static var destination: String { SettingsStore.defaultDestination() }
    }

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
            let clamped = min(max(maxConcurrentDownloads, Self.concurrencyRange.lowerBound), Self.concurrencyRange.upperBound)
            if clamped != maxConcurrentDownloads { maxConcurrentDownloads = clamped; return }
            defaults.set(maxConcurrentDownloads, forKey: Keys.threads)
        }
    }

    var delayMs: Int {
        didSet {
            let clamped = min(max(delayMs, Self.delayRange.lowerBound), Self.delayRange.upperBound)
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
        let storedThreads = defaults.object(forKey: Keys.threads) as? Int ?? Defaults.maxConcurrentDownloads
        maxConcurrentDownloads = min(max(storedThreads, Self.concurrencyRange.lowerBound), Self.concurrencyRange.upperBound)
        let storedDelay = defaults.object(forKey: Keys.delay) as? Int ?? Defaults.delayMs
        delayMs = min(max(storedDelay, Self.delayRange.lowerBound), Self.delayRange.upperBound)
        destination = defaults.string(forKey: Keys.destination) ?? Defaults.destination
        let storedPolicy = defaults.string(forKey: Keys.overwrite) ?? Defaults.overwritePolicy.rawValue
        overwritePolicy = OverwritePolicy(rawValue: storedPolicy) ?? Defaults.overwritePolicy
        outputCbz = defaults.object(forKey: Keys.cbz) as? Bool ?? Defaults.outputCbz
        outputFolder = defaults.object(forKey: Keys.folder) as? Bool ?? Defaults.outputFolder
        dataSaver = defaults.object(forKey: Keys.dataSaver) as? Bool ?? Defaults.dataSaver
        showNSFW = defaults.object(forKey: Keys.showNSFW) as? Bool ?? Defaults.showNSFW
    }

    func resetToDefaults() {
        maxConcurrentDownloads = Defaults.maxConcurrentDownloads
        delayMs = Defaults.delayMs
        destination = Defaults.destination
        overwritePolicy = Defaults.overwritePolicy
        outputCbz = Defaults.outputCbz
        outputFolder = Defaults.outputFolder
        dataSaver = Defaults.dataSaver
        showNSFW = Defaults.showNSFW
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

    nonisolated static func defaultDestination() -> String {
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
