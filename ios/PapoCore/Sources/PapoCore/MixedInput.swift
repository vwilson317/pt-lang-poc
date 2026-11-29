import Foundation

/// A run of consecutive words in the same language inside a mixed sentence.
public struct LanguageRun: Hashable, Sendable {
    public let text: String
    public let isPortuguese: Bool
    /// Index range into the token array.
    public let tokenRange: ClosedRange<Int>
}

/// The result of reading something like "I want to comprar um carro amanhã":
/// which words are Portuguese, grouped into runs.
public struct MixedInputAnalysis: Sendable {
    public let tokens: [Token]
    /// Per token: the resolved language for words, nil for spaces/punctuation.
    public let languages: [WordLanguage?]
    public let runs: [LanguageRun]

    public var portugueseRuns: [LanguageRun] { runs.filter(\.isPortuguese) }
    public var portugueseWords: [String] {
        tokens.indices.filter { languages[$0] == .portuguese }.map { tokens[$0].text }
    }
    public var wordCount: Int { languages.compactMap { $0 }.count }
    public var hasPortuguese: Bool { languages.contains(.portuguese) }
    public var isAllPortuguese: Bool { wordCount > 0 && !languages.contains(.english) }
    public var hasEnglish: Bool { languages.contains(.english) }
}

/// Handles replies typed in English, Portuguese or a mix of both.
public enum MixedInput {
    /// Resolves each word to Portuguese or English. `guess` gives a first opinion per word
    /// (usually `Lexicon.language(of:)` plus the user's vocabulary); ambiguous words like
    /// "a", "me", "no" follow their neighbours: "eu quero a casa" → Portuguese,
    /// "I want a house" → English.
    public static func analyze(_ text: String, guess: (String) -> WordLanguage) -> MixedInputAnalysis {
        let tokens = Tokenizer.tokenize(text)
        var languages: [WordLanguage?] = tokens.map { $0.isWord ? guess($0.text) : nil }

        // Unknown words (names, slang) count as English unless boxed in by Portuguese.
        let wordIndices = tokens.indices.filter { tokens[$0].isWord }
        let initial = languages
        for (position, tokenIndex) in wordIndices.enumerated() {
            guard let language = initial[tokenIndex], language == .ambiguous || language == .unknown else { continue }
            let left = wordIndices[..<position].reversed().lazy.compactMap { definite(initial[$0]) }.first
            let right = wordIndices[(position + 1)...].lazy.compactMap { definite(initial[$0]) }.first
            let resolved: WordLanguage
            switch (left, right) {
            case (.portuguese?, .portuguese?), (.portuguese?, nil), (nil, .portuguese?):
                resolved = .portuguese
            default:
                resolved = .english
            }
            languages[tokenIndex] = resolved
        }

        return MixedInputAnalysis(tokens: tokens, languages: languages, runs: buildRuns(tokens: tokens, languages: languages))
    }

    private static func definite(_ language: WordLanguage?) -> WordLanguage? {
        switch language {
        case .portuguese?: return .portuguese
        case .english?: return .english
        default: return nil
        }
    }

    /// Consecutive same-language words; only spaces may sit between words of a run.
    static func buildRuns(tokens: [Token], languages: [WordLanguage?]) -> [LanguageRun] {
        var runs: [LanguageRun] = []
        var start: Int?
        var end = 0
        var runIsPortuguese = false

        func close() {
            if let first = start {
                let text = tokens[first...end].map(\.text).joined()
                runs.append(LanguageRun(text: text, isPortuguese: runIsPortuguese, tokenRange: first...end))
            }
            start = nil
        }

        for index in tokens.indices {
            if let language = languages[index] {
                let isPortuguese = language == .portuguese
                if start != nil && isPortuguese != runIsPortuguese { close() }
                if start == nil {
                    start = index
                    runIsPortuguese = isPortuguese
                }
                end = index
            } else if !tokens[index].text.allSatisfy({ $0 == " " }) {
                close()
            }
        }
        close()
        return runs
    }

