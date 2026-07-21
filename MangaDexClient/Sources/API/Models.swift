import Foundation

struct ScanlationGroup: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
}

struct CoverArt: Identifiable, Hashable, Sendable {
    let id: String
    let fileName: String
}

struct Manga: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let author: String
    let description: String
    let status: String?
    let contentRating: String?
    let availableLanguages: [String]
    let coverFileName: String?
}

struct Chapter: Identifiable, Hashable, Sendable, Codable {
    let id: String
    let volume: String?
    let chapter: String?
    let title: String?
    let language: String?
    let pages: Int?
    let externalURL: String?
    let groupIDs: [String]
    let groupNames: [String]
    let publishedAt: String?
}

struct VolumeCover: Sendable {
    let volume: String
    let fileName: String
    let locale: String
}

struct AtHomeServer: Sendable {
    let baseURL: String
    let hash: String
    let data: [String]
    let dataSaver: [String]

    func pageURLs(dataSaver: Bool = false) -> [String] {
        let quality = dataSaver ? "data-saver" : "data"
        let files = dataSaver ? self.dataSaver : self.data
        return files.map { "\(baseURL)/\(quality)/\(hash)/\($0)" }
    }
}

enum EntityMapper {
    static func relationships(_ entity: [String: Any], _ type: String) -> [[String: Any]] {
        let rels = entity["relationships"] as? [[String: Any]] ?? []
        return rels.filter { ($0["type"] as? String) == type }
    }

    static func pickTitle(_ attrs: [String: Any]) -> String {
        if let title = attrs["title"] as? [String: Any] {
            if let en = title["en"] as? String { return en }
            if let first = title.values.first as? String { return first }
        }
        if let alts = attrs["altTitles"] as? [[String: Any]] {
            for alt in alts {
                if let first = alt.values.first as? String { return first }
            }
        }
        return ""
    }

    static func manga(_ entity: [String: Any]) -> Manga {
        let attrs = entity["attributes"] as? [String: Any] ?? [:]
        var description = ""
        if let descDict = attrs["description"] as? [String: Any] {
            description = descDict["en"] as? String ?? ""
        }
        let cover = relationships(entity, "cover_art").first
        let coverName = (cover?["attributes"] as? [String: Any])?["fileName"] as? String
        let author = (relationships(entity, "author").first?["attributes"] as? [String: Any])?["name"] as? String ?? ""
        return Manga(
            id: entity["id"] as? String ?? "",
            title: pickTitle(attrs),
            author: author,
            description: description,
            status: attrs["status"] as? String,
            contentRating: attrs["contentRating"] as? String,
            availableLanguages: attrs["availableTranslatedLanguages"] as? [String] ?? [],
            coverFileName: coverName
        )
    }

    static func chapter(_ entity: [String: Any]) -> Chapter {
        let attrs = entity["attributes"] as? [String: Any] ?? [:]
        let groups = relationships(entity, "scanlation_group")
        let groupIDs = groups.compactMap { $0["id"] as? String }
        let groupNames = groups.compactMap { ($0["attributes"] as? [String: Any])?["name"] as? String }
        return Chapter(
            id: entity["id"] as? String ?? "",
            volume: attrs["volume"] as? String,
            chapter: attrs["chapter"] as? String,
            title: attrs["title"] as? String,
            language: attrs["translatedLanguage"] as? String,
            pages: attrs["pages"] as? Int,
            externalURL: attrs["externalUrl"] as? String,
            groupIDs: groupIDs,
            groupNames: groupNames,
            publishedAt: attrs["publishedAt"] as? String
        )
    }

    static func group(_ entity: [String: Any]) -> ScanlationGroup {
        let attrs = entity["attributes"] as? [String: Any] ?? [:]
        return ScanlationGroup(id: entity["id"] as? String ?? "", name: attrs["name"] as? String ?? "")
    }

    static func atHome(_ payload: [String: Any]) -> AtHomeServer {
        let chapter = payload["chapter"] as? [String: Any] ?? [:]
        return AtHomeServer(
            baseURL: payload["baseUrl"] as? String ?? "",
            hash: chapter["hash"] as? String ?? "",
            data: chapter["data"] as? [String] ?? [],
            dataSaver: chapter["dataSaver"] as? [String] ?? []
        )
    }
}
