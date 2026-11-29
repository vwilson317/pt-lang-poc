import XCTest
@testable import PapoCore

final class VocabularyTests: XCTestCase {
    let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)

    func testDecodesHandWrittenMinimalJSON() throws {
        let bare = Data(#"[{"portuguese": "saudade", "english": "longing"}]"#.utf8)
        let doc = try PapoJSON.decoder().decode(VocabularyDocument.self, from: bare)
        XCTAssertEqual(doc.items.count, 1)
        XCTAssertEqual(doc.items[0].status, .new)

        let wrapped = Data(#"{"version": 1, "items": [{"portuguese": "casa"}]}"#.utf8)
        let doc2 = try PapoJSON.decoder().decode(VocabularyDocument.self, from: wrapped)
        XCTAssertEqual(doc2.items.first?.english, "")
    }

    func testRoundTrip() throws {
        let item = VocabItem(portuguese: "praia", english: "beach", example: "Vamos à praia?", addedAt: fixedDate, box: 2)
        let data = try PapoJSON.encoder().encode(VocabularyDocument(items: [item]))
        let decoded = try PapoJSON.decoder().decode(VocabularyDocument.self, from: data)
        XCTAssertEqual(decoded.items, [item])
    }

    func testLeitnerBoxes() {
        var item = VocabItem(portuguese: "falar", english: "to speak", addedAt: fixedDate)
        XCTAssertTrue(Leitner.isDue(item, now: fixedDate))
        Leitner.review(&item, correct: true, now: fixedDate)
        Leitner.review(&item, correct: true, now: fixedDate)
        Leitner.review(&item, correct: true, now: fixedDate)
        XCTAssertEqual(item.box, 3)
        XCTAssertEqual(item.due, fixedDate.addingTimeInterval(4 * 86_400))
        XCTAssertEqual(item.status, .learning)
        Leitner.review(&item, correct: false, now: fixedDate)
        XCTAssertEqual(item.box, 1)
        Leitner.markKnown(&item, now: fixedDate)
        XCTAssertEqual(item.status, .known)
        XCTAssertFalse(Leitner.isDue(item, now: fixedDate))
    }

    func testDueItemsPutReviewsBeforeNewCards() {
        var reviewed = VocabItem(portuguese: "casa", english: "house", addedAt: fixedDate)
        Leitner.review(&reviewed, correct: false, now: fixedDate)
        let fresh = VocabItem(portuguese: "praia", english: "beach", addedAt: fixedDate)
        let later = fixedDate.addingTimeInterval(3600)
        XCTAssertEqual(Leitner.dueItems([fresh, reviewed], now: later).map(\.portuguese), ["casa", "praia"])
    }

    func testImportParsesCommonSeparators() {
        let pairs = VocabularyImport.parse("""
        saudade = longing
        casa, house
        # a comment
        obrigado - thanks
        beleza: cool
        guarda-chuva\tumbrella
        cafezinho
        """)
        XCTAssertEqual(pairs.map(\.portuguese), ["saudade", "casa", "obrigado", "beleza", "guarda-chuva", "cafezinho"])
        XCTAssertEqual(pairs.map(\.english), ["longing", "house", "thanks", "cool", "umbrella", ""])
    }
}

final class AnnotatorTests: XCTestCase {
    func testHighlightsPhrasesExactFormsAndFamilies() {
        var known = VocabItem(portuguese: "falar", english: "to speak")
        Leitner.markKnown(&known)
        let items = [
            VocabItem(portuguese: "tudo bem", english: "how are you"),
            known,
            VocabItem(portuguese: "praia", english: "beach"),
        ]
        let index = VocabularyIndex(items: items, familyKey: { Lexicon.shared.familyKey($0) })
        let lines = Annotator(index: index).annotate("Oi, tudo bem? Ele falou da praia.")
        XCTAssertEqual(lines.count, 1)
        let units = lines[0]
        XCTAssertEqual(units.map { $0.leading + ($0.word?.text ?? "") + $0.trailing },
                       ["Oi,", "tudo", "bem?", "Ele", "falou", "da", "praia."])
        let byWord = Dictionary(uniqueKeysWithValues: units.compactMap { $0.word }.map { ($0.text, $0) })
        XCTAssertEqual(byWord["Oi"]?.highlight, .plain)
        XCTAssertEqual(byWord["tudo"]?.highlight, .learning)
        XCTAssertEqual(byWord["bem"]?.lookup, "tudo bem")
        XCTAssertEqual(byWord["falou"]?.highlight, .known)
        XCTAssertEqual(byWord["falou"]?.isFamilyMatch, true)
        XCTAssertEqual(byWord["praia"]?.highlight, .learning)
        XCTAssertEqual(byWord["praia"]?.isFamilyMatch, false)
    }

    func testLayoutKeepsLinesAndStandalonePunctuation() {
        let lines = Annotator(index: .empty).annotate("Oi!\n— (sério) 😂")
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines[1].map { $0.leading + ($0.word?.text ?? "") + $0.trailing }, ["—", "(sério)", "😂"])
        XCTAssertNil(lines[1][0].word)
    }
}

