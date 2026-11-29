import PapoCore
import SwiftUI

/// A word (or phrase) the user tapped, plus the message it came from.
struct WordSelection: Identifiable, Hashable {
    let id = UUID()
    let text: String
    let example: String?
}

/// Look up a tapped word: offline gloss, Apple translation, pronunciation, and one-tap
/// "add to flashcards" / "I know this".
struct WordDetailSheet: View {
    let selection: WordSelection

    @Environment(VocabularyStore.self) private var vocabulary
    @Environment(ProgressStore.self) private var progress
    @Environment(Translator.self) private var translator
    @Environment(\.dismiss) private var dismiss

    @State private var english = ""
    @State private var appleTranslation: String?
    @State private var isTranslating = false
    @State private var didLoad = false

    private var lexicon: Lexicon { vocabulary.lexicon }
    private var gloss: GlossaryEntry? { lexicon.gloss(selection.text) }
    private var existing: VocabItem? { vocabulary.existingItem(for: selection.text) }
    /// Same word family already in the deck (e.g. "falar" when the user tapped "falou").
    private var relative: VocabItem? {
        guard existing == nil, let match = vocabulary.index.match(word: selection.text), !match.isExactForm else { return nil }
        return match.item
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(alignment: .firstTextBaseline) {
                        Text(selection.text)
                            .font(.largeTitle.bold())
                            .textSelection(.enabled)
                        Spacer()
                        Button {
                            Speaker.shared.speak(selection.text)
                        } label: {
                            Image(systemName: "speaker.wave.2.fill").font(.title2)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Pronounce")
                    }
                    if let gloss {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(gloss.en).font(.title3)
                            if let type = gloss.type {
                                Text(type.uppercased())
                                    .font(.caption2.weight(.semibold))
                                    .tracking(1.2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    if let existing {
                        HStack {
                            StatusPill(status: existing.status)
                            BoxDots(box: existing.box)
                            Spacer()
                            Text("In your deck").font(.caption).foregroundStyle(.secondary)
                        }
                    } else if let relative {
                        Label("Related to “\(relative.portuguese)” in your deck", systemImage: "link")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Meaning on your flashcard") {
                    TextField("English meaning", text: $english, axis: .vertical)
                    if isTranslating {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Translating…").foregroundStyle(.secondary)
                        }
                    } else if let appleTranslation,
                              appleTranslation.caseInsensitiveCompare(english) != .orderedSame {
                        Button {
                            english = appleTranslation
                        } label: {
                            Label("Use “\(appleTranslation)”", systemImage: "character.bubble")
                        }
                    }
                }

                if let example = selection.example, example != selection.text {
                    Section("From your chat") {
                        Text(example).font(.callout)
                    }
                }

                if let lemma = gloss?.lemma, existing == nil, vocabulary.existingItem(for: lemma) == nil {
                    Section {
                        Button {
                            add(portuguese: lemma, english: lexicon.gloss(lemma).map { TextNormalizer.primaryMeaning($0.en) } ?? english, known: false)
                        } label: {
                            Label("Add the base form “\(lemma)” instead", systemImage: "arrow.uturn.backward")
                        }
                    } footer: {
                        Text("“\(selection.text)” is a form of “\(lemma)”. Other forms will light up too.")
                    }
                }

                actionsSection
            }
            .navigationTitle("Word")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                await loadMeaning()
            }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private var actionsSection: some View {
        if let existing {
            Section {
                if english.trimmingCharacters(in: .whitespaces) != existing.english {
                    Button {
                        var updated = existing
                        updated.english = english.trimmingCharacters(in: .whitespaces)
                        vocabulary.update(updated)
                    } label: {
                        Label("Save meaning", systemImage: "square.and.arrow.down")
                    }
                }
                if existing.status == .known {
                    Button {
                        vocabulary.setKnown(existing.id, false)
                    } label: {
                        Label("Practice it again", systemImage: "arrow.counterclockwise")
                    }
                } else {
                    Button {
                        vocabulary.setKnown(existing.id, true)
                    } label: {
                        Label("I know this now", systemImage: "checkmark.seal")
                    }
                }
                Button(role: .destructive) {
                    vocabulary.delete(ids: [existing.id])
                    dismiss()
                } label: {
                    Label("Remove from my words", systemImage: "trash")
                }
            }
        } else {
            Section {
                Button {
                    add(portuguese: selection.text, english: english, known: false)
                } label: {
                    Label("Add to flashcards", systemImage: "rectangle.stack.badge.plus")
                        .fontWeight(.semibold)
                }
                Button {
                    add(portuguese: selection.text, english: english, known: true)
                } label: {
                    Label("I already know this", systemImage: "checkmark.seal")
                }
            } footer: {
                Text("Known words are highlighted green everywhere; flashcards start orange until you master them.")
            }
        }
    }

    private func add(portuguese: String, english: String, known: Bool) {
        vocabulary.add(portuguese: portuguese, english: english, example: selection.example, known: known)
        progress.award(XP.addWord, reason: known ? "Marked as known" : "New flashcard")
        dismiss()
    }

    private func loadMeaning() async {
        guard !didLoad else { return }
        didLoad = true
        english = existing?.english ?? gloss.map { TextNormalizer.primaryMeaning($0.en) } ?? ""
        isTranslating = true
        appleTranslation = await translator.translate(selection.text, .toEnglish)
        isTranslating = false
        if english.isEmpty, let appleTranslation {
            english = appleTranslation
        }
    }
}
