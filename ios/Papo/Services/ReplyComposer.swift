import Foundation
import PapoCore

struct ReplyResult: Equatable {
    var input: String
    /// The fully-English sentence that was translated ("Understood as …").
    var englishDraft: String
    var portuguese: String
    /// English meaning of an all-Portuguese reply, so the user can check it.
    var backTranslation: String?
    /// true when Apple translation wasn't available and the dictionary was used.
    var usedFallback: Bool
    var typedPortuguese: [String]
    var kept: [String]
    var changed: [String]
    var allPortuguese: Bool
    var xp: Int
}

/// Turns "I want to comprar um carro amanhã" into natural Portuguese:
/// 1. spot the Portuguese words, 2. swap them for English meanings to get one clean English
/// sentence, 3. translate that whole sentence, 4. check which of the user's own Portuguese
/// words made it into the result (they earn XP). Grammar and conjugation are never graded.
@MainActor
enum ReplyComposer {
    static func compose(_ input: String, translator: Translator, vocabulary: VocabularyStore) async -> ReplyResult {
        let lexicon = vocabulary.lexicon
        let guesser = LanguageGuesser(lexicon: lexicon, vocabulary: vocabulary.index)
        let analysis = MixedInput.analyze(input, guess: guesser.guess)
        let typed = analysis.portugueseWords

        if analysis.isAllPortuguese {
            let back = await translator.translate(input, .toEnglish)
            return ReplyResult(
                input: input,
                englishDraft: input,
                portuguese: input,
                backTranslation: back ?? RoughTranslator.portugueseToEnglish(input, lexicon: lexicon),
                usedFallback: back == nil,
                typedPortuguese: typed,
                kept: unique(typed),
                changed: [],
                allPortuguese: true,
                xp: XP.reply(kept: unique(typed).count, changed: 0, allPortuguese: true)
            )
        }

        var glosses: [String: String] = [:]
        for run in analysis.portugueseRuns where glosses[run.text] == nil {
            if let meaning = lexicon.inlineMeaning(run.text) {
                glosses[run.text] = meaning
            } else if let translated = await translator.translate(run.text, .toEnglish) {
                glosses[run.text] = translated.trimmingCharacters(in: CharacterSet(charactersIn: ".!? "))
            } else {
                glosses[run.text] = RoughTranslator.portugueseToEnglish(run.text, lexicon: lexicon)
            }
        }
        let draft = MixedInput.englishDraft(analysis, glosses: glosses)

        var portuguese: String
        var usedFallback = false
        if let translated = await translator.translate(draft, .toPortuguese) {
            portuguese = translated
        } else {
            portuguese = RoughTranslator.englishToPortuguese(draft, lexicon: lexicon)
            usedFallback = true
        }

        let comparison = MixedInput.keptWords(typed: typed, translation: portuguese, familyKey: lexicon.familyKey)
        return ReplyResult(
            input: input,
            englishDraft: draft,
            portuguese: portuguese,
            backTranslation: nil,
            usedFallback: usedFallback,
            typedPortuguese: typed,
            kept: comparison.kept,
            changed: comparison.changed,
            allPortuguese: false,
            xp: XP.reply(kept: comparison.kept.count, changed: comparison.changed.count, allPortuguese: false)
        )
    }

    private static func unique(_ words: [String]) -> [String] {
        var seen = Set<String>()
        return words.filter { seen.insert(TextNormalizer.fold($0)).inserted }
    }
}
