import Foundation
import Observation
import PapoCore

/// Navigation + the conversation currently pasted in. The last conversation is kept in
/// Documents/conversation.txt so it survives relaunches.
@MainActor
@Observable
final class AppState {
    enum Tab: Hashable {
        case chat, reply, play, words
    }

    var tab: Tab = .chat
    /// The message the user chose to reply to (shown above the reply box).
    var replyContext: String?
    var importError: String?
    private(set) var chatText = ""
    private(set) var messages: [ChatMessage] = []

    static let conversationFile = "conversation.txt"

    init() {
        let saved = FileStore.readText(Self.conversationFile) ?? ""
        chatText = saved
        messages = WhatsAppParser.parse(saved)
    }

    func setChat(_ text: String) {
        chatText = text
        messages = WhatsAppParser.parse(text)
        FileStore.writeText(text, to: Self.conversationFile)
    }

    func clearChat() {
        setChat("")
    }

    func importChat(from url: URL) {
        do {
            setChat(try ChatImporter.readChat(from: url))
            importError = messages.isEmpty ? "No messages found in that file." : nil
            tab = .chat
        } catch {
            importError = error.localizedDescription
        }
    }

    func reply(to message: String) {
        replyContext = message
        tab = .reply
    }

    var senders: [(name: String, count: Int)] {
        WhatsAppParser.senders(in: messages)
    }

    /// Messages count as "mine" when the sender matches the name set in Settings
    /// (or a generic self label like "Eu" / "You").
    static func isMine(_ message: ChatMessage, myName: String) -> Bool {
        guard let sender = message.sender?.trimmingCharacters(in: .whitespaces) else { return false }
        let name = myName.trimmingCharacters(in: .whitespaces)
        if !name.isEmpty, sender.localizedCaseInsensitiveCompare(name) == .orderedSame { return true }
        return ["eu", "me", "you", "você", "voce"].contains(sender.lowercased())
    }
}
