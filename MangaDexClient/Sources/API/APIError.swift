import Foundation

enum APIError: Error, LocalizedError, Sendable {
    case notFound(errors: [String])
    case status(code: Int, errors: [String])
    case transport(underlying: String)
    case rateLimited
    case malformed

    var errorDescription: String? {
        switch self {
        case let .notFound(errors):
            "Not found: \(errors.joined(separator: ", "))"
        case let .status(code, errors):
            "MangaDex API returned \(code): \(errors.joined(separator: ", "))"
        case let .transport(underlying):
            "Network error: \(underlying)"
        case .rateLimited:
            "Exhausted retries after repeated rate limiting"
        case .malformed:
            "Malformed response from MangaDex"
        }
    }
}
