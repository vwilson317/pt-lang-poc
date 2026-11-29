import Foundation

public struct WordCount: Identifiable, Hashable, Sendable {
    public var id: String { key }
    /// Word-family key (see Lexicon.familyKey).
    public let key: String
    /// The most frequent spelling in the chat.
    public let display: String
    public let count: Int
    /// Every spelling seen, most frequent first.
    public let forms: [String]
    /// First message the word appeared in.
    public let example: String
}

/// Counts the words in a conversation, grouping forms of the same word
/// ("falou", "falando", "falar") under one entry.
public enum WordFrequency {
    public static func count(
        messages: [String],
        familyKey: (String) -> String,
        hideCommonWords: Bool
    ) -> [WordCount] {
        struct Bucket {
            var count = 0
            var forms: [String: Int] = [:]
            var example: String
            var firstSeen: Int
        }
        var buckets: [String: Bucket] = [:]
        var order = 0

        for message in messages {
            for word in Tokenizer.words(in: message) {
                let lower = word.lowercased()
                let folded = TextNormalizer.fold(lower)
                guard folded.count > 1, lower.contains(where: \.isLetter), !isLaughter(folded) else { continue }
                if hideCommonWords && commonWords.contains(folded) { continue }
                let key = familyKey(lower)
                var bucket = buckets[key] ?? Bucket(example: message, firstSeen: order)
                bucket.count += 1
                bucket.forms[lower, default: 0] += 1
                buckets[key] = bucket
                order += 1
            }
        }

        return buckets.map { key, bucket in
            let forms = bucket.forms.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
            return WordCount(key: key, display: forms.first ?? key, count: bucket.count, forms: forms, example: bucket.example)
        }
        .sorted { $0.count != $1.count ? $0.count > $1.count : $0.display < $1.display }
    }

    /// kkkk, hahaha, rsrs, hehe, aushuashuas...
    public static func isLaughter(_ folded: String) -> Bool {
        folded.range(of: #"^(k{2,}|(ha){2,}h?|(he){2,}|(hi){2,}|(rs){2,}|[ahsu]{6,})$"#, options: .regularExpression) != nil
    }

    /// Function words almost everyone learns first; hidden by default in "top words".
    public static let commonWords: Set<String> = [
        "de", "a", "o", "que", "e", "do", "da", "em", "um", "para", "pra", "pro", "com", "nao", "uma", "os", "no",
        "se", "na", "por", "mais", "as", "dos", "como", "mas", "ao", "ele", "das", "seu", "sua", "ou",
        "quando", "nos", "ja", "eu", "tambem", "so", "pelo", "pela", "ate", "isso", "ela", "entre", "depois",
        "sem", "mesmo", "aos", "seus", "quem", "nas", "me", "esse", "eles", "voce", "essa", "num", "nem",
        "suas", "meu", "minha", "numa", "pelos", "elas", "qual", "lhe", "deles", "essas", "esses", "pelas",
        "este", "dele", "tu", "te", "voces", "vc", "vcs", "meus", "minhas", "teu", "tua", "nosso", "nossa",
        "dela", "esta", "isto", "aquilo", "aquele", "aquela", "ai", "la", "aqui", "tb", "tbm", "q",
    ]
}
