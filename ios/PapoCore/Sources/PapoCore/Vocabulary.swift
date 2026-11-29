import Foundation

public enum VocabStatus: String, Codable, CaseIterable, Sendable {
    /// In the deck, never reviewed.
    case new
    /// Being reviewed (Leitner boxes 1–3).
    case learning
    /// Box 4+ or marked as known.
    case known
}

/// One flashcard / known word. Stored in Documents/vocabulary.json, which is meant to be
/// human-editable: every field except `portuguese` is optional when decoding, so
/// `{"portuguese": "saudade", "english": "longing"}` is a valid item.
public struct VocabItem: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var portuguese: String
    public var english: String
    public var notes: String?
    /// The chat message the word came from.
    public var example: String?
    public var addedAt: Date
    /// Leitner box: 0 = new, 1...Leitner.maxBox.
    public var box: Int
    public var due: Date
    public var lastReviewed: Date?
    public var timesSeen: Int
    public var timesCorrect: Int

    public init(
        id: UUID = UUID(),
        portuguese: String,
        english: String,
        notes: String? = nil,
        example: String? = nil,
        addedAt: Date = Date(),
        box: Int = 0,
        due: Date? = nil,
        lastReviewed: Date? = nil,
        timesSeen: Int = 0,
        timesCorrect: Int = 0
    ) {
        self.id = id
        self.portuguese = portuguese
        self.english = english
        self.notes = notes
        self.example = example
        self.addedAt = addedAt
        self.box = box
        self.due = due ?? addedAt
        self.lastReviewed = lastReviewed
        self.timesSeen = timesSeen
        self.timesCorrect = timesCorrect
    }

    public var status: VocabStatus {
        if box >= Leitner.knownBox { return .known }
        if box == 0 && timesSeen == 0 { return .new }
        return .learning
    }

    enum CodingKeys: String, CodingKey {
        case id, portuguese, english, notes, example, addedAt, box, due, lastReviewed, timesSeen, timesCorrect
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let added = (try? c.decodeIfPresent(Date.self, forKey: .addedAt)) ?? Date()
        self.init(
            id: (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID(),
            portuguese: try c.decode(String.self, forKey: .portuguese),
            english: (try? c.decodeIfPresent(String.self, forKey: .english)) ?? "",
            notes: try? c.decodeIfPresent(String.self, forKey: .notes),
            example: try? c.decodeIfPresent(String.self, forKey: .example),
            addedAt: added,
            box: (try? c.decodeIfPresent(Int.self, forKey: .box)) ?? 0,
            due: try? c.decodeIfPresent(Date.self, forKey: .due),
            lastReviewed: try? c.decodeIfPresent(Date.self, forKey: .lastReviewed),
            timesSeen: (try? c.decodeIfPresent(Int.self, forKey: .timesSeen)) ?? 0,
            timesCorrect: (try? c.decodeIfPresent(Int.self, forKey: .timesCorrect)) ?? 0
        )
    }
}

/// The on-disk vocabulary document.
public struct VocabularyDocument: Codable, Sendable {
    public var version: Int
    public var items: [VocabItem]

    public init(version: Int = 1, items: [VocabItem] = []) {
        self.version = version
        self.items = items
    }

    enum CodingKeys: String, CodingKey { case version, items }

    public init(from decoder: Decoder) throws {
        // Accept either {"version":1,"items":[...]} or a bare array of items.
        if let items = try? decoder.singleValueContainer().decode([VocabItem].self) {
            self.init(items: items)
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            version: (try? c.decodeIfPresent(Int.self, forKey: .version)) ?? 1,
            items: try c.decodeIfPresent([VocabItem].self, forKey: .items) ?? []
        )
    }
}

public enum PapoJSON {
    public static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    public static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

// MARK: - Matching words against the vocabulary

public struct VocabMatch: Hashable, Sendable {
    public let item: VocabItem
    /// false when only the word family matched (e.g. vocabulary has "falar", text says "falou").
    public let isExactForm: Bool
}

public struct VocabularyIndex: Sendable {
    private var exact: [String: VocabItem] = [:]
    private var family: [String: VocabItem] = [:]
    private var phrases: [String: VocabItem] = [:]
    public private(set) var maxPhraseWords = 1
    private let familyKey: @Sendable (String) -> String

