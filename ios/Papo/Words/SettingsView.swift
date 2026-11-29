import PapoCore
import SwiftUI

enum CardDirection: String, CaseIterable, Identifiable {
    case mixed, portugueseFirst, englishFirst

    var id: String { rawValue }

    var label: String {
        switch self {
        case .mixed: return "Mixed"
        case .portugueseFirst: return "Portuguese"
        case .englishFirst: return "English"
        }
    }
}

struct SettingsView: View {
    @Environment(AppState.self) private var app
    @Environment(ProgressStore.self) private var progress
    @Environment(Translator.self) private var translator
    @Environment(\.dismiss) private var dismiss
    @AppStorage("myName") private var myName = ""
    @AppStorage("hideCommonWords") private var hideCommonWords = true
    @AppStorage("cardDirection") private var cardDirection = CardDirection.mixed.rawValue
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Your name as it appears in WhatsApp", text: $myName)
                        .textInputAutocapitalization(.words)
                    if !app.senders.isEmpty {
                        Menu {
                            ForEach(app.senders, id: \.name) { sender in
                                Button("\(sender.name) (\(sender.count) messages)") {
                                    myName = sender.name
                                }
                            }
                        } label: {
                            Label("Pick from the current chat", systemImage: "person.crop.circle")
                        }
                    }
                } header: {
                    Text("WhatsApp")
                } footer: {
                    Text("Your messages show on the right, and Top words can show just the words you use.")
                }

                Section("Practice") {
                    Picker("Flashcards show first", selection: $cardDirection) {
                        ForEach(CardDirection.allCases) { direction in
                            Text(direction.label).tag(direction.rawValue)
                        }
                    }
                    Stepper("Daily goal: \(progress.progress.dailyGoal) XP", value: dailyGoal, in: 10...500, step: 10)
                    Toggle("Hide very common words in Top words", isOn: $hideCommonWords)
                }

                Section {
                    LabeledContent("Portuguese pack", value: statusText)
                    Button {
                        Task { await translator.prepareOfflineLanguages() }
                    } label: {
                        if translator.isPreparing {
                            ProgressView()
                        } else {
                            Label("Download for offline use", systemImage: "arrow.down.circle")
                        }
                    }
                    .disabled(translator.availability == .installed || translator.availability == .unsupported || translator.isPreparing)
                } header: {
                    Text("Offline translation")
                } footer: {
                    Text("Papo uses Apple’s on-device translation. Download English + Portuguese once and replies translate with no connection. Without it, Papo falls back to its built-in dictionary.")
                }

                Section {
                    ShareLink(item: FileStore.url(VocabularyStore.fileName)) {
                        Label("Back up vocabulary.json", systemImage: "square.and.arrow.up")
                    }
                    Button("Reset XP, level and streak", role: .destructive) {
                        confirmReset = true
                    }
                } header: {
                    Text("Your data")
                } footer: {
                    Text("Everything lives in Files › On My iPhone › Papo: vocabulary.json (your words), progress.json (XP and streak) and conversation.txt (the last chat you pasted). Edit vocabulary.json there and Papo reloads it when you come back.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog("Reset XP, level and streak?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset", role: .destructive) {
                    progress.reset()
                }
            } message: {
                Text("Your words and flashcard progress are kept.")
            }
            .task {
                await translator.refreshAvailability()
            }
        }
    }

    private var dailyGoal: Binding<Int> {
        Binding(
            get: { progress.progress.dailyGoal },
            set: { value in progress.update { $0.dailyGoal = value } }
        )
    }

    private var statusText: String {
        switch translator.availability {
        case .checking: return "Checking…"
        case .installed: return "Downloaded ✓"
        case .needsDownload: return "Not downloaded"
        case .unsupported: return "Not available"
        }
    }
}
