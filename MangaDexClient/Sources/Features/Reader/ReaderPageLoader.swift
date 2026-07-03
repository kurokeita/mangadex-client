import Foundation
import ZIPFoundation

enum ReaderPageError: Error {
    case externalChapter
}

actor ReaderPageLoader {
    private let client: MangaDexClient
    private let session: URLSession
    private let maxRetries: Int
    private let backoffBase: Double
    private let cache = NSCache<NSString, NSData>()
    private var archives: [String: Archive] = [:]
    private static let cbzScheme = "cbz\u{0}"

    init(client: MangaDexClient, maxRetries: Int = 4, backoffBase: Double = 0.5) {
        self.client = client
        self.maxRetries = maxRetries
        self.backoffBase = backoffBase
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 60
        config.httpAdditionalHeaders = ["User-Agent": MangaDexClient.defaultUserAgent]
        self.session = URLSession(configuration: config)
        cache.totalCostLimit = 256 * 1024 * 1024
    }

    func pageURLs(for chapter: Chapter, mangaTitle: String, destinationURL: URL) async throws -> [String] {
        if let external = chapter.externalURL, !external.isEmpty {
            throw ReaderPageError.externalChapter
        }
        
        if let localURLs = extractOrLocateLocalChapter(chapter: chapter, mangaTitle: mangaTitle, destinationURL: destinationURL) {
            return localURLs
        }
        
        return try await client.pageURLs(chapter.id, priority: .interactive)
    }

    private func extractOrLocateLocalChapter(chapter: Chapter, mangaTitle: String, destinationURL: URL) -> [String]? {
        let root = destinationURL.appendingPathComponent(Naming.seriesDirname(mangaTitle))
        let base = Naming.chapterBasename(chapter)
        let fm = FileManager.default
        
        guard let contents = try? fm.contentsOfDirectory(atPath: root.path) else { return nil }
        
        var candidates: [String] = []
        let pattern = "^\(NSRegularExpression.escapedPattern(for: base))( \\(\\d+\\))?(\\.cbz)?$"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
        
        for item in contents {
            let range = NSRange(location: 0, length: item.utf16.count)
            if regex.firstMatch(in: item, options: [], range: range) != nil {
                candidates.append(item)
            }
        }
        
        guard !candidates.isEmpty else { return nil }
        
        // Prefer an extracted image folder over a .cbz: folders read directly,
        // while a .cbz must be decompressed. Fall back to newest .cbz otherwise.
        let folders = candidates.filter { !$0.hasSuffix(".cbz") }
        let cbzs = candidates.filter { $0.hasSuffix(".cbz") }
        let pool = folders.isEmpty ? cbzs : folders

        let best = pool.sorted {
            let date1 = (try? fm.attributesOfItem(atPath: root.appendingPathComponent($0).path)[.creationDate] as? Date) ?? Date.distantPast
            let date2 = (try? fm.attributesOfItem(atPath: root.appendingPathComponent($1).path)[.creationDate] as? Date) ?? Date.distantPast
            return date1 > date2
        }[0]
        let bestURL = root.appendingPathComponent(best)

        if best.hasSuffix(".cbz") {
            return cbzImageIDs(archiveURL: bestURL)
        } else {
            return localImages(in: bestURL)
        }
    }

    private func isImagePath(_ path: String) -> Bool {
        let p = path.lowercased()
        return p.hasSuffix(".jpg") || p.hasSuffix(".jpeg") || p.hasSuffix(".png") || p.hasSuffix(".webp") || p.hasSuffix(".gif")
    }

    // Index the archive's image entries and return one identifier per page. Pages
    // are decompressed on demand in pageData, avoiding an upfront whole-archive unzip.
    private func cbzImageIDs(archiveURL: URL) -> [String]? {
        guard let archive = try? Archive(url: archiveURL, accessMode: .read) else { return nil }
        let entries = archive.filter { isImagePath($0.path) }
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        guard !entries.isEmpty else { return nil }
        archives[archiveURL.path] = archive
        return entries.map { "\(Self.cbzScheme)\(archiveURL.path)\u{0}\($0.path)" }
    }

    private func cbzData(id: String) throws -> Data {
        let parts = id.components(separatedBy: "\u{0}")
        guard parts.count == 3 else { throw APIError.malformed }
        let archivePath = parts[1], entryPath = parts[2]
        let archive: Archive
        if let cached = archives[archivePath] {
            archive = cached
        } else {
            archive = try Archive(url: URL(fileURLWithPath: archivePath), accessMode: .read)
            archives[archivePath] = archive
        }
        guard let entry = archive[entryPath] else { throw APIError.malformed }
        var data = Data()
        _ = try archive.extract(entry, skipCRC32: true) { data.append($0) }
        return data
    }
    
    private func localImages(in folder: URL) -> [String]? {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(atPath: folder.path) else { return nil }
        let images = files.filter { $0.lowercased().hasSuffix(".jpg") || $0.lowercased().hasSuffix(".jpeg") || $0.lowercased().hasSuffix(".png") || $0.lowercased().hasSuffix(".webp") || $0.lowercased().hasSuffix(".gif") }
        let sorted = images.sorted(by: { $0.localizedStandardCompare($1) == .orderedAscending })
        guard !sorted.isEmpty else { return nil }
        return sorted.map { folder.appendingPathComponent($0).absoluteString }
    }

    func pageData(at url: String) async throws -> Data {
        if let cached = cache.object(forKey: url as NSString) {
            return cached as Data
        }
        if url.hasPrefix(Self.cbzScheme) {
            let data = try cbzData(id: url)
            cache.setObject(data as NSData, forKey: url as NSString, cost: data.count)
            return data
        }
        if url.starts(with: "file://"), let fileURL = URL(string: url) {
            let data = try Data(contentsOf: fileURL)
            cache.setObject(data as NSData, forKey: url as NSString, cost: data.count)
            return data
        }
        let data = try await fetchWithRetry(url)
        cache.setObject(data as NSData, forKey: url as NSString, cost: data.count)
        return data
    }

    private func backoffDelay(_ attempt: Int) -> Double {
        backoffBase * pow(2.0, Double(attempt)) + Double.random(in: 0..<0.1)
    }

    private func fetchWithRetry(_ url: String) async throws -> Data {
        var lastError: Error?
        for attempt in 0...maxRetries {
            guard let requestURL = URL(string: url) else { throw APIError.malformed }
            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await session.data(from: requestURL)
            } catch {
                lastError = error
                try? await Task.sleep(for: .seconds(backoffDelay(attempt)))
                continue
            }
            guard let http = response as? HTTPURLResponse else { throw APIError.malformed }
            let code = http.statusCode
            if code == 429 {
                let header = http.value(forHTTPHeaderField: "Retry-After")
                let delay = header.flatMap(Double.init) ?? backoffDelay(attempt)
                try? await Task.sleep(for: .seconds(delay))
                continue
            }
            if code >= 500 {
                lastError = APIError.status(code: code, errors: [])
                try? await Task.sleep(for: .seconds(backoffDelay(attempt)))
                continue
            }
            if code >= 400 { throw APIError.status(code: code, errors: []) }
            return data
        }
        if let apiError = lastError as? APIError { throw apiError }
        throw APIError.transport(underlying: lastError.map { String(describing: $0) } ?? url)
    }
}
