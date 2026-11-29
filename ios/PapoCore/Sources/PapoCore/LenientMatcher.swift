import Foundation

/// How close a typed answer is to the expected one. Everything except `.wrong`
/// counts as correct: grammar, conjugation and accents are not enforced.
public enum MatchQuality: Int, Comparable, Sendable {
    case wrong = 0
    case otherForm      // same word family (different conjugation, gender, plural)
    case typo           // a letter or two off
    case accents        // identical except accents
    case exact

    public var isAccepted: Bool { self != .wrong }

    public static func < (lhs: MatchQuality, rhs: MatchQuality) -> Bool { lhs.rawValue < rhs.rawValue }
}

public enum LenientMatcher {
    /// `expected` may hold alternatives ("house / home", "to speak, to talk").
    public static func grade(answer: String, expected: String) -> MatchQuality {
        let options = TextNormalizer.alternatives(expected)
        let candidates = options.isEmpty ? [expected] : options
        return candidates.map { gradeSingle(answer: answer, expected: $0) }.max() ?? .wrong
    }

    static func gradeSingle(answer: String, expected: String) -> MatchQuality {
        let typed = significantWords(answer)
        let target = significantWords(expected)
        guard !typed.isEmpty, !target.isEmpty else { return .wrong }

        if typed == target { return .exact }

        let typedFolded = typed.map(TextNormalizer.fold)
        let targetFolded = target.map(TextNormalizer.fold)
        if typedFolded == targetFolded { return .accents }

        let joinedTyped = typedFolded.joined(separator: " ")
        let joinedTarget = targetFolded.joined(separator: " ")
        if editDistance(joinedTyped, joinedTarget) <= allowedTypos(for: joinedTarget) { return .typo }

        if typedFolded.count == targetFolded.count,
           zip(typedFolded, targetFolded).allSatisfy({ PortugueseStemmer.stem($0) == PortugueseStemmer.stem($1) }) {
            return .otherForm
        }
        return .wrong
    }

    /// Lowercased words without leading articles, subject pronouns or "to".
    static func significantWords(_ text: String) -> [String] {
        var words = Tokenizer.words(in: text.lowercased())
        while words.count > 1, let first = words.first, skippableLeadingWords.contains(TextNormalizer.fold(first)) {
            words.removeFirst()
        }
        return words
    }

    static func allowedTypos(for word: String) -> Int {
        switch word.count {
        case ..<4: return 0
        case 4...7: return 1
        default: return 2
        }
    }

    public static func editDistance(_ lhs: String, _ rhs: String) -> Int {
        let a = Array(lhs), b = Array(rhs)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var previous = Array(0...b.count)
        var current = [Int](repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            current[0] = i
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
            }
            swap(&previous, &current)
        }
        return previous[b.count]
    }

    static let skippableLeadingWords: Set<String> = [
        // Portuguese articles + subject pronouns
        "o", "a", "os", "as", "um", "uma", "uns", "umas",
        "eu", "ele", "ela", "nos", "eles", "elas", "voce", "voces", "tu", "que",
        // English
        "the", "an", "to", "i", "he", "she", "it", "we", "they", "you",
    ]
}
