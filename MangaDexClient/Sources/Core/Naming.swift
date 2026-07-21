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

    static func volumeLabel(_ volume: String, padWidth: Int) -> String {
        volume.isEmpty ? "Volume" : "Vol.\(padChapterNumber(volume, width: padWidth))"
    }

    static func volumeBasename(mangaTitle: String, volume: String, padWidth: Int) -> String {
        sanitize("\(mangaTitle) - \(volumeLabel(volume, padWidth: padWidth))")
    }

    static func volumeNumberWidth(_ volumes: [String]) -> Int {
        let widths = volumes.filter { !$0.isEmpty }.map(intDigits)
        return max(widths.max() ?? 1, 1)
    }

    // Pad width sized to the largest integer part so `Chapter 02` sorts before
    // `Chapter 12` in readers that order archive entries alphabetically.
    static func volumePadWidth(_ chapters: [Chapter]) -> Int {
        let widths = chapters.compactMap(\.chapter).map(intDigits)
        return max(widths.max() ?? 1, 1)
    }

    static func volumeChapterSubdir(_ chapter: Chapter, padWidth: Int) -> String {
        let title = chapter.title?.trimmingCharacters(in: .whitespaces) ?? ""
        if let number = chapter.chapter, !number.isEmpty {
            let padded = padChapterNumber(number, width: padWidth)
            return sanitize(title.isEmpty ? "Chapter \(padded)" : "Chapter \(padded) - \(title)")
        }
        return sanitize(title.isEmpty ? "Oneshot" : title)
    }

    private static func intDigits(_ number: String) -> Int {
        let intPart = number.split(separator: ".", maxSplits: 1).first.map(String.init) ?? number
        return max(intPart.filter(\.isNumber).count, 1)
    }

    private static func padChapterNumber(_ number: String, width: Int) -> String {
        let parts = number.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let intPart = String(parts[0])
        guard !intPart.isEmpty, intPart.allSatisfy(\.isNumber) else { return number }
        let padded = String(repeating: "0", count: max(0, width - intPart.count)) + intPart
        return parts.count > 1 ? "\(padded).\(parts[1])" : padded
    }
}
