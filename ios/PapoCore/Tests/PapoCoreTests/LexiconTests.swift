import XCTest
@testable import PapoCore

final class LexiconTests: XCTestCase {
    let lexicon = Lexicon.shared

    func testBundledDataLoads() {
        XCTAssertGreaterThan(lexicon.entries.count, 2000)
        XCTAssertNotNil(lexicon.portugueseRank(of: "de"))
        XCTAssertNotNil(lexicon.englishRank(of: "the"))
    }

    func testGlossLookupIgnoresCaseAndAccents() {
        XCTAssertEqual(lexicon.gloss("Falou")?.lemma, "falar")
        XCTAssertEqual(lexicon.gloss("nao")?.pt, "não")
        XCTAssertTrue(lexicon.gloss("Tudo bem")?.en.contains("how are you") ?? false)
        XCTAssertEqual(lexicon.inlineMeaning("vai"), "go")
        XCTAssertEqual(lexicon.inlineMeaning("quero"), "want")
        XCTAssertEqual(lexicon.inlineMeaning("falar"), "speak")
    }

    func testFamilyKeysUseVerbLemmas() {
        XCTAssertEqual(lexicon.familyKey("vou"), lexicon.familyKey("ir"))
        XCTAssertEqual(lexicon.familyKey("vamos"), lexicon.familyKey("vai"))
        XCTAssertEqual(lexicon.familyKey("falou"), lexicon.familyKey("falando"))
    }

    func testReverseLookup() {
        XCTAssertEqual(lexicon.portuguese(forEnglish: "house")?.pt, "casa")
        XCTAssertEqual(lexicon.portuguese(forEnglish: "I want")?.pt, "quero")
        XCTAssertEqual(lexicon.portuguese(forEnglish: "tomorrow")?.pt, "amanhã")
    }

    func testLanguageGuessing() {
        XCTAssertEqual(lexicon.language(of: "comprar"), .portuguese)
        XCTAssertEqual(lexicon.language(of: "amanhã"), .portuguese)
        XCTAssertEqual(lexicon.language(of: "eu"), .portuguese)
        XCTAssertEqual(lexicon.language(of: "que"), .portuguese)
        XCTAssertEqual(lexicon.language(of: "want"), .english)
        XCTAssertEqual(lexicon.language(of: "the"), .english)
        XCTAssertEqual(lexicon.language(of: "a"), .ambiguous)
        XCTAssertEqual(lexicon.language(of: "Do"), .ambiguous)
        XCTAssertEqual(lexicon.language(of: "xyzzy"), .unknown)
    }
}

final class MixedInputTests: XCTestCase {
    let lexicon = Lexicon.shared

    func analyze(_ text: String) -> MixedInputAnalysis {
        MixedInput.analyze(text, guess: lexicon.language(of:))
    }

    func testMixedSentenceSplitsIntoRuns() {
        let analysis = analyze("I want to comprar um carro amanhã")
        XCTAssertEqual(analysis.runs.map(\.text), ["I want to", "comprar um carro amanhã"])
        XCTAssertEqual(analysis.runs.map(\.isPortuguese), [false, true])
        XCTAssertEqual(analysis.portugueseWords, ["comprar", "um", "carro", "amanhã"])
        XCTAssertFalse(analysis.isAllPortuguese)
    }

    func testAmbiguousWordsFollowNeighbours() {
        XCTAssertTrue(analyze("eu quero a casa").isAllPortuguese)
        let english = analyze("Do you want to come to my casa")
        XCTAssertEqual(english.portugueseWords, ["casa"])
        XCTAssertEqual(analyze("me ajuda with this please").portugueseWords, ["me", "ajuda"])
    }

    func testPunctuationBreaksRuns() {
        let analysis = analyze("Valeu, see you amanhã!")
        XCTAssertEqual(analysis.runs.map(\.text), ["Valeu", "see you", "amanhã"])
    }

    func testEnglishDraftSwapsPortugueseRuns() {
        let analysis = analyze("I want to comprar um carro tomorrow")
        let draft = MixedInput.englishDraft(analysis, glosses: ["comprar um carro": "buy a car"])
        XCTAssertEqual(draft, "I want to buy a car tomorrow")
    }

    func testKeptWordsMatchesWordFamilies() {
        let result = MixedInput.keptWords(
            typed: ["quero", "carro", "amanhã"],
            translation: "Eu queria comprar um automóvel amanhã.",
            familyKey: lexicon.familyKey
        )
        XCTAssertEqual(result.kept, ["quero", "amanhã"])
        XCTAssertEqual(result.changed, ["carro"])
    }

    func testRoughTranslatorFallback() {
        let pt = RoughTranslator.englishToPortuguese("I want a house", lexicon: lexicon)
        XCTAssertTrue(pt.lowercased().hasPrefix("quero"), pt)
        XCTAssertTrue(pt.contains("casa"), pt)
        XCTAssertEqual(RoughTranslator.portugueseToEnglish("Amanhã", lexicon: lexicon), "Tomorrow")
        let infinitive = RoughTranslator.englishToPortuguese("I want to buy a car", lexicon: lexicon)
        XCTAssertFalse(infinitive.contains("para"), infinitive)
        XCTAssertTrue(infinitive.contains("quero comprar") || infinitive.contains("Quero comprar"), infinitive)
    }
}
