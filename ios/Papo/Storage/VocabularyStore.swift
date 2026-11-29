import Foundation
import Observation
import PapoCore

/// The user's known words and flashcards, stored in Documents/vocabulary.json.
@MainActor
@Observable
final class VocabularyStore {
    static let fileName = "vocabulary.json"

    private(set) var items: [VocabItem] = []
    private(set) var index: VocabularyIndex = .empty
    /// Set when vocabulary.json exists but can't be read. Saving pauses so a typo made while
    /// hand-editing the file never wipes it.
    private(set) var loadError: String?
    private(set) var saveError: String?
    let lexicon = Lexicon.shared
    @ObservationIgnored private var lastSeenModification: Date?

    init() {
        load()
        if AppState.isDemo && items.isEmpty {
            seedDemoWords()
        }
    }

    private func seedDemoWords() {
        addStarterWords(count: 12)
        addMany([
            (portuguese: "praia", english: "beach", example: nil),
            (portuguese: "amanhã", english: "tomorrow", example: nil),
            (portuguese: "tudo bem", english: "how are you", example: nil),
            (portuguese: "falar", english: "to speak", example: nil),
        ])
        addMany([
            (portuguese: "oi", english: "hi", example: nil),
            (portuguese: "vamos", english: "let's go", example: nil),
            (portuguese: "beleza", english: "cool / all good", example: nil),
        ], known: true)
    }

    var fileURL: URL { FileStore.url(Self.fileName) }

    // MARK: - Loading / saving

    func load() {
        do {
            if let document = try FileStore.load(VocabularyDocument.self, from: Self.fileName) {
                loadError = nil
                apply(document.items)
            } else {
                loadError = nil
                apply([])
                save() // create the file so it appears in the Files app right away
            }
        } catch {
            loadError = "vocabulary.json couldn't be read (\(error.localizedDescription)). Fix it in the Files app, or reset it in Settings."
        }
        lastSeenModification = FileStore.modificationDate(Self.fileName)
    }

    func reloadIfChangedOnDisk() {
        guard FileStore.modificationDate(Self.fileName) != lastSeenModification else { return }
        load()
    }

    func save() {
        guard loadError == nil else { return }
        do {
            try FileStore.save(VocabularyDocument(items: items), to: Self.fileName)
            saveError = nil
        } catch {
            saveError = "Couldn't save vocabulary.json: \(error.localizedDescription)"
        }
        lastSeenModification = FileStore.modificationDate(Self.fileName)
    }

    /// Keeps the broken file (renamed) and starts a fresh, empty vocabulary.
    func resetBrokenFile() {
        FileStore.moveAside(Self.fileName)
        loadError = nil
        commit([])
    }

    private func apply(_ newItems: [VocabItem]) {
        items = newItems
        let lexicon = self.lexicon
        index = VocabularyIndex(items: newItems, familyKey: { lexicon.familyKey($0) })
    }

    private func commit(_ newItems: [VocabItem]) {
        apply(newItems)
        save()
    }

    // MARK: - Queries

    func item(id: UUID) -> VocabItem? {
        items.first { $0.id == id }
    }

    func existingItem(for portuguese: String) -> VocabItem? {
        let key = TextNormalizer.foldPhrase(portuguese)
        guard !key.isEmpty else { return nil }
        return items.first { TextNormalizer.foldPhrase($0.portuguese) == key }
    }

    var dueItems: [VocabItem] { Leitner.dueItems(playableItems, limit: 20) }
    var dueCount: Int { playableItems.filter { Leitner.isDue($0) }.count }

    /// Cards with a meaning (needed to quiz them).
    var playableItems: [VocabItem] {
        items.filter { !$0.english.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    func count(_ status: VocabStatus) -> Int {
        items.filter { $0.status == status }.count
    }

    // MARK: - Changes

    @discardableResult
    func add(portuguese: String, english: String, example: String? = nil, known: Bool = false) -> VocabItem? {
        addMany([(portuguese: portuguese, english: english, example: example)], known: known).first
    }

    /// Adds words, or updates the existing card for the same word (empty meanings get filled in).
    @discardableResult
    func addMany(_ entries: [(portuguese: String, english: String, example: String?)], known: Bool = false) -> [VocabItem] {
        var updated = items
        var touched: [VocabItem] = []
        for entry in entries {
            let portuguese = entry.portuguese.trimmingCharacters(in: .whitespacesAndNewlines)
            let english = entry.english.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = TextNormalizer.foldPhrase(portuguese)
            guard !key.isEmpty else { continue }
            if let i = updated.firstIndex(where: { TextNormalizer.foldPhrase($0.portuguese) == key }) {
                if updated[i].english.isEmpty { updated[i].english = english }
                if updated[i].example == nil { updated[i].example = entry.example }
                if known { Leitner.markKnown(&updated[i]) }
                touched.append(updated[i])
            } else {
                var item = VocabItem(portuguese: portuguese, english: english, example: entry.example)
                if known { Leitner.markKnown(&item) }
                updated.append(item)
                touched.append(item)
            }
        }
        commit(updated)
        return touched
    }

    func update(_ item: VocabItem) {
        guard let i = items.firstIndex(where: { $0.id == item.id }) else { return }
        var updated = items
        updated[i] = item
        commit(updated)
    }

    func delete(ids: Set<UUID>) {
        commit(items.filter { !ids.contains($0.id) })
    }

    func review(_ id: UUID, correct: Bool) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        var updated = items
        Leitner.review(&updated[i], correct: correct)
        commit(updated)
    }

    func setKnown(_ id: UUID, _ known: Bool) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        var updated = items
        if known {
            Leitner.markKnown(&updated[i])
        } else {
            Leitner.resetToLearning(&updated[i])
        }
        commit(updated)
    }

    /// Returns how many new words were added.
    @discardableResult
    func importPairs(_ pairs: [(portuguese: String, english: String)]) -> Int {
        let before = items.count
        addMany(pairs.map { (portuguese: $0.portuguese, english: $0.english, example: nil) })
        return items.count - before
    }

    /// Merges another vocabulary.json, keeping progress already recorded here.
    @discardableResult
    func importDocument(_ document: VocabularyDocument) -> Int {
        var updated = items
        var keys = Set(items.map { TextNormalizer.foldPhrase($0.portuguese) })
        var added = 0
        for item in document.items {
            let key = TextNormalizer.foldPhrase(item.portuguese)
            guard !key.isEmpty, keys.insert(key).inserted else { continue }
            updated.append(item)
            added += 1
        }
        commit(updated)
        return added
    }

    // MARK: - Starter deck

    /// The most frequent everyday words from the bundled glossary that aren't in the deck yet.
    func starterEntries(count: Int) -> [GlossaryEntry] {
        let types: Set<String> = ["noun", "adjective", "adverb", "interjection", "verb"]
        let candidates = lexicon.entries.filter { entry in
            entry.rank != nil
                && entry.lemma == nil
                && types.contains(entry.type ?? "")
                && !WordFrequency.commonWords.contains(TextNormalizer.fold(entry.pt))
        }
        let fresh = candidates
            .sorted { ($0.rank ?? Int.max) < ($1.rank ?? Int.max) }
            .filter { existingItem(for: $0.pt) == nil }
        return Array(fresh.prefix(count))
    }

    @discardableResult
    func addStarterWords(count: Int = 20) -> Int {
        let entries = starterEntries(count: count)
        addMany(entries.map { (portuguese: $0.pt, english: TextNormalizer.primaryMeaning($0.en), example: nil) })
        return entries.count
    }
}
