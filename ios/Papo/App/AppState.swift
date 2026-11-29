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

        if Self.isDemo {
            if saved.isEmpty { setChat(Self.sampleChat) }
            switch UserDefaults.standard.string(forKey: "PapoTab") {
            case "reply":
                tab = .reply
                replyContext = messages.first { $0.sender == "Ana" && $0.text.contains("praia") }?.text
            case "play": tab = .play
            case "words": tab = .words
            default: tab = .chat
            }
        }
    }

    /// Screenshot / smoke-test mode: launch with `-PapoDemo YES [-PapoTab chat|reply|play|words]`.
    /// Seeds a sample chat and a few words; never active in normal use.
    static var isDemo: Bool { UserDefaults.standard.bool(forKey: "PapoDemo") }

    static let sampleChat = """
    [29/11/2026, 18:02:11] Ana: Oi! Tudo bem? 😊
    [29/11/2026, 18:02:40] Ana: Vamos à praia amanhã de manhã? Tá fazendo um calor absurdo
    [29/11/2026, 18:05:02] Eu: Oi Ana! Tudo ótimo. Vamos sim!
    [29/11/2026, 18:05:30] Ana: Beleza! A gente se encontra no quiosque perto do posto 9 às 10h
    [29/11/2026, 18:06:12] Ana: Leva protetor solar e a canga, tá? Depois podemos almoçar juntos
    [29/11/2026, 18:07:45] Ana: Ah, e o Pedro falou que vai com a gente kkkk
    """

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
