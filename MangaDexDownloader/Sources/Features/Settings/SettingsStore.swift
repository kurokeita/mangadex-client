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
        static let showNSFW = false
        static let contentLanguages: [String] = []
        static var destination: String { SettingsStore.defaultDestination() }
        static let readerPageMode = ReaderPageMode.single
        static let readerFitMode = ReaderFitMode.fit
        static let readerIsRTL = false
        static let readerShowProgressBar = true
    }

    private enum Keys {
        static let threads = "maxConcurrentDownloads"
        static let delay = "delayMs"
        static let destination = "destination"
        static let overwrite = "overwritePolicy"
        static let cbz = "outputCbz"
        static let folder = "outputFolder"
        static let showNSFW = "showNSFW"
        static let contentLanguages = "contentLanguages"
        static let readerPageMode = "readerPageMode"
        static let readerFitMode = "readerFitMode"
        static let readerIsRTL = "readerIsRTL"
        static let readerShowProgressBar = "readerShowProgressBar"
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
        didSet {
            if !outputCbz && !outputFolder {
                outputFolder = true
            }
            defaults.set(outputCbz, forKey: Keys.cbz)
        }
    }

    var outputFolder: Bool {
        didSet {
            if !outputFolder && !outputCbz {
                outputCbz = true
            }
            defaults.set(outputFolder, forKey: Keys.folder)
        }
    }

    var showNSFW: Bool {
        didSet { defaults.set(showNSFW, forKey: Keys.showNSFW) }
    }

    var contentLanguages: [String] {
        didSet { defaults.set(contentLanguages, forKey: Keys.contentLanguages) }
    }

    var readerPageMode: ReaderPageMode {
        didSet { defaults.set(readerPageMode.rawValue, forKey: Keys.readerPageMode) }
    }

    var readerFitMode: ReaderFitMode {
        didSet { defaults.set(readerFitMode.rawValue, forKey: Keys.readerFitMode) }
    }

    var readerIsRTL: Bool {
        didSet { defaults.set(readerIsRTL, forKey: Keys.readerIsRTL) }
    }

    var readerShowProgressBar: Bool {
        didSet { defaults.set(readerShowProgressBar, forKey: Keys.readerShowProgressBar) }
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
        let initialCbz = defaults.object(forKey: Keys.cbz) as? Bool ?? Defaults.outputCbz
        var initialFolder = defaults.object(forKey: Keys.folder) as? Bool ?? Defaults.outputFolder
        if !initialCbz && !initialFolder {
            initialFolder = true
        }
        outputCbz = initialCbz
        outputFolder = initialFolder
        
        showNSFW = defaults.object(forKey: Keys.showNSFW) as? Bool ?? Defaults.showNSFW
        contentLanguages = defaults.stringArray(forKey: Keys.contentLanguages) ?? Defaults.contentLanguages
        
        let storedPageMode = defaults.string(forKey: Keys.readerPageMode) ?? Defaults.readerPageMode.rawValue
        readerPageMode = ReaderPageMode(rawValue: storedPageMode) ?? Defaults.readerPageMode
        
        let storedFitMode = defaults.string(forKey: Keys.readerFitMode) ?? Defaults.readerFitMode.rawValue
        readerFitMode = ReaderFitMode(rawValue: storedFitMode) ?? Defaults.readerFitMode
        
        readerIsRTL = defaults.object(forKey: Keys.readerIsRTL) as? Bool ?? Defaults.readerIsRTL
        readerShowProgressBar = defaults.object(forKey: Keys.readerShowProgressBar) as? Bool ?? Defaults.readerShowProgressBar
    }

    func resetToDefaults() {
        maxConcurrentDownloads = Defaults.maxConcurrentDownloads
        delayMs = Defaults.delayMs
        destination = Defaults.destination
        overwritePolicy = Defaults.overwritePolicy
        outputCbz = Defaults.outputCbz
        outputFolder = Defaults.outputFolder
        showNSFW = Defaults.showNSFW
        contentLanguages = Defaults.contentLanguages
        readerPageMode = Defaults.readerPageMode
        readerFitMode = Defaults.readerFitMode
        readerIsRTL = Defaults.readerIsRTL
        readerShowProgressBar = Defaults.readerShowProgressBar
    }

    var downloadOptions: DownloadOptions {
        DownloadOptions(
            threads: maxConcurrentDownloads,
            delayMs: delayMs,
            destination: destination,
            overwrite: overwritePolicy,
            cbz: outputCbz,
            folder: outputFolder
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
