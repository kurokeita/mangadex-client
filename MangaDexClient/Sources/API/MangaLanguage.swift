import Foundation

struct MangaLanguage: Identifiable, Sendable {
    let code: String
    let name: String
    var id: String { code }
}

enum MangaLanguages {
    static let all: [MangaLanguage] = [
        MangaLanguage(code: "en", name: "English"),
        MangaLanguage(code: "ar", name: "Arabic"),
        MangaLanguage(code: "bg", name: "Bulgarian"),
        MangaLanguage(code: "zh", name: "Chinese (Simplified)"),
        MangaLanguage(code: "zh-hk", name: "Chinese (Traditional)"),
        MangaLanguage(code: "cs", name: "Czech"),
        MangaLanguage(code: "da", name: "Danish"),
        MangaLanguage(code: "nl", name: "Dutch"),
        MangaLanguage(code: "tl", name: "Filipino"),
        MangaLanguage(code: "fi", name: "Finnish"),
        MangaLanguage(code: "fr", name: "French"),
        MangaLanguage(code: "de", name: "German"),
        MangaLanguage(code: "el", name: "Greek"),
        MangaLanguage(code: "he", name: "Hebrew"),
        MangaLanguage(code: "hi", name: "Hindi"),
        MangaLanguage(code: "hu", name: "Hungarian"),
        MangaLanguage(code: "id", name: "Indonesian"),
        MangaLanguage(code: "it", name: "Italian"),
        MangaLanguage(code: "ja", name: "Japanese"),
        MangaLanguage(code: "ko", name: "Korean"),
        MangaLanguage(code: "ms", name: "Malay"),
        MangaLanguage(code: "no", name: "Norwegian"),
        MangaLanguage(code: "fa", name: "Persian"),
        MangaLanguage(code: "pl", name: "Polish"),
        MangaLanguage(code: "pt", name: "Portuguese"),
        MangaLanguage(code: "pt-br", name: "Portuguese (Brazil)"),
        MangaLanguage(code: "ro", name: "Romanian"),
        MangaLanguage(code: "ru", name: "Russian"),
        MangaLanguage(code: "es", name: "Spanish"),
        MangaLanguage(code: "es-la", name: "Spanish (Latin America)"),
        MangaLanguage(code: "sv", name: "Swedish"),
        MangaLanguage(code: "th", name: "Thai"),
        MangaLanguage(code: "tr", name: "Turkish"),
        MangaLanguage(code: "uk", name: "Ukrainian"),
        MangaLanguage(code: "vi", name: "Vietnamese"),
    ]

    static func name(for code: String) -> String {
        all.first { $0.code == code }?.name ?? code
    }
}
