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