final class FrequencyAndProgressTests: XCTestCase {
    func testWordFrequencyGroupsFormsAndSkipsNoise() {
        let counts = WordFrequency.count(
            messages: ["Vou falar com ela amanhã", "Ela falou que vai amanhã", "kkkk amanhã"],
            familyKey: Lexicon.shared.familyKey,
            hideCommonWords: true
        )
        XCTAssertEqual(counts.first?.display, "amanhã")
        XCTAssertEqual(counts.first?.count, 3)
        XCTAssertEqual(Set(counts.first { $0.forms.contains("falou") }?.forms ?? []), ["falar", "falou"])
        XCTAssertEqual(Set(counts.first { $0.forms.contains("vou") }?.forms ?? []), ["vou", "vai"])
        XCTAssertFalse(counts.contains { $0.display == "kkkk" || $0.display == "com" })
        XCTAssertTrue(WordFrequency.isLaughter("hahaha"))
        XCTAssertTrue(WordFrequency.isLaughter("aushuashuas"))
        XCTAssertFalse(WordFrequency.isLaughter("ausente"))
    }

    func testLevels() {
        var progress = GameProgress()
        XCTAssertEqual(progress.level, 1)
        progress.xp = 100
        XCTAssertEqual(progress.level, 2)
        progress.xp = 249
        XCTAssertEqual(progress.level, 2)
        XCTAssertEqual(progress.levelProgress.current, 149)
        XCTAssertEqual(progress.levelProgress.needed, 150)
        progress.xp = 250
        XCTAssertEqual(progress.level, 3)
    }

    func testStreaks() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let day1 = Date(timeIntervalSince1970: 1_700_000_000)
        let day = { (n: Int) in day1.addingTimeInterval(Double(n) * 86_400) }

        var progress = GameProgress()
        progress.award(10, now: day1, calendar: calendar)
        progress.award(15, now: day1, calendar: calendar)
        XCTAssertEqual(progress.streak, 1)
        XCTAssertEqual(progress.xpToday(now: day1, calendar: calendar), 25)
        progress.award(5, now: day(1), calendar: calendar)
        XCTAssertEqual(progress.streak, 2)
        XCTAssertEqual(progress.currentStreak(now: day(2), calendar: calendar), 2)
        XCTAssertEqual(progress.currentStreak(now: day(3), calendar: calendar), 0)
        progress.award(5, now: day(3), calendar: calendar)
        XCTAssertEqual(progress.streak, 1)
        XCTAssertEqual(progress.bestStreak, 2)
        XCTAssertEqual(progress.xp, 35)
    }

    func testProgressDecodesWithMissingKeys() throws {
        let progress = try PapoJSON.decoder().decode(GameProgress.self, from: Data("{}".utf8))
        XCTAssertEqual(progress.dailyGoal, 50)
        XCTAssertEqual(progress.xp, 0)
    }

    func testComboAndReplyXP() {
        XCTAssertEqual(XP.comboMultiplier(0), 1)
        XCTAssertEqual(XP.comboMultiplier(3), 2)
        XCTAssertEqual(XP.comboMultiplier(30), 4)
        XCTAssertEqual(XP.reply(kept: 2, changed: 1, allPortuguese: false), 5 + 10 + 2)
    }
}
