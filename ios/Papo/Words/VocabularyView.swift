import PapoCore
import SwiftUI
import UniformTypeIdentifiers

/// Every word you know or are learning — a view onto Documents/vocabulary.json.
struct VocabularyView: View {
    @Environment(VocabularyStore.self) private var vocabulary

    @State private var search = ""
    @State private var filter: Filter = .all
    @State private var editing: VocabItem?
    @State private var creating = false
    @State private var showPasteList = false
    @State private var showFileImporter = false
    @State private var showSettings = false
    @State private var notice: String?

    enum Filter: String, CaseIterable, Identifiable {
        case all = "All", new = "New", learning = "Learning", known = "Known"
        var id: String { rawValue }
    }

    private var filtered: [VocabItem] {
        let query = TextNormalizer.fold(search)
        return vocabulary.items
            .filter { item in
                switch filter {
                case .all: return true
                case .new: return item.status == .new
                case .learning: return item.status == .learning
                case .known: return item.status == .known
                }
            }
            .filter { item in
                query.isEmpty
                    || TextNormalizer.fold(item.portuguese).contains(query)
                    || item.english.localizedCaseInsensitiveContains(search)
            }
            .sorted { $0.addedAt > $1.addedAt }
    }

    var body: some View {
        NavigationStack {
            List {
                if let error = vocabulary.loadError {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Button("Start a fresh vocabulary (keeps a copy of the broken file)", role: .destructive) {
                            vocabulary.resetBrokenFile()
                        }
                    }
                }
                if let error = vocabulary.saveError {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                }

                Section {
                    Picker("Show", selection: $filter) {
                        ForEach(Filter.allCases) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    HStack {
                        countLabel(vocabulary.count(.known), "known", Theme.known)
                        countLabel(vocabulary.count(.learning), "learning", Theme.learning)
                        countLabel(vocabulary.count(.new), "new", Theme.brand)
                    }
                } footer: {
                    Text("Saved as vocabulary.json — Files › On My iPhone › Papo. Edit it there any time.")
                }

                Section {
                    if filtered.isEmpty {
                        Text(vocabulary.items.isEmpty
                             ? "No words yet. Tap words in a chat, or use + to add or import some."
                             : "Nothing matches.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(filtered) { item in
                        row(item)
                            .onTapGesture { editing = item }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    vocabulary.delete(ids: [item.id])
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .swipeActions(edge: .leading) {
                                Button {
                                    vocabulary.setKnown(item.id, item.status != .known)
                                } label: {
                                    if item.status == .known {
                                        Label("Practice", systemImage: "arrow.counterclockwise")
                                    } else {
                                        Label("Known", systemImage: "checkmark.seal")
                                    }
                                }
                                .tint(item.status == .known ? Theme.learning : Theme.known)
                            }
                    }
                }
            }
            .searchable(text: $search, prompt: "Search words")
            .navigationTitle("My words")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSettings = true
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            creating = true
                        } label: {
                            Label("Add a word", systemImage: "plus")
                        }
                        Button {
                            showPasteList = true
                        } label: {
                            Label("Paste a word list", systemImage: "list.bullet.clipboard")
                        }
                        Button {
                            showFileImporter = true
                        } label: {
                            Label("Import file (.json, .txt, .csv)", systemImage: "square.and.arrow.down")
                        }
                        ShareLink(item: vocabulary.fileURL) {
                            Label("Export vocabulary.json", systemImage: "square.and.arrow.up")
                        }
                    } label: {
                        Label("Add", systemImage: "plus.circle.fill")
                    }
                }
            }
            .sheet(item: $editing) { item in
                WordEditorView(item: item, isNew: false)
            }
            .sheet(isPresented: $creating) {
                WordEditorView(item: VocabItem(portuguese: "", english: ""), isNew: true)
            }
            .sheet(isPresented: $showPasteList) {
                PasteListView()
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.json, .commaSeparatedText, .plainText, .text]
            ) { result in
                importFile(result)
            }
            .alert("Import", isPresented: noticeShown) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(notice ?? "")
            }
        }
    }

    private var noticeShown: Binding<Bool> {
        Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })
    }

    private func countLabel(_ value: Int, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(value)").font(.headline).foregroundStyle(color)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func row(_ item: VocabItem) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.portuguese).font(.body.weight(.semibold))
                Text(item.english.isEmpty ? "no meaning yet — tap to add" : item.english)
                    .font(.subheadline)
                    .foregroundStyle(item.english.isEmpty ? Color.orange : Color.secondary)
                    .lineLimit(2)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                StatusPill(status: item.status)
                BoxDots(box: item.box)
            }
        }
        .contentShape(Rectangle())
    }

    private func importFile(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let accessing = url.startAccessingSecurityScopedResource()
        defer {
            if accessing { url.stopAccessingSecurityScopedResource() }
        }
        guard let data = try? Data(contentsOf: url) else {
            notice = "Couldn't read that file."
            return
        }
        if url.pathExtension.lowercased() == "json" {
            do {
                let document = try PapoJSON.decoder().decode(VocabularyDocument.self, from: data)
                notice = "Imported \(vocabulary.importDocument(document)) new words."
            } catch {
                notice = "That JSON doesn't look like a vocabulary file (\(error.localizedDescription))."
            }
        } else {
            let added = vocabulary.importPairs(VocabularyImport.parse(String(decoding: data, as: UTF8.self)))
            notice = "Imported \(added) new words."
        }
    }
}

/// Paste lines like "saudade = longing" to add many words at once.
struct PasteListView: View {
    @Environment(VocabularyStore.self) private var vocabulary
    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        let pairs = VocabularyImport.parse(text)
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 220)
                        .font(.body.monospaced())
                } footer: {
                    Text("One word per line: “saudade = longing”, “casa, house”, “beleza: cool”. A word without a meaning is fine — you can add it later.")
                }
                if !pairs.isEmpty {
                    Section("Preview (\(pairs.count))") {
                        ForEach(pairs.indices.prefix(8), id: \.self) { index in
                            LabeledContent(pairs[index].portuguese, value: pairs[index].english)
                        }
                    }
                }
            }
            .navigationTitle("Paste a word list")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add \(pairs.count)") {
                        let added = vocabulary.importPairs(pairs)
                        progress.award(added * XP.addWord, reason: "Imported words")
                        dismiss()
                    }
                    .disabled(pairs.isEmpty)
                }
            }
        }
    }
}
