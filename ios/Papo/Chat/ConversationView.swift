import PapoCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Paste (or import) a WhatsApp conversation; every word you know lights up, every other
/// word is one tap away from becoming a flashcard.
struct ConversationView: View {
    @Environment(AppState.self) private var app
    @Environment(VocabularyStore.self) private var vocabulary
    @Environment(Translator.self) private var translator
    @AppStorage("myName") private var myName = ""

    @State private var draft = ""
    @State private var selection: WordSelection?
    @State private var showTopWords = false
    @State private var showImporter = false
    @State private var translations: [Int: String] = [:]
    @State private var translating: Set<Int> = []

    var body: some View {
        NavigationStack {
            Group {
                if app.messages.isEmpty {
                    pasteScreen
                } else {
                    chatScreen
                }
            }
            .navigationTitle(app.messages.isEmpty ? "New chat" : "Chat")
            .toolbar {
                if !app.messages.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            draft = ""
                            translations = [:]
                            app.clearChat()
                        } label: {
                            Label("New chat", systemImage: "square.and.pencil")
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showTopWords = true
                        } label: {
                            Label("Top words", systemImage: "chart.bar.doc.horizontal")
                        }
                    }
                }
            }
            .sheet(item: $selection) { selection in
                WordDetailSheet(selection: selection)
            }
            .sheet(isPresented: $showTopWords) {
                TopWordsView()
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.plainText, .text, .zip]) { result in
                if case .success(let url) = result {
                    app.importChat(from: url)
                }
            }
            .alert("Couldn't import", isPresented: importErrorShown) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(app.importError ?? "")
            }
        }
    }

    private var importErrorShown: Binding<Bool> {
        Binding(
            get: { app.importError != nil },
            set: { if !$0 { app.importError = nil } }
        )
    }

    // MARK: - Paste

    private var pasteScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Paste a conversation and see which words you already know.")
                    .font(.title3.weight(.semibold))
                Text("In WhatsApp: long-press a message › Select more › Copy. Or Export chat › Without media and share it to Papo.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                ZStack(alignment: .topLeading) {
                    TextEditor(text: $draft)
                        .frame(minHeight: 200)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                    if draft.isEmpty {
                        Text("Oi! Tudo bem? Vamos à praia amanhã?")
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 16)
                            .allowsHitTesting(false)
                    }
                }

                HStack(spacing: 10) {
                    PasteButton(payloadType: String.self) { strings in
                        let text = strings.joined(separator: "\n")
                        Task { @MainActor in
                            draft = text
                        }
                    }
                    .buttonBorderShape(.capsule)
                    Button {
                        showImporter = true
                    } label: {
                        Label("Import file", systemImage: "doc")
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    Spacer()
                }

                Button {
                    app.setChat(draft)
                } label: {
                    Label("Find my words", systemImage: "sparkles")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button("Try a sample conversation") {
                    draft = Self.sample
                }
                .font(.footnote)

                HighlightLegend()
                    .padding(.top, 8)
            }
            .padding()
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: - Chat

    private var chatScreen: some View {
        let annotator = Annotator(index: vocabulary.index)
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                ChatSummaryCard(messages: app.messages, index: vocabulary.index) {
                    showTopWords = true
                }
                ForEach(app.messages) { message in
                    MessageRow(
                        message: message,
                        isMine: AppState.isMine(message, myName: myName),
                        lines: annotator.annotate(message.text),
                        translation: translations[message.id],
                        isTranslating: translating.contains(message.id),
                        onTapWord: { word in
                            selection = WordSelection(text: word.lookup, example: message.text)
                        },
                        onTranslate: { toggleTranslation(message) },
                        onReply: { app.reply(to: message.text) }
                    )
                }
            }
            .padding()
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private func toggleTranslation(_ message: ChatMessage) {
        if translations[message.id] != nil {
            translations[message.id] = nil
            return
        }
        translating.insert(message.id)
        Task {
            let english: String
            if let translated = await translator.translate(message.text, .toEnglish) {
                english = translated
            } else {
                english = RoughTranslator.portugueseToEnglish(message.text, lexicon: vocabulary.lexicon) + "  (rough, offline dictionary)"
            }
            translations[message.id] = english
            translating.remove(message.id)
        }
    }

    static let sample = """
    [29/11/2026, 18:02:11] Ana: Oi! Tudo bem? 😊
    [29/11/2026, 18:02:40] Ana: Vamos à praia amanhã de manhã? Tá fazendo um calor absurdo
    [29/11/2026, 18:05:02] Eu: Oi Ana! Tudo ótimo. Vamos sim!
    [29/11/2026, 18:05:30] Ana: Beleza! A gente se encontra no quiosque perto do posto 9 às 10h
    [29/11/2026, 18:06:12] Ana: Leva protetor solar e a canga, tá? Depois podemos almoçar juntos
    [29/11/2026, 18:07:45] Ana: Ah, e o Pedro falou que vai com a gente kkkk
    """
}

