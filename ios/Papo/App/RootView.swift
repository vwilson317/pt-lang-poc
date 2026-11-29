import SwiftUI

struct RootView: View {
    @Environment(AppState.self) private var app
    @Environment(Translator.self) private var translator

    var body: some View {
        @Bindable var app = app
        TabView(selection: $app.tab) {
            ConversationView()
                .tabItem { Label("Chat", systemImage: "bubble.left.and.text.bubble.right") }
                .tag(AppState.Tab.chat)
            ReplyView()
                .tabItem { Label("Reply", systemImage: "square.and.pencil") }
                .tag(AppState.Tab.reply)
            PlayView()
                .tabItem { Label("Play", systemImage: "gamecontroller") }
                .tag(AppState.Tab.play)
            VocabularyView()
                .tabItem { Label("Words", systemImage: "character.book.closed") }
                .tag(AppState.Tab.words)
        }
        .tint(Theme.brand)
        .overlay(alignment: .top) {
            XPToastOverlay()
        }
        .background {
            TranslationHost()
        }
        .task {
            await translator.refreshAvailability()
        }
    }
}
