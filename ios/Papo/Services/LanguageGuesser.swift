import Foundation
import NaturalLanguage
import PapoCore

/// Decides whether a typed word is Portuguese or English: bundled word frequencies first,
/// then the user's own vocabulary, then Apple's NaturalLanguage recognizer for words
/// neither list knows.
struct LanguageGuesser {
    let lexicon: Lexicon
    let vocabulary: VocabularyIndex

    func guess(_ word: String) -> WordLanguage {
        let base = lexicon.language(of: word)
        let inVocabulary = vocabulary.match(word: word)?.isExactForm == true
        switch base {
        case .portuguese, .english:
            return base
        case .ambiguous:
            return inVocabulary ? .portuguese : .ambiguous
        case .unknown:
            return inVocabulary ? .portuguese : Self.recognize(word)
        }
    }

    static func recognize(_ word: String) -> WordLanguage {
        guard word.count >= 4 else { return .unknown }
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [.portuguese, .english]
        recognizer.processString(word)
        let hypotheses = recognizer.languageHypotheses(withMaximum: 2)
        if (hypotheses[.portuguese] ?? 0) >= 0.8 { return .portuguese }
        if (hypotheses[.english] ?? 0) >= 0.8 { return .english }
        return .unknown
    }
}