    /// Rebuilds the sentence in English by swapping each Portuguese run for its meaning,
    /// so the whole thing can be translated to Portuguese in one go (keeping grammar
    /// natural instead of word-by-word). Runs without a gloss are left as typed.
    public static func englishDraft(_ analysis: MixedInputAnalysis, glosses: [String: String]) -> String {
        var output = ""
        var index = 0
        let runStarts = Dictionary(analysis.runs.map { ($0.tokenRange.lowerBound, $0) }, uniquingKeysWith: { first, _ in first })
        while index < analysis.tokens.count {
            if let run = runStarts[index] {
                if run.isPortuguese, let gloss = glosses[run.text], !gloss.isEmpty {
                    output += gloss
                } else {
                    output += run.text
                }
                index = run.tokenRange.upperBound + 1
            } else {
                output += analysis.tokens[index].text
                index += 1
            }
        }
        return output
    }

    /// Which of the Portuguese words the user typed survived into the final translation
    /// (same word family counts, so "quero" in the input and "queria" in the output match).
    public static func keptWords(typed: [String], translation: String, familyKey: (String) -> String) -> (kept: [String], changed: [String]) {
        let outputFamilies = Set(Tokenizer.words(in: translation).map(familyKey))
        var kept: [String] = [], changed: [String] = []
        var seen = Set<String>()
        for word in typed {
            let key = familyKey(word)
            guard seen.insert(TextNormalizer.fold(word)).inserted else { continue }
            if outputFamilies.contains(key) { kept.append(word) } else { changed.append(word) }
        }
        return (kept, changed)
    }
}

/// Offline fallback when Apple's translation models aren't available (or in the
/// Simulator): greedy word/phrase substitution from the bundled glossary. Rough, but
/// it keeps the reply screen useful with no network and no downloads.
public enum RoughTranslator {
    public static func englishToPortuguese(_ text: String, lexicon: Lexicon) -> String {
        let tokens = Tokenizer.tokenize(text)
        let wordIndices = tokens.indices.filter { tokens[$0].isWord }
        var replacement: [Int: String] = [:]   // token index → text
        var matchedEntry: [Int: GlossaryEntry] = [:]
        var skip = Set<Int>()

        var position = 0
        while position < wordIndices.count {
            var matched = false
            for length in stride(from: min(4, wordIndices.count - position), through: 1, by: -1) {
                let slice = wordIndices[position..<(position + length)]
                let first = slice.first!, last = slice.last!
                guard Annotator.isContiguous(tokens[first...last]) else { continue }
                let phrase = slice.map { tokens[$0].text }.joined(separator: " ")
                guard let entry = lexicon.portuguese(forEnglish: phrase) else { continue }
                replacement[first] = matchCase(of: tokens[first].text, TextNormalizer.primaryMeaning(entry.pt))
                matchedEntry[first] = entry
                for index in first...last where index != first { skip.insert(index) }
                position += length
                matched = true
                break
            }
            if !matched { position += 1 }
        }

        // "to" before an infinitive disappears in Portuguese: "want to buy" → "quero comprar".
        for (position, index) in wordIndices.enumerated() where tokens[index].text.lowercased() == "to" {
            guard position + 1 < wordIndices.count,
                  let next = matchedEntry[wordIndices[position + 1]],
                  next.type == "verb", next.lemma == nil else { continue }
            skip.insert(index)
            if index + 1 < tokens.count, !tokens[index + 1].isWord, tokens[index + 1].text.allSatisfy({ $0 == " " }) {
                skip.insert(index + 1)
            }
        }

        var output = ""
        for index in tokens.indices where !skip.contains(index) {
            output += replacement[index] ?? tokens[index].text
        }
        return output
    }

    public static func portugueseToEnglish(_ text: String, lexicon: Lexicon) -> String {
        Tokenizer.tokenize(text).map { token in
            guard token.isWord, let meaning = lexicon.inlineMeaning(token.text) else { return token.text }
            return matchCase(of: token.text, meaning)
        }.joined()
    }

    static func matchCase(of original: String, _ replacement: String) -> String {
        guard let first = original.first, first.isUppercase, let head = replacement.first else { return replacement }
        return head.uppercased() + replacement.dropFirst()
    }
}
