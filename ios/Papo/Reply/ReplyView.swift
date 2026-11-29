import PapoCore
import SwiftUI
import UIKit

/// Write a reply in English, Portuguese or any mix ("I want to comprar um carro amanhã") and
/// get natural Portuguese back. Every Portuguese word you use earns XP; grammar and
/// conjugation are never graded — the translator smooths them out.
struct ReplyView: View {
    @Environment(AppState.self) private var app
    @Environment(VocabularyStore.self) private var vocabulary
    @Environment(ProgressStore.self) private var progress
    @Environment(Translator.self) private var translator
    @Environment(\.openURL) private var openURL

    @State private var input = ""
    @State private var result: ReplyResult?
    @State private var isWorking = false
    @State private var selection: WordSelection?
    @State private var contextTranslation: String?
    @State private var lastRewardedInput = ""
    @State private var copied = false
    @FocusState private var editorFocused: Bool

    var body: some View {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let context = app.replyContext {
                        contextCard(context)
                    }
                    editor
                    if !trimmed.isEmpty {
                        detectionPreview(analyze(trimmed))
                    }
                    translateButton(disabled: trimmed.isEmpty)
                    if let result {
                        resultCard(result)
                    } else if trimmed.isEmpty {
                        scoringTips
                    }
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Reply")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if !input.isEmpty || result != nil {
                        Button("Clear") {
                            input = ""
                            result = nil
                        }
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { editorFocused = false }
                }
            }
            .sheet(item: $selection) { selection in
                WordDetailSheet(selection: selection)
            }
            .task(id: app.replyContext) {
                await translateContext()
            }
            .task {
                if AppState.isDemo && input.isEmpty && result == nil {
                    input = "I want to comprar um carro amanhã"
                    await compose()
                }
            }
        }
    }

    // MARK: - Pieces

    private func contextCard(_ context: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Replying to", systemImage: "arrowshape.turn.up.left")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    app.replyContext = nil
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Stop replying to this message")
            }
            HighlightedTextView(lines: Annotator(index: vocabulary.index).annotate(context)) { word in
                selection = WordSelection(text: word.lookup, example: context)
            }
            if let contextTranslation {
                Text(contextTranslation)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var editor: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: $input)
                .focused($editorFocused)
                .frame(minHeight: 120)
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            if input.isEmpty {
                Text("Type in English — mix in any Portuguese you know.\ne.g. “I want to comprar um carro amanhã”")
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 16)
                    .allowsHitTesting(false)
            }
        }
    }

    private func analyze(_ text: String) -> MixedInputAnalysis {
        let guesser = LanguageGuesser(lexicon: vocabulary.lexicon, vocabulary: vocabulary.index)
        return MixedInput.analyze(text, guess: guesser.guess)
    }

    /// Live preview: Portuguese words you typed glow cyan.
    private func detectionPreview(_ analysis: MixedInputAnalysis) -> some View {
        let words = analysis.tokens.indices.filter { analysis.tokens[$0].isWord }
        let portuguese = analysis.portugueseWords
        return VStack(alignment: .leading, spacing: 6) {
            FlowLayout(spacing: 4, lineSpacing: 4) {
                ForEach(words, id: \.self) { index in
                    let isPortuguese = analysis.languages[index] == .portuguese
                    Text(analysis.tokens[index].text)
                        .font(.callout)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            isPortuguese ? Theme.typed.opacity(0.4) : Color.secondary.opacity(0.1),
                            in: Capsule()
                        )
                }
            }
            Group {
                if analysis.isAllPortuguese {
                    Text("All Portuguese — nice! 🇧🇷")
                } else if portuguese.isEmpty {
                    Text("All English. Swap in any Portuguese word you know for bonus XP.")
                } else {
                    Text("\(portuguese.count) Portuguese word\(portuguese.count == 1 ? "" : "s") spotted")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private func translateButton(disabled: Bool) -> some View {
        Button {
            Task { await compose() }
        } label: {
            HStack(spacing: 8) {
                if isWorking {
                    ProgressView().tint(Color.white)
                }
                Text(isWorking ? "Translating…" : "Translate to Portuguese")
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        .disabled(disabled || isWorking)
    }

    private func resultCard(_ result: ReplyResult) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("In Portuguese")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("+\(result.xp) XP")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.brand)
            }

            HighlightedTextView(lines: Annotator(index: vocabulary.index).annotate(result.portuguese)) { word in
                selection = WordSelection(text: word.lookup, example: result.portuguese)
            }
            .font(.title3)

            HStack(spacing: 10) {
                Button {
                    UIPasteboard.general.string = result.portuguese
                    copied = true
                } label: {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                Button {
                    Speaker.shared.speak(result.portuguese)
                } label: {
                    Label("Listen", systemImage: "speaker.wave.2")
                }
                Button {
                    openWhatsApp(with: result.portuguese)
                } label: {
                    Label("WhatsApp", systemImage: "paperplane")
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            if result.allPortuguese {
                Label("You wrote it all in Portuguese!", systemImage: "star.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.brand)
                if let back = result.backTranslation {
                    Text("Means: “\(back)”")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } else {
                if !result.kept.isEmpty {
                    wordChips("Your Portuguese made it in", words: result.kept, color: Theme.known, systemImage: "checkmark.circle.fill")
                }
                if !result.changed.isEmpty {
                    wordChips("Reworded by the translator", words: result.changed, color: Theme.learning, systemImage: "arrow.triangle.2.circlepath")
                }
                Text("Understood as: “\(result.englishDraft)”")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if result.usedFallback {
                Label(fallbackMessage, systemImage: "wifi.slash")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }

            Text("Tap any word to look it up or add it to your flashcards.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Theme.brand.opacity(0.3))
        )
    }

    private func wordChips(_ title: String, words: [String], color: Color, systemImage: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            FlowLayout(spacing: 6, lineSpacing: 6) {
                ForEach(words, id: \.self) { word in
                    Label(word, systemImage: systemImage)
                        .font(.callout)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .foregroundStyle(color)
                        .background(color.opacity(0.12), in: Capsule())
                }
            }
        }
    }

    private var scoringTips: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("How replies score", systemImage: "gamecontroller")
                .font(.subheadline.weight(.semibold))
            Text("+\(XP.replyPerKeptWord) XP for each Portuguese word you use that ends up in the reply")
            Text("+\(XP.replyPerAttemptedWord) XP for each one you try, even if it gets reworded")
            Text("+\(XP.replyAllPortugueseBonus) XP bonus when the whole reply is Portuguese")
            Text("Conjugation and grammar don’t matter — “eu querer ir” is fine.")
                .foregroundStyle(.secondary)
        }
        .font(.footnote)
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var fallbackMessage: String {
        switch translator.availability {
        case .needsDownload:
            return "Rough word-by-word translation from the built-in dictionary. Download Apple’s Portuguese language pack (Words › Settings) for natural sentences, offline."
        default:
            return "Rough word-by-word translation from the built-in dictionary — Apple translation isn’t available here (it doesn’t run in the Simulator)."
        }
    }

    // MARK: - Actions

    private func compose() async {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        editorFocused = false
        isWorking = true
        let composed = await ReplyComposer.compose(text, translator: translator, vocabulary: vocabulary)
        result = composed
        copied = false
        isWorking = false
        // Re-translating the same text doesn't pay twice.
        if text != lastRewardedInput {
            lastRewardedInput = text
            progress.award(composed.xp, reason: composed.allPortuguese ? "All in Portuguese!" : "Reply")
            progress.update { stats in
                stats.repliesWritten += 1
                stats.portugueseWordsUsed += composed.typedPortuguese.count
            }
        }
    }

    private func translateContext() async {
        contextTranslation = nil
        guard let context = app.replyContext else { return }
        if let translated = await translator.translate(context, .toEnglish) {
            contextTranslation = translated
        } else {
            contextTranslation = RoughTranslator.portugueseToEnglish(context, lexicon: vocabulary.lexicon)
        }
    }

    private func openWhatsApp(with text: String) {
        var components = URLComponents(string: "https://wa.me/")
        components?.queryItems = [URLQueryItem(name: "text", value: text)]
        if let url = components?.url {
            openURL(url)
        }
    }
}
