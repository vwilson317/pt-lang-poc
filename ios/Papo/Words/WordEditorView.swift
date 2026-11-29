import PapoCore
import SwiftUI

struct WordEditorView: View {
    @Environment(VocabularyStore.self) private var vocabulary
    @Environment(\.dismiss) private var dismiss

    @State private var item: VocabItem
    @State private var confirmDelete = false
    let isNew: Bool

    init(item: VocabItem, isNew: Bool) {
        _item = State(initialValue: item)
        self.isNew = isNew
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Portuguese") {
                    TextField("palavra", text: $item.portuguese)
                        .textInputAutocapitalization(.never)
                        .font(.title3)
                }
                Section("English meaning") {
                    TextField("meaning", text: $item.english, axis: .vertical)
                }
                Section("Example sentence") {
                    TextField("optional — e.g. the message it came from", text: optionalText(\.example), axis: .vertical)
                }
                Section("Notes") {
                    TextField("optional", text: optionalText(\.notes), axis: .vertical)
                }
                if !isNew {
                    Section("Progress") {
                        HStack {
                            StatusPill(status: item.status)
                            Spacer()
                            BoxDots(box: item.box)
                        }
                        LabeledContent("Reviews", value: "\(item.timesCorrect) right of \(item.timesSeen)")
                        LabeledContent("Next review", value: item.due.formatted(.relative(presentation: .named)))
                        Toggle("I know this word", isOn: knownBinding)
                    }
                    Section {
                        Button("Delete word", role: .destructive) {
                            confirmDelete = true
                        }
                    }
                }
            }
            .navigationTitle(isNew ? "New word" : "Edit word")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(item.portuguese.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog("Delete “\(item.portuguese)”?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    vocabulary.delete(ids: [item.id])
                    dismiss()
                }
            }
        }
    }

    private func optionalText(_ keyPath: WritableKeyPath<VocabItem, String?>) -> Binding<String> {
        Binding(
            get: { item[keyPath: keyPath] ?? "" },
            set: { item[keyPath: keyPath] = $0.isEmpty ? nil : $0 }
        )
    }

    private var knownBinding: Binding<Bool> {
        Binding(
            get: { item.status == .known },
            set: { known in
                if known {
                    Leitner.markKnown(&item)
                } else {
                    Leitner.resetToLearning(&item)
                }
            }
        )
    }

    private func save() {
        item.portuguese = item.portuguese.trimmingCharacters(in: .whitespacesAndNewlines)
        item.english = item.english.trimmingCharacters(in: .whitespacesAndNewlines)
        if isNew {
            if var created = vocabulary.add(portuguese: item.portuguese, english: item.english, example: item.example),
               item.notes != nil {
                created.notes = item.notes
                vocabulary.update(created)
            }
        } else {
            vocabulary.update(item)
        }
        dismiss()
    }
}
