import SwiftUI

@main
struct PapoApp: App {
    @State private var vocabulary = VocabularyStore()
    @State private var progress = ProgressStore()
    @State private var translator = Translator()
    @State private var appState = AppState()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(vocabulary)
                .environment(progress)
                .environment(translator)
                .environment(appState)
                // WhatsApp › Export chat › share to Papo (or "Open in" from Files).
                .onOpenURL { url in
                    appState.importChat(from: url)
                }
                // Pick up edits made to vocabulary.json in the Files app.
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        vocabulary.reloadIfChangedOnDisk()
                    }
                }
        }
    }
}
