import Foundation

enum ComicInfo {
    static func build(mangaTitle: String, chapter: Chapter, pageCount: Int) -> Data {
        let fields: [(String, String)] = [
            ("Series", mangaTitle),
            ("Title", chapter.title ?? ""),
            ("Volume", chapter.volume ?? ""),
            ("Number", chapter.chapter ?? ""),
            ("LanguageISO", chapter.language ?? ""),
            ("PageCount", String(pageCount)),
            ("Translator", chapter.groupNames.joined(separator: ", ")),
        ]
        return serialize(fields)
    }

    static func buildVolume(mangaTitle: String, volume: String, chapters: [Chapter], pageCount: Int) -> Data {
        let numbers = chapters.compactMap(\.chapter).filter { !$0.isEmpty }
        let number: String
        if let first = numbers.first, let last = numbers.last {
            number = first == last ? first : "\(first)-\(last)"
        } else {
            number = ""
        }
        let groups = chapters.flatMap(\.groupNames)
        var seenGroups: Set<String> = []
        let translators = groups.filter { seenGroups.insert($0).inserted }
        let fields: [(String, String)] = [
            ("Series", mangaTitle),
            ("Volume", volume),
            ("Number", number),
            ("LanguageISO", chapters.first?.language ?? ""),
            ("PageCount", String(pageCount)),
            ("Translator", translators.joined(separator: ", ")),
        ]
        return serialize(fields)
    }

    private static func serialize(_ fields: [(String, String)]) -> Data {
        var xml = "<?xml version='1.0' encoding='utf-8'?>\n<ComicInfo>"
        for (tag, text) in fields {
            xml += "<\(tag)>\(escape(text))</\(tag)>"
        }
        xml += "</ComicInfo>"
        return Data(xml.utf8)
    }

    private static func escape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}
