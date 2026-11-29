import PapoCore
import SwiftUI

/// The conversation's most frequent words (forms of the same word grouped together), so the
/// user can turn the vocabulary of their real chats into flashcards in one go.
struct TopWordsView: View {
    @Environment(AppState.self) private var app
    @Environment(VocabularyStore.self) private var vocabulary
    @Environment(ProgressStore.self) private var progress
    @Environment(Translator.self) private var translator
    @Environment(\.dismiss) private var dismiss
    @AppStorage("myName") private var myName = ""
    @AppStorage("hideCommonWords") private var hideCommonWords = true

    @State private var who: Who = .everyone
    @State private var counts: [WordCount] = []
    @State private var selected: Set<String> = []
    @State private var isAdding = false
    @State private var addedCount: Int?

    enum Who: String, CaseIterable, Identifiable {
        case everyone = "Everyone", them = "Them", me = "Me"
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Words from", selection: $who) {
                        ForEach(Who.allCases) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    Toggle("Hide very common words", isOn: $hideCommonWords)
                } footer: {
                    if myName.isEmpty && !app.senders.isEmpty {
                        Text("Set your WhatsApp name in Words › Settings so “Me” and “Them” work.")
                    }
                }

                Section {
                    if counts.isEmpty {
                        Text("No words found.").foregroundStyle(.secondary)
                    }
                    ForEach(counts.prefix(150)) { count in
                        row(count)
                    }
                } header: {
                    HStack {
                        Text("Most used")
                        Spacer()
                        Button("Select top 10 new") { selectTopNew() }
                            .font(.caption.weight(.semibold))
                            .textCase(nil)
                    }
                }
            }
            .navigationTitle("Top words")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                addBar
            }
            .task(id: refreshKey) {
                recount()
            }
        }
    }

    private var refreshKey: String {
        "\(who.rawValue)|\(hideCommonWords)|\(app.messages.count)|\(myName)"
    }

    @ViewBuilder
    private func row(_ count: WordCount) -> some View {
        let match = vocabulary.index.match(word: count.display)
        let isSelected = selected.contains(count.key)
        HStack(spacing: 12) {
            if let match {
                Image(systemName: match.item.status == .known ? "checkmark.seal.fill" : "book.fill")
                    .foregroundStyle(Theme.color(for: match.item.status))
                    .frame(width: 24)
            } else {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Theme.brand : Color.secondary)
                    .frame(width: 24)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(count.display).font(.body.weight(.semibold))
                Text(meaning(for: count) ?? "tap to select · meaning added automatically")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if count.forms.count > 1 {
                    Text(count.forms.prefix(4).joined(separator: ", "))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer()
            Text("×\(count.count)")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard match == nil else { return }
            if isSelected {
                selected.remove(count.key)
            } else {
                selected.insert(count.key)
            }
        }
    }

    @ViewBuilder
    private var addBar: some View {
        if !selected.isEmpty || addedCount != nil {
            VStack(spacing: 8) {
                if let addedCount, selected.isEmpty {
                    Text("Added \(addedCount) words to your flashcards 🎉")
                        .font(.footnote.weight(.semibold))
                }
                if !selected.isEmpty {
                    Button {
                        Task { await addSelected() }
                    } label: {
                        Group {
                            if isAdding {
                                ProgressView()
                            } else {
                                Text("Add \(selected.count) to flashcards")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(isAdding)
                }
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(.bar)
        }
    }

    /// Flashcard meaning from the bundled glossary ("to speak", "he spoke", "beach").
    private func meaning(for count: WordCount) -> String? {
        let lexicon = vocabulary.lexicon
        let meaningOf: (String) -> String? = { word in
            lexicon.gloss(word).map { TextNormalizer.primaryMeaning($0.en) }
        }
        if let meaning = meaningOf(count.display) { return meaning }
        return count.forms.lazy.compactMap(meaningOf).first
    }

    private func selectTopNew() {
        let fresh = counts.filter { vocabulary.index.match(word: $0.display) == nil }.prefix(10)
        selected = Set(fresh.map(\.key))
    }

    private func recount() {
        let filtered = app.messages.filter { message in
            switch who {
            case .everyone: return true
            case .me: return AppState.isMine(message, myName: myName)
            case .them: return !AppState.isMine(message, myName: myName)
            }
        }
        let lexicon = vocabulary.lexicon
        counts = WordFrequency.count(
            messages: filtered.map(\.text),
            familyKey: lexicon.familyKey,
            hideCommonWords: hideCommonWords
        )
    }

    private func addSelected() async {
        isAdding = true
        let chosen = counts.filter { selected.contains($0.key) }
        var entries: [(portuguese: String, english: String, example: String?)] = []
        for count in chosen {
            var english = meaning(for: count)
            if english == nil {
                english = await translator.translate(count.display, .toEnglish)
            }
            entries.append((portuguese: count.display, english: english ?? "", example: count.example))
        }
        let added = vocabulary.addMany(entries)
        progress.award(XP.addWord * added.count, reason: "\(added.count) new words")
        addedCount = added.count
        selected = []
        isAdding = false
    }
}
