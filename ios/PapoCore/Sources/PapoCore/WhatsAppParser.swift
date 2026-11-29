import Foundation

public struct ChatMessage: Identifiable, Hashable, Sendable {
    public let id: Int
    /// nil when the pasted text had no "Name:" header (e.g. a single copied message).
    public var sender: String?
    public var text: String

    public init(id: Int, sender: String?, text: String) {
        self.id = id
        self.sender = sender
        self.text = text
    }
}

/// Understands the formats WhatsApp produces:
///  - iOS export / multi-message copy: `[29/11/2026, 14:32:10] Maria: Oi`  or  `[14:32, 29/11/2026] Maria: Oi`
///  - Android export:                  `29/11/2026 14:32 - Maria: Oi`  or  `11/29/26, 2:32 PM - Maria: Oi`
///  - Plain pasted text with no headers: every non-empty line becomes a message.
/// Media placeholders, deleted messages and system notices are dropped.
public enum WhatsAppParser {
    public static func parse(_ raw: String) -> [ChatMessage] {
        let lines = clean(raw).components(separatedBy: "\n")
        let hasHeaders = lines.contains { header(in: $0) != nil }

        var drafts: [(sender: String?, text: String)] = []
        for line in lines {
            if hasHeaders {
                if let parsed = header(in: line) {
                    if let sender = parsed.sender {
                        drafts.append((sender, parsed.text))
                    } else {
                        // System line ("Messages are end-to-end encrypted"): ends the previous message.
                        drafts.append((nil, ""))
                    }
                } else if let last = drafts.indices.last {
                    drafts[last].text += "\n" + line
                } else {
                    drafts.append((nil, line))
                }
            } else {
                drafts.append((nil, line))
            }
        }

        var messages: [ChatMessage] = []
        for draft in drafts {
            let text = tidy(draft.text)
            guard !text.isEmpty, !isNoise(text) else { continue }
            messages.append(ChatMessage(id: messages.count, sender: draft.sender, text: text))
        }
        return messages
    }

    /// Senders ordered by how many messages they wrote.
    public static func senders(in messages: [ChatMessage]) -> [(name: String, count: Int)] {
        var counts: [String: Int] = [:]
        for message in messages {
            if let sender = message.sender { counts[sender, default: 0] += 1 }
        }
        return counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .map { (name: $0.key, count: $0.value) }
    }

    // MARK: - Line parsing

    static func header(in line: String) -> (sender: String?, text: String)? {
        let range = NSRange(line.startIndex..., in: line)
        for regex in [bracketHeader, dashHeader] {
            guard let match = regex.firstMatch(in: line, range: range) else { continue }
            let sender = Range(match.range(at: 1), in: line).map { String(line[$0]) }
            let text = Range(match.range(at: 2), in: line).map { String(line[$0]) } ?? ""
            return (sender?.trimmingCharacters(in: .whitespaces), text)
        }
        if let match = dashSystemLine.firstMatch(in: line, range: range), match.range.location != NSNotFound {
            return (nil, "")
        }
        return nil
    }

    // `[date, time] Name: text`  (the bracket must contain a digit and a colon-separated time)
    static let bracketHeader = try! NSRegularExpression(
        pattern: #"^\[[^\]]*\d{1,2}:\d{2}[^\]]*\]\s*([^:\[\]]{1,60}?):\s?(.*)$"#
    )
    // `date[,] time[ AM] - Name: text`
    static let dashHeader = try! NSRegularExpression(
        pattern: #"^\d{1,4}[./-]\d{1,2}[./-]\d{1,4},?\s+\d{1,2}:\d{2}(?::\d{2})?(?:\s?[AaPp]\.?\s?[Mm]\.?)?\s+-\s+([^:]{1,60}?):\s?(.*)$"#
    )
    // `date time - Some system notice` (no "Name:")
    static let dashSystemLine = try! NSRegularExpression(
        pattern: #"^\d{1,4}[./-]\d{1,2}[./-]\d{1,4},?\s+\d{1,2}:\d{2}(?::\d{2})?(?:\s?[AaPp]\.?\s?[Mm]\.?)?\s+-\s+[^:]+$"#
    )

    // MARK: - Cleanup

    static func clean(_ raw: String) -> String {
        var text = raw.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        // Invisible direction marks WhatsApp sprinkles around names and attachments.
        for mark in ["\u{200E}", "\u{200F}", "\u{202A}", "\u{202B}", "\u{202C}", "\u{202D}", "\u{202E}",
                     "\u{2066}", "\u{2067}", "\u{2068}", "\u{2069}", "\u{FEFF}"] {
            text = text.replacingOccurrences(of: mark, with: "")
        }
        // Narrow/no-break spaces (e.g. before "PM").
        for space in ["\u{202F}", "\u{00A0}"] {
            text = text.replacingOccurrences(of: space, with: " ")
        }
        return text
    }

    static func tidy(_ text: String) -> String {
        var result = text
        for pattern in [editedMarker, urlPattern] {
            result = result.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
        }
        return result
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    static func isNoise(_ text: String) -> Bool {
        let lowered = text.lowercased()
        if lowered == "null" { return true }
        if noisePhrases.contains(where: { lowered.contains($0) }) { return true }
        if lowered.range(of: #"^<[^>]+>$"#, options: .regularExpression) != nil { return true }
        // Nothing to learn from messages without letters (emoji-only, numbers).
        return !text.contains { $0.isLetter }
    }

    static let editedMarker = #"<\s*(this message was edited|esta mensagem foi editada|mensagem editada)\s*>"#
    static let urlPattern = #"(https?://\S+|www\.\S+)"#
    static let noisePhrases = [
        "<media omitted>", "<mídia oculta>", "<arquivo de mídia oculto>", "<anexado:", "<attached:",
        "image omitted", "video omitted", "audio omitted", "sticker omitted", "gif omitted", "document omitted",
        "imagem ocultada", "vídeo omitido", "áudio ocultado", "figurinha omitida", "documento omitido",
        "this message was deleted", "you deleted this message", "mensagem apagada", "esta mensagem foi apagada",
        "você apagou esta mensagem",
        "messages and calls are end-to-end encrypted", "as mensagens e as chamadas são protegidas",
        "missed voice call", "missed video call", "chamada de voz perdida", "chamada de vídeo perdida",
    ]
}
