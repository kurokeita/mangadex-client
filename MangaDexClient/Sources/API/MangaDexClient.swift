import Foundation

enum MangaOrder {
    case relevance, latestUpdated, recentlyAdded, followedCount, ratingHigh, ratingLow, titleAsc, titleDesc

    var queryItems: [URLQueryItem] {
        switch self {
        case .relevance:     [URLQueryItem(name: "order[relevance]", value: "desc")]
        case .latestUpdated: [URLQueryItem(name: "order[updatedAt]", value: "desc")]
        case .recentlyAdded: [URLQueryItem(name: "order[createdAt]", value: "desc")]
        case .followedCount: [URLQueryItem(name: "order[followedCount]", value: "desc")]
        case .ratingHigh:    [URLQueryItem(name: "order[rating]", value: "desc")]
        case .ratingLow:     [URLQueryItem(name: "order[rating]", value: "asc")]
        case .titleAsc:      [URLQueryItem(name: "order[title]", value: "asc")]
        case .titleDesc:     [URLQueryItem(name: "order[title]", value: "desc")]
        }
    }
}

final class MangaDexClient: Sendable {
    static let apiBase = URL(string: "https://api.mangadex.org")!
    static let uploadsBase = "https://uploads.mangadex.org"
    static let defaultUserAgent =
        "MangaDexClient/0.1.0 (+https://github.com/kurokeita/mangadex-downloader)"
    static let defaultRate = 3.0
    static let atHomeRatePerMinute = 40.0
    static let maxFeedLimit = 500
    static let offsetCap = 10_000
    static let contentRatings = ["safe", "suggestive", "erotica", "pornographic"]
    static let safeContentRatings = ["safe", "suggestive"]

    static func contentRatings(includeNSFW: Bool) -> [String] {
        includeNSFW ? contentRatings : safeContentRatings
    }

    private let session: URLSession
    private let limiter: RateLimiter
    private let atHomeLimiter: RateLimiter
    private let userAgent: String
    private let maxRetries: Int
    private let backoffBase: Double

    init(
        userAgent: String = MangaDexClient.defaultUserAgent,
        rate: Double = MangaDexClient.defaultRate,
        maxRetries: Int = 4,
        backoffBase: Double = 0.5,
        session: URLSession = .shared
    ) {
        self.userAgent = userAgent
        self.limiter = RateLimiter(ratePerSecond: rate)
        self.atHomeLimiter = RateLimiter(ratePerSecond: MangaDexClient.atHomeRatePerMinute, window: .seconds(60))
        self.maxRetries = maxRetries
        self.backoffBase = backoffBase
        self.session = session
    }

    private func backoffDelay(_ attempt: Int) -> Double {
        backoffBase * pow(2.0, Double(attempt)) + Double.random(in: 0..<0.1)
    }

    private func retryAfter(_ response: HTTPURLResponse, attempt: Int) -> Double {
        if let header = response.value(forHTTPHeaderField: "Retry-After"), let value = Double(header) {
            return value
        }
        return backoffDelay(attempt)
    }

    private func parseErrors(_ data: Data) -> [String] {
        guard
            let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let errors = obj["errors"] as? [[String: Any]]
        else { return [] }
        return errors.compactMap { $0["title"] as? String ?? $0["detail"] as? String }
    }

