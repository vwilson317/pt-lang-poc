import Foundation

/// A deliberately loose stemmer: it maps a word to a "family key" so different
/// conjugations, genders and plurals of the same word compare equal
/// (falar / falou / falando → "fal", bonito / bonitas → "bonit").
/// It over-merges now and then (casa / caso); that is fine for highlighting
/// "related forms" and for not punishing grammar mistakes.
public enum PortugueseStemmer {
    public static func stem(_ word: String) -> String {
        var folded = TextNormalizer.fold(word)
        guard folded.count > 3 else { return folded }

        if let diminutive = diminutives.first(where: { canStrip($0, from: folded) }) {
            folded = String(folded.dropLast(diminutive.count))
        }
        if let suffix = suffixes.first(where: { canStrip($0, from: folded) }) {
            folded = String(folded.dropLast(suffix.count))
        }
        return folded
    }

    private static func canStrip(_ suffix: String, from word: String) -> Bool {
        word.hasSuffix(suffix) && word.count - suffix.count >= minimumStemLength
    }

    static let minimumStemLength = 3

    static let diminutives = ["zinhos", "zinhas", "zinho", "zinha", "inhos", "inhas", "inho", "inha", "mente"]

    /// Longest first, so "aremos" wins over "os".
    static let suffixes: [String] = [
        // verbs
        "ariamos", "eriamos", "iriamos", "assemos", "essemos", "issemos",
        "aremos", "eremos", "iremos", "avamos", "ariam", "eriam", "iriam",
        "assem", "essem", "issem", "arao", "erao", "irao",
        "aram", "eram", "iram", "arem", "erem", "irem", "avam", "aria", "eria", "iria",
        "arei", "erei", "irei", "asse", "esse", "isse", "amos", "emos", "imos", "iamos",
        "ando", "endo", "indo", "ados", "idos", "adas", "idas",
        "ado", "ido", "ada", "ida", "ava", "iam", "ara", "era", "ira",
        "ar", "er", "ir", "ou", "eu", "iu", "am", "em", "ei", "ia",
        // nouns / adjectives
        "aos", "oes", "aes", "ais", "eis", "ois", "al", "el", "ao",
        "as", "es", "os", "is", "us",
        "a", "e", "o", "i", "s",
    ].sorted { $0.count > $1.count }
}
