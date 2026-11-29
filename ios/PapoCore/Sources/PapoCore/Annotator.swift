import Foundation

public enum Highlight: String, Hashable, Sendable {
    /// Not in the vocabulary.
    case plain
    /// In the vocabulary and mastered.
    case known
    /// In the vocabulary, still being learned.
    case learning
}

public struct AnnotatedWord: Hashable, Sendable {
    public let text: String
    public let highlight: Highlight
    /// true when only the word family matched ("falou" vs vocabulary "falar").
    public let isFamilyMatch: Bool
    public let itemID: UUID?
    /// What to look up when tapped: the whole phrase for phrase matches, else the word.
    public let lookup: String
}

/// A word plus the punctuation glued to it ("(oi", "bem?"), or standalone punctuation/emoji.
public struct DisplayUnit: Identifiable, Hashable, Sendable {
    public let id: Int
    public var leading: String
    public var word: AnnotatedWord?
    public var trailing: String
}

/// Marks which words of a text are in the vocabulary, phrases first ("tudo bem"),
/// then exact forms, then word families.
public struct Annotator: Sendable {
    public let index: VocabularyIndex

    public init(index: VocabularyIndex) {
        self.index = index
    }

    /// Lines of display units, ready to lay out.
    public func annotate(_ text: String) -> [[DisplayUnit]] {
        let tokens = Tokenizer.tokenize(text)
        let words = annotateWords(tokens)
        return Self.layoutUnits(tokens: tokens, words: words)
    }

    /// One annotation per word token, in order.
    public func annotateWords(_ tokens: [Token]) -> [AnnotatedWord] {
        let wordPositions = tokens.indices.filter { tokens[$0].isWord }
        var result: [AnnotatedWord?] = Array(repeating: nil, count: wordPositions.count)

        var i = 0
        while i < wordPositions.count {
            var matched = false
            let longest = min(index.maxPhraseWords, wordPositions.count - i)
            if longest >= 2 {
                for length in stride(from: longest, through: 2, by: -1) {
                    let first = wordPositions[i], last = wordPositions[i + length - 1]
                    guard Self.isContiguous(tokens[first...last]) else { continue }
                    let phrase = tokens[first...last].map(\.text).joined()
                    guard let item = index.match(phrase: phrase) else { continue }
                    for offset in 0..<length {
                        result[i + offset] = AnnotatedWord(
                            text: tokens[wordPositions[i + offset]].text,
                            highlight: Self.highlight(for: item),
                            isFamilyMatch: false,
                            itemID: item.id,
                            lookup: phrase
                        )
                    }
                    i += length
                    matched = true
                    break
                }
            }
            if matched { continue }

            let text = tokens[wordPositions[i]].text
            if let match = index.match(word: text) {
                result[i] = AnnotatedWord(
                    text: text,
                    highlight: Self.highlight(for: match.item),
                    isFamilyMatch: !match.isExactForm,
                    itemID: match.item.id,
                    lookup: text
                )
            } else {
                result[i] = AnnotatedWord(text: text, highlight: .plain, isFamilyMatch: false, itemID: nil, lookup: text)
            }
            i += 1
        }
        return result.compactMap { $0 }
    }

    static func highlight(for item: VocabItem) -> Highlight {
        item.status == .known ? .known : .learning
    }

    /// Words separated only by spaces (no punctuation or line breaks) can form a phrase.
    static func isContiguous(_ tokens: ArraySlice<Token>) -> Bool {
        tokens.allSatisfy { token in
            token.isWord || token.text.allSatisfy { $0 == " " }
        }
    }

    /// Groups tokens into display units, glueing punctuation to the adjacent word and
    /// splitting lines at newlines.
    public static func layoutUnits(tokens: [Token], words: [AnnotatedWord]) -> [[DisplayUnit]] {
        var lines: [[DisplayUnit]] = [[]]
        var current: DisplayUnit?
        var pendingLeading = ""
        var nextID = 0
        var wordIterator = words.makeIterator()

        func closeUnit() {
            if let unit = current {
                lines[lines.count - 1].append(unit)
                current = nil
            }
        }
        func flushLeading() {
            guard !pendingLeading.isEmpty else { return }
            lines[lines.count - 1].append(DisplayUnit(id: nextID, leading: pendingLeading, word: nil, trailing: ""))
            nextID += 1
            pendingLeading = ""
        }

        for token in tokens {
            if token.isWord {
                closeUnit()
                let word = wordIterator.next()
                current = DisplayUnit(id: nextID, leading: pendingLeading, word: word, trailing: "")
                nextID += 1
                pendingLeading = ""
                continue
            }
            for char in token.text {
                if char.isNewline {
                    closeUnit()
                    flushLeading()
                    lines.append([])
                } else if char.isWhitespace {
                    closeUnit()
                    flushLeading()
                } else if current != nil {
                    current?.trailing.append(char)
                } else {
                    pendingLeading.append(char)
                }
            }
        }
        closeUnit()
        flushLeading()
        return lines
    }
}
