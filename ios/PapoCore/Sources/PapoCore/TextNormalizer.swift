import Foundation

/// String helpers shared by every matcher. "Folding" = lowercase + no accents,
/// so "Não", "nao" and "NÃO" all compare equal.
public enum TextNormalizer {
    /// Lowercased, accent-free, with surrounding punctuation/whitespace removed.
    public static func fold(_ text: String) -> String {
        stripDiacritics(text.lowercased()).trimmingCharacters(in: edgeTrimSet)
    }

    /// Lowercased with accents kept, surrounding punctuation removed.
    public static func lower(_ text: String) -> String {
        text.lowercased().trimmingCharacters(in: edgeTrimSet)
    }

    /// Folds every word of a phrase and joins them with single spaces.
    public static func foldPhrase(_ text: String) -> String {
        Tokenizer.words(in: text).map(fold).filter { !$0.isEmpty }.joined(separator: " ")
    }

    public static func stripDiacritics(_ text: String) -> String {
        let scalars = text.decomposedStringWithCanonicalMapping.unicodeScalars.filter {
            !(0x0300...0x036F).contains($0.value)
        }
        return String(String.UnicodeScalarView(scalars)).precomposedStringWithCanonicalMapping
    }

    /// True when the word carries an accent that only shows up in Portuguese (ã, ç, é, ...).
    public static func hasPortugueseDiacritics(_ text: String) -> Bool {
        text.lowercased().contains { portugueseMarks.contains($0) }
    }

    /// Removes parenthetical notes and keeps the first alternative:
    /// "know (a fact) / found out" → "know".
    public static func primaryMeaning(_ meaning: String) -> String {
        var text = meaning.replacingOccurrences(of: #"\([^)]*\)"#, with: "", options: .regularExpression)
        if let slash = text.firstIndex(of: "/") { text = String(text[..<slash]) }
        if let semicolon = text.firstIndex(of: ";") { text = String(text[..<semicolon]) }
        return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// All alternatives of a meaning: "house / home; place" → ["house", "home", "place"].
    public static func alternatives(_ meaning: String) -> [String] {
        let cleaned = meaning.replacingOccurrences(of: #"\([^)]*\)"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: " or ", with: "/")
        return cleaned
            .split(whereSeparator: { "/;,|".contains($0) })
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { !$0.isEmpty }
    }

    static let portugueseMarks: Set<Character> = ["ã", "õ", "ç", "á", "é", "í", "ó", "ú", "â", "ê", "ô", "à"]
    static let edgeTrimSet = CharacterSet.punctuationCharacters
        .union(.symbols)
        .union(.whitespacesAndNewlines)
}
