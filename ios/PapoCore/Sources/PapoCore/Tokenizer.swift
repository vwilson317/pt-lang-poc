import Foundation

public struct Token: Hashable, Sendable {
    public enum Kind: Hashable, Sendable { case word, other }

    public let text: String
    public let kind: Kind

    public init(text: String, kind: Kind) {
        self.text = text
        self.kind = kind
    }

    public var isWord: Bool { kind == .word }
}

/// Splits text into words and the punctuation/whitespace between them, losslessly:
/// joining every token's text gives back the input. Apostrophes and hyphens inside a
/// word stay part of it ("d'água", "guarda-chuva").
public enum Tokenizer {
    public static func tokenize(_ text: String) -> [Token] {
        let chars = Array(text)
        var tokens: [Token] = []
        var current = ""
        var currentIsWord = false

        for index in chars.indices {
            let char = chars[index]
            let isJoiner = joiners.contains(char)
                && index > chars.startIndex && index + 1 < chars.endIndex
                && isWordCharacter(chars[index - 1]) && isWordCharacter(chars[index + 1])
            let wordish = isWordCharacter(char) || isJoiner
            if wordish != currentIsWord, !current.isEmpty {
                tokens.append(Token(text: current, kind: currentIsWord ? .word : .other))
                current = ""
            }
            currentIsWord = wordish
            current.append(char)
        }
        if !current.isEmpty {
            tokens.append(Token(text: current, kind: currentIsWord ? .word : .other))
        }
        return tokens
    }

    /// Only the word tokens.
    public static func words(in text: String) -> [String] {
        tokenize(text).filter(\.isWord).map(\.text)
    }

    static func isWordCharacter(_ char: Character) -> Bool {
        char.isLetter || char.isNumber
    }

    static let joiners: Set<Character> = ["'", "’", "-"]
}
