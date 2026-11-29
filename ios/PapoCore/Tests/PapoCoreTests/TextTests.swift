import XCTest
@testable import PapoCore

final class TextTests: XCTestCase {
    func testFoldRemovesAccentsCaseAndEdgePunctuation() {
        XCTAssertEqual(TextNormalizer.fold("Não!"), "nao")
        XCTAssertEqual(TextNormalizer.fold("  Coração, "), "coracao")
        XCTAssertEqual(TextNormalizer.fold("AÇÚCAR"), "acucar")
        XCTAssertEqual(TextNormalizer.foldPhrase("Tudo   bem?"), "tudo bem")
    }

    func testPrimaryMeaningAndAlternatives() {
        XCTAssertEqual(TextNormalizer.primaryMeaning("know (a fact) / found out"), "know")
        XCTAssertEqual(TextNormalizer.alternatives("house / home; place"), ["house", "home", "place"])
        XCTAssertEqual(TextNormalizer.alternatives("the (masc)"), ["the"])
    }

    func testTokenizerIsLosslessAndKeepsJoinedWords() {
        let text = "Oi, tudo bem? Vou pra praia d'água-doce 😂\nkkk"
        let tokens = Tokenizer.tokenize(text)
        XCTAssertEqual(tokens.map(\.text).joined(), text)
        XCTAssertEqual(Tokenizer.words(in: text), ["Oi", "tudo", "bem", "Vou", "pra", "praia", "d'água-doce", "kkk"])
    }

    func testStemmerGroupsWordFamilies() {
        let stem = PortugueseStemmer.stem
        XCTAssertEqual(stem("falar"), stem("falou"))
        XCTAssertEqual(stem("falando"), stem("falamos"))
        XCTAssertEqual(stem("bonito"), stem("bonitas"))
        XCTAssertEqual(stem("amigo"), stem("amigas"))
        XCTAssertEqual(stem("casa"), stem("casinha"))
        XCTAssertEqual(stem("cafezinho"), stem("café"))
        XCTAssertEqual(stem("bem"), "bem")
        XCTAssertNotEqual(stem("falar"), stem("comer"))
    }

    func testLenientMatcherIgnoresAccentsTyposAndConjugation() {
        XCTAssertEqual(LenientMatcher.grade(answer: "está", expected: "está"), .exact)
        XCTAssertEqual(LenientMatcher.grade(answer: "esta", expected: "está"), .accents)
        XCTAssertEqual(LenientMatcher.grade(answer: "obrigdo", expected: "obrigado"), .typo)
        XCTAssertEqual(LenientMatcher.grade(answer: "falo", expected: "falar"), .otherForm)
        XCTAssertEqual(LenientMatcher.grade(answer: "carro", expected: "o carro"), .exact)
        XCTAssertEqual(LenientMatcher.grade(answer: "home", expected: "house / home"), .exact)
        XCTAssertEqual(LenientMatcher.grade(answer: "speak", expected: "to speak"), .exact)
        XCTAssertEqual(LenientMatcher.grade(answer: "sim", expected: "sem"), .wrong)
        XCTAssertEqual(LenientMatcher.grade(answer: "gato", expected: "cachorro"), .wrong)
        XCTAssertEqual(LenientMatcher.grade(answer: "", expected: "casa"), .wrong)
        XCTAssertTrue(MatchQuality.typo.isAccepted)
        XCTAssertFalse(MatchQuality.wrong.isAccepted)
    }
}
