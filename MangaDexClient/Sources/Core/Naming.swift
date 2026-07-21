import Foundation

enum Naming {
    static let pageNameWidth = 3

    static func sanitize(_ name: String) -> String {
        var cleaned = String.UnicodeScalarView()
        for scalar in name.unicodeScalars {
            if scalar.value < 0x20 {
                cleaned.append("_")
                continue
            }
            switch scalar {
            case "<", ">", ":", "\"", "/", "\\", "|", "?", "*":
                cleaned.append("_")
            default:
                cleaned.append(scalar)
            }
        }
        let collapsed = String(cleaned)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        var result = collapsed
        while let last = result.last, last == "." || last == " " {
            result.removeLast()
        }
        return result.isEmpty ? "_" : result
    }

    static func seriesDirname(_ mangaTitle: String) -> String {
        sanitize(mangaTitle)
    }

    static func chapterBasename(_ chapter: Chapter) -> String {
        if let title = chapter.title, !title.trimmingCharacters(in: .whitespaces).isEmpty {
            if let number = chapter.chapter, !number.isEmpty {
                return sanitize("Chapter \(number) - \(title)")
            }
            return sanitize(title)
        }
        var parts: [String] = []
        if let volume = chapter.volume, !volume.isEmpty {
            parts.append("Vol.\(volume)")
        }
        if let number = chapter.chapter, !number.isEmpty {
            parts.append("Ch.\(number)")
        } else {
            parts.append("Oneshot")
        }
        let group = chapter.groupNames.joined(separator: ", ")
        if !group.isEmpty {
            parts.append("[\(group)]")
        }
        return sanitize(parts.joined(separator: " "))
    }

    static func pageFilename(index: Int, url: String) -> String {
        let path = URLComponents(string: url)?.path ?? url
        var ext = (path as NSString).pathExtension
        if ext.isEmpty { ext = "jpg" }
        let number = String(format: "%0\(pageNameWidth)d", index)
        return "\(number).\(ext)"
    }
}