private struct MessageRow: View {
    let message: ChatMessage
    let isMine: Bool
    let lines: [[DisplayUnit]]
    let translation: String?
    let isTranslating: Bool
    let onTapWord: (AnnotatedWord) -> Void
    let onTranslate: () -> Void
    let onReply: () -> Void

    var body: some View {
        HStack(alignment: .bottom) {
            if isMine { Spacer(minLength: 40) }
            VStack(alignment: isMine ? .trailing : .leading, spacing: 4) {
                if let sender = message.sender, !isMine {
                    Text(sender)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.brand)
                }
                VStack(alignment: .leading, spacing: 6) {
                    HighlightedTextView(lines: lines, onTap: onTapWord)
                    if let translation {
                        Divider()
                        Text(translation)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(
                    isMine ? Theme.cyan.opacity(0.22) : Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
                HStack(spacing: 16) {
                    Button(action: onTranslate) {
                        if isTranslating {
                            ProgressView().controlSize(.mini)
                        } else {
                            Label(translation == nil ? "Translate" : "Hide", systemImage: "character.bubble")
                        }
                    }
                    if !isMine {
                        Button(action: onReply) {
                            Label("Reply", systemImage: "arrowshape.turn.up.left")
                        }
                    }
                }
                .font(.caption)
                .labelStyle(.titleAndIcon)
                .buttonStyle(.borderless)
                .tint(Color.secondary)
                .padding(.horizontal, 4)
            }
            if !isMine { Spacer(minLength: 40) }
        }
    }
}

private struct ChatSummaryCard: View {
    let messages: [ChatMessage]
    let index: VocabularyIndex
    let onTopWords: () -> Void

    var body: some View {
        let stats = Self.stats(messages: messages, index: index)
        VStack(alignment: .leading, spacing: 12) {
            Text("\(messages.count) messages · \(stats.total) different words")
                .font(.subheadline.weight(.semibold))
            HStack(spacing: 10) {
                statChip(stats.known, "known", Theme.known)
                statChip(stats.learning, "learning", Theme.learning)
                statChip(stats.unknown, "new to you", Theme.brand)
            }
            Button(action: onTopWords) {
                Label("Make flashcards from your most-used words", systemImage: "rectangle.stack.badge.plus")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            Text("Tap any word to look it up or add it.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func statChip(_ value: Int, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(value)").font(.title3.bold()).foregroundStyle(color)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
    }

    private static func stats(messages: [ChatMessage], index: VocabularyIndex) -> (total: Int, known: Int, learning: Int, unknown: Int) {
        var seen = Set<String>()
        var known = 0, learning = 0, unknown = 0
        for message in messages {
            for word in Tokenizer.words(in: message.text) {
                let folded = TextNormalizer.fold(word)
                guard folded.count > 1, folded.contains(where: \.isLetter), seen.insert(folded).inserted else { continue }
                if let match = index.match(word: word) {
                    if match.item.status == .known { known += 1 } else { learning += 1 }
                } else {
                    unknown += 1
                }
            }
        }
        return (seen.count, known, learning, unknown)
    }
}