    private func requestJSON(path: String, query: [URLQueryItem] = [], priority: RequestPriority = .background, limiter overrideLimiter: RateLimiter? = nil) async throws -> [String: Any] {
        let limiter = overrideLimiter ?? self.limiter
        var components = URLComponents(
            url: Self.apiBase.appendingPathComponent(path),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = query.isEmpty ? nil : query
        var request = URLRequest(url: components.url!)
        request.httpMethod = "GET"
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 30

        var lastError: Error?
        for attempt in 0...maxRetries {
            await limiter.acquire(priority: priority)
            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await session.data(for: request)
            } catch {
                lastError = error
                try? await Task.sleep(for: .seconds(backoffDelay(attempt)))
                continue
            }
            guard let http = response as? HTTPURLResponse else { throw APIError.malformed }
            let code = http.statusCode
            if code == 429 {
                try? await Task.sleep(for: .seconds(retryAfter(http, attempt: attempt)))
                continue
            }
            if code == 404 { throw APIError.notFound(errors: parseErrors(data)) }
            if code >= 500 {
                lastError = APIError.status(code: code, errors: parseErrors(data))
                try? await Task.sleep(for: .seconds(backoffDelay(attempt)))
                continue
            }
            if code >= 400 { throw APIError.status(code: code, errors: parseErrors(data)) }
            guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw APIError.malformed
            }
            return obj
        }
        if let apiError = lastError as? APIError { throw apiError }
        if let lastError { throw APIError.transport(underlying: String(describing: lastError)) }
        throw APIError.rateLimited
    }

    private func dataArray(_ payload: [String: Any]) -> [[String: Any]] {
        payload["data"] as? [[String: Any]] ?? []
    }

    func browseManga(
        order: MangaOrder,
        title: String? = nil,
        status: String? = nil,
        limit: Int = 20,
        offset: Int = 0,
        includeNSFW: Bool = true,
        languages: [String] = []
    ) async throws -> [Manga] {
        var query = [
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "offset", value: String(offset)),
            URLQueryItem(name: "includes[]", value: "cover_art"),
            URLQueryItem(name: "includes[]", value: "author"),
        ]
        if let title, !title.isEmpty { query.append(URLQueryItem(name: "title", value: title)) }
        if let status, !status.isEmpty { query.append(URLQueryItem(name: "status[]", value: status)) }
        query += languages.map { URLQueryItem(name: "availableTranslatedLanguage[]", value: $0) }
        query += order.queryItems
        query += Self.contentRatings(includeNSFW: includeNSFW).map {
            URLQueryItem(name: "contentRating[]", value: $0)
        }
        let payload = try await requestJSON(path: "/manga", query: query)
        return dataArray(payload).map(EntityMapper.manga)
    }

    func searchManga(
        _ title: String,
        limit: Int = 20,
        offset: Int = 0,
        includeNSFW: Bool = true
    ) async throws -> [Manga] {
        try await browseManga(order: .relevance, title: title, limit: limit, offset: offset, includeNSFW: includeNSFW)
    }

    func getManga(_ mangaID: String) async throws -> Manga {
        let payload = try await requestJSON(
            path: "/manga/\(mangaID)",
            query: [URLQueryItem(name: "includes[]", value: "cover_art")]
        )
        guard let entity = payload["data"] as? [String: Any] else { throw APIError.malformed }
        return EntityMapper.manga(entity)
    }

    func getMangaFeed(
        _ mangaID: String,
        languages: [String] = [],
        groupID: String? = nil
    ) async throws -> [Chapter] {
        var chapters: [Chapter] = []
        var offset = 0
        while true {
            var query = [
                URLQueryItem(name: "limit", value: String(Self.maxFeedLimit)),
                URLQueryItem(name: "offset", value: String(offset)),
                URLQueryItem(name: "includes[]", value: "scanlation_group"),
                URLQueryItem(name: "order[volume]", value: "asc"),
                URLQueryItem(name: "order[chapter]", value: "asc"),
            ]
            query += Self.contentRatings.map { URLQueryItem(name: "contentRating[]", value: $0) }
            query += languages.map { URLQueryItem(name: "translatedLanguage[]", value: $0) }
            if let groupID { query.append(URLQueryItem(name: "groups[]", value: groupID)) }
            let payload = try await requestJSON(path: "/manga/\(mangaID)/feed", query: query)
            chapters += dataArray(payload).map(EntityMapper.chapter)
            let total = payload["total"] as? Int ?? 0
            offset += Self.maxFeedLimit
            if offset >= total || offset + Self.maxFeedLimit > Self.offsetCap { break }
        }
        return chapters
    }

    func getGroups(_ ids: [String]) async throws -> [ScanlationGroup] {
        var result: [ScanlationGroup] = []
        var index = 0
        while index < ids.count {
            let chunk = Array(ids[index..<min(index + 100, ids.count)])
            var query = chunk.map { URLQueryItem(name: "ids[]", value: $0) }
            query.append(URLQueryItem(name: "limit", value: "100"))
            let payload = try await requestJSON(path: "/group", query: query)
            result += dataArray(payload).map(EntityMapper.group)
            index += 100
        }
        return result
    }

    func getAtHomeServer(_ chapterID: String, priority: RequestPriority = .background) async throws -> AtHomeServer {
        let payload = try await requestJSON(path: "/at-home/server/\(chapterID)", priority: priority, limiter: atHomeLimiter)
        return EntityMapper.atHome(payload)
    }

    func pageURLs(_ chapterID: String, dataSaver: Bool = false, priority: RequestPriority = .background) async throws -> [String] {
        try await getAtHomeServer(chapterID, priority: priority).pageURLs(dataSaver: dataSaver)
    }

    func getCovers(_ mangaID: String) async throws -> [VolumeCover] {
        var result: [VolumeCover] = []
        var offset = 0
        while true {
            let query = [
                URLQueryItem(name: "manga[]", value: mangaID),
                URLQueryItem(name: "limit", value: "100"),
                URLQueryItem(name: "offset", value: String(offset)),
                URLQueryItem(name: "order[volume]", value: "asc"),
            ]
            let payload = try await requestJSON(path: "/cover", query: query)
            let entities = dataArray(payload)
            for entity in entities {
                let attrs = entity["attributes"] as? [String: Any] ?? [:]
                guard let fileName = attrs["fileName"] as? String else { continue }
                result.append(VolumeCover(
                    volume: attrs["volume"] as? String ?? "",
                    fileName: fileName,
                    locale: attrs["locale"] as? String ?? ""
                ))
            }
            let total = payload["total"] as? Int ?? 0
            offset += 100
            if entities.isEmpty || offset >= total { break }
        }
        return result
    }

    nonisolated func coverURL(mangaID: String, fileName: String, size: Int? = nil) -> String {
        let base = "\(Self.uploadsBase)/covers/\(mangaID)/\(fileName)"
        if let size, size == 256 || size == 512 {
            return "\(base).\(size).jpg"
        }
        return base
    }
}