    public init(items: [VocabItem], familyKey: @escaping @Sendable (String) -> String) {
        self.familyKey = familyKey
        for item in items {
            let folded = TextNormalizer.foldPhrase(item.portuguese)
            guard !folded.isEmpty else { continue }
            let wordCount = folded.split(separator: " ").count
            if wordCount > 1 {
                phrases[folded] = phrases[folded] ?? item
                maxPhraseWords = max(maxPhraseWords, min(wordCount, 6))
            } else {
                exact[folded] = exact[folded] ?? item
                let key = familyKey(folded)
                // Prefer the better-known item when two forms share a family.
                if let existing = family[key], existing.box >= item.box { continue }
                family[key] = item
            }
        }
    }

    public static let empty = VocabularyIndex(items: [], familyKey: { $0 })

    public func match(word: String) -> VocabMatch? {
        let folded = TextNormalizer.fold(word)
        guard !folded.isEmpty else { return nil }
        if let item = exact[folded] { return VocabMatch(item: item, isExactForm: true) }
        if let item = family[familyKey(folded)] { return VocabMatch(item: item, isExactForm: false) }
        return nil
    }

    public func match(phrase: String) -> VocabItem? {
        phrases[TextNormalizer.foldPhrase(phrase)]
    }

    public func contains(_ portuguese: String) -> Bool {
        let folded = TextNormalizer.foldPhrase(portuguese)
        return exact[folded] != nil || phrases[folded] != nil
    }
}

// MARK: - Spaced repetition

/// Classic Leitner boxes. Right answer → next box (longer wait); wrong → back to box 1.
public enum Leitner {
    public static let maxBox = 5
    public static let knownBox = 4
    /// Days to wait after landing in each box.
    public static let intervals: [Int: Double] = [0: 0, 1: 1, 2: 2, 3: 4, 4: 8, 5: 16]

    public static func review(_ item: inout VocabItem, correct: Bool, now: Date = Date()) {
        item.timesSeen += 1
        item.lastReviewed = now
        if correct {
            item.timesCorrect += 1
            item.box = min(max(item.box, 0) + 1, maxBox)
            item.due = now.addingTimeInterval((intervals[item.box] ?? 1) * 86_400)
        } else {
            item.box = 1
            item.due = now.addingTimeInterval(10 * 60)
        }
    }

    public static func markKnown(_ item: inout VocabItem, now: Date = Date()) {
        item.box = maxBox
        item.lastReviewed = now
        item.due = now.addingTimeInterval((intervals[maxBox] ?? 16) * 86_400)
    }

    public static func resetToLearning(_ item: inout VocabItem, now: Date = Date()) {
        item.box = 1
        item.due = now
    }

    public static func isDue(_ item: VocabItem, now: Date = Date()) -> Bool {
        item.due <= now
    }

    /// Due cards, most overdue first; brand-new cards after reviews.
    public static func dueItems(_ items: [VocabItem], now: Date = Date(), limit: Int = 20) -> [VocabItem] {
        let due = items.filter { isDue($0, now: now) }
        let reviews = due.filter { $0.status != .new }.sorted { $0.due < $1.due }
        let fresh = due.filter { $0.status == .new }.sorted { $0.addedAt < $1.addedAt }
        return Array((reviews + fresh).prefix(limit))
    }
}

// MARK: - Importing word lists

public enum VocabularyImport {
    /// Parses lines such as `saudade = longing`, `casa, house`, `obrigado - thanks`,
    /// `beleza: cool` or tab-separated pairs. Lines without a separator are kept with an
    /// empty meaning. `#` starts a comment.
    public static func parse(_ text: String) -> [(portuguese: String, english: String)] {
        var pairs: [(String, String)] = []
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            var parts: [String] = [line]
            for separator in ["\t", " = ", "=", " - ", " – ", " — ", ": ", ";", ","] {
                if let range = line.range(of: separator) {
                    parts = [String(line[..<range.lowerBound]), String(line[range.upperBound...])]
                    break
                }
            }
            let portuguese = parts[0].trimmingCharacters(in: .whitespaces)
            let english = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
            if !portuguese.isEmpty { pairs.append((portuguese, english)) }
        }
        return pairs
    }
}
