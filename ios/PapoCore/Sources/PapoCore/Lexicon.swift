import Foundation

public struct GlossaryEntry: Codable, Hashable, Sendable {
    public let pt: String
    public let en: String
    /// Part of speech ("noun", "verb", "phrase", ...).
    public let t: String?
    /// Base form for conjugated verbs ("falou" → "falar").
    public let l: String?
    /// Frequency rank for the core word list (1 = most common).
    public let r: Int?

    public init(pt: String, en: String, type: String? = nil, lemma: String? = nil, rank: Int? = nil) {
        self.pt = pt
        self.en = en
        self.t = type
        self.l = lemma
        self.r = rank
    }

    public var type: String? { t }
    public var lemma: String? { l }
    public var rank: Int? { r }
}

public enum WordLanguage: Hashable, Sendable {
    case portuguese, english, ambiguous, unknown
}

/// The bundled offline dictionary: ~2.4k glosses plus frequency-ranked Portuguese and
/// English word lists (exported from the Expo app's data by ios/scripts/export-lexicon.mjs).
public final class Lexicon: @unchecked Sendable {
    public static let shared: Lexicon = Lexicon.loadBundled()

    public let entries: [GlossaryEntry]
    private let byExact: [String: GlossaryEntry]
    private let byFolded: [String: GlossaryEntry]
    private let englishIndex: [String: GlossaryEntry]
    private let portugueseRank: [String: Int]   // folded word → rank
    private let englishRank: [String: Int]      // lowercase word → rank
    public let maxPhraseWords: Int

    public init(entries: [GlossaryEntry], portugueseWords: [String], englishWords: [String]) {
        self.entries = entries

        var exact: [String: GlossaryEntry] = [:]
        var folded: [String: GlossaryEntry] = [:]
        var longestPhrase = 1
        for entry in entries {
            let lower = entry.pt.lowercased()
            if exact[lower] == nil { exact[lower] = entry }
            let key = TextNormalizer.foldPhrase(entry.pt)
            if folded[key] == nil { folded[key] = entry }
            longestPhrase = max(longestPhrase, key.split(separator: " ").count)
        }
        byExact = exact
        byFolded = folded
        maxPhraseWords = min(longestPhrase, 5)

        // English → Portuguese, preferring base forms (no lemma) and frequent words.
        var english: [String: GlossaryEntry] = [:]
        let ordered = entries.sorted {
            let lhs = ($0.lemma == nil ? 0 : 1, $0.rank ?? Int.max, $0.pt.count)
            let rhs = ($1.lemma == nil ? 0 : 1, $1.rank ?? Int.max, $1.pt.count)
            return lhs < rhs
        }
        for entry in ordered {
            for meaning in TextNormalizer.alternatives(entry.en) {
                var key = meaning.lowercased()
                if entry.type == "verb", key.hasPrefix("to ") { key.removeFirst(3) }
                guard !key.isEmpty, key.split(separator: " ").count <= 4 else { continue }
                if english[key] == nil { english[key] = entry }
            }
        }
        englishIndex = english

        var ptRanks: [String: Int] = [:]
        for (offset, word) in portugueseWords.enumerated() {
            let key = TextNormalizer.fold(word)
            if !key.isEmpty, ptRanks[key] == nil { ptRanks[key] = offset + 1 }
        }
        portugueseRank = ptRanks

        var enRanks: [String: Int] = [:]
        for (offset, word) in englishWords.enumerated() {
            let key = word.lowercased()
            if !key.isEmpty, enRanks[key] == nil { enRanks[key] = offset + 1 }
        }
        englishRank = enRanks
    }

    public static func loadBundled() -> Lexicon {
        let bundle = Bundle.module
        func lines(_ name: String) -> [String] {
            guard let url = bundle.url(forResource: name, withExtension: "txt"),
                  let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
            return text.split(whereSeparator: \.isNewline).map(String.init)
        }
        var entries: [GlossaryEntry] = []
        if let url = bundle.url(forResource: "glossary", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([GlossaryEntry].self, from: data) {
            entries = decoded
        }
        return Lexicon(entries: entries, portugueseWords: lines("pt_words"), englishWords: lines("en_words"))
    }

    // MARK: - Lookup

    /// Gloss for a Portuguese word or phrase ("Falou", "tudo bem", "nao" → "não").
    public func gloss(_ portuguese: String) -> GlossaryEntry? {
        let lower = TextNormalizer.lower(portuguese)
        if let hit = byExact[lower] { return hit }
        return byFolded[TextNormalizer.foldPhrase(portuguese)]
    }

    /// Short English meaning suitable for dropping into a sentence ("he speaks" → "speaks",
    /// "to buy" → "buy", so "I want to comprar" becomes "I want to buy").
    public func inlineMeaning(_ portuguese: String) -> String? {
        guard let entry = gloss(portuguese) else { return nil }
        var meaning = TextNormalizer.primaryMeaning(entry.en)
        if entry.type == "verb" {
            for prefix in ["that i ", "that he ", "that we ", "that they ", "i ", "he ", "she ", "we ", "they ", "you ", "it ", "to "]
            where meaning.lowercased().hasPrefix(prefix) {
                meaning = String(meaning.dropFirst(prefix.count))
                break
            }
        }
        return meaning.isEmpty ? nil : meaning
    }

    /// Best Portuguese entry for an English word or short phrase ("house" → casa, "want" → querer).
    public func portuguese(forEnglish english: String) -> GlossaryEntry? {
        let key = english.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return englishIndex[key]
    }

    /// Infinitive / base form when known ("vou" → "ir"), otherwise the folded word.
    public func lemma(of word: String) -> String {
        if let lemma = gloss(word)?.lemma { return TextNormalizer.fold(lemma) }
        return TextNormalizer.fold(word)
    }

    /// Groups word forms into families: "vou", "vamos", "ir" share a key, as do "falou"/"falando".
    public func familyKey(_ word: String) -> String {
        PortugueseStemmer.stem(lemma(of: word))
    }

    public func portugueseRank(of word: String) -> Int? { portugueseRank[TextNormalizer.fold(word)] }
    public func englishRank(of word: String) -> Int? { englishRank[word.lowercased()] }

    /// Language of a single word, from accents and the relative frequency of the word in
    /// each language's list. Words common in both ("a", "me", "do", "come") are ambiguous.
    public func language(of word: String) -> WordLanguage {
        let lower = word.lowercased()
        if TextNormalizer.hasPortugueseDiacritics(lower) { return .portuguese }
        if Self.crossLanguageWords.contains(lower) { return .ambiguous }
        let pt = portugueseRank(of: lower)
        let en = englishRank(of: lower)
        switch (pt, en) {
        case (nil, nil): return .unknown
        case (.some, nil): return .portuguese
        case (nil, .some): return .english
        case let (.some(ptRank), .some(enRank)):
            if ptRank <= 60 && enRank <= 60 { return .ambiguous }
            if Double(enRank) / Double(ptRank) >= 3 { return .portuguese }
            if Double(ptRank) / Double(enRank) >= 3 { return .english }
            return .ambiguous
        }
    }

    /// Spelled the same in both languages and common in both.
    static let crossLanguageWords: Set<String> = [
        "a", "as", "do", "no", "me", "come", "more", "se", "so", "e", "o", "os",
    ]
}
