import PapoCore
import SwiftUI
import UIKit

/// Game hub: level, streak and daily goal up top, then the game modes.
struct PlayView: View {
    @Environment(VocabularyStore.self) private var vocabulary
    @Environment(ProgressStore.self) private var progress
    @Environment(AppState.self) private var app

    var body: some View {
        let playable = vocabulary.playableItems.count
        let due = vocabulary.dueCount
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    ProgressHeader(progress: progress.progress)

                    if playable < 4 {
                        starterCard(playable: playable)
                    }

                    NavigationLink {
                        FlashcardSessionView()
                    } label: {
                        ModeCard(
                            title: "Flashcards",
                            subtitle: "Spaced repetition — words come back right before you’d forget them.",
                            systemImage: "rectangle.on.rectangle.angled",
                            color: Theme.brand,
                            badge: due > 0 ? "\(due) due" : nil
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(playable == 0)

                    NavigationLink {
                        SpeedMatchView()
                    } label: {
                        ModeCard(
                            title: "Speed match",
                            subtitle: "60 seconds. Combos multiply your points. Best: \(progress.progress.bestSpeedMatch)",
                            systemImage: "bolt.fill",
                            color: .orange
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(playable < 4)

                    NavigationLink {
                        TypeItView()
                    } label: {
                        ModeCard(
                            title: "Type it",
                            subtitle: "See English, type Portuguese. Accents, typos and conjugation are forgiven.",
                            systemImage: "keyboard",
                            color: Theme.deep
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(playable == 0)

                    Button {
                        app.tab = .reply
                    } label: {
                        ModeCard(
                            title: "Reply challenge",
                            subtitle: "Answer a real message. +\(XP.replyPerKeptWord) XP for every Portuguese word you use.",
                            systemImage: "bubble.left.and.text.bubble.right",
                            color: .teal
                        )
                    }
                    .buttonStyle(.plain)

                    statsGrid
                }
                .padding()
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Play")
        }
    }

    private func starterCard(playable: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(playable == 0 ? "Your deck is empty" : "Add a few more words to unlock every game")
                .font(.headline)
            Text("Paste a WhatsApp chat in the Chat tab to collect the words you actually use — or start with 20 everyday words.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack {
                Button("Add 20 starter words") {
                    let added = vocabulary.addStarterWords(count: 20)
                    progress.award(added * XP.addWord, reason: "Starter words")
                }
                .buttonStyle(.borderedProminent)
                Button("Paste a chat") {
                    app.tab = .chat
                }
                .buttonStyle(.bordered)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var statsGrid: some View {
        let stats = progress.progress
        let columns = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]
        return LazyVGrid(columns: columns, spacing: 10) {
            statTile("\(vocabulary.count(.known))", "known", Theme.known)
            statTile("\(vocabulary.count(.learning))", "learning", Theme.learning)
            statTile("\(vocabulary.count(.new))", "new", Theme.brand)
            statTile("\(stats.cardsReviewed)", "cards played", .secondary)
            statTile("\(stats.repliesWritten)", "replies", .secondary)
            statTile("\(stats.bestStreak)", "best streak", .secondary)
        }
        .padding(.top, 6)
    }

    private func statTile(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.bold()).foregroundStyle(color)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct ProgressHeader: View {
    let progress: GameProgress

    var body: some View {
        let level = progress.level
        let levelProgress = progress.levelProgress
        let streak = progress.currentStreak()
        let today = progress.xpToday()
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Level \(level)").font(.largeTitle.bold())
                    Text(GameProgress.title(forLevel: level)).font(.headline).opacity(0.85)
                }
                Spacer()
                VStack(spacing: 2) {
                    Text("🔥 \(streak)").font(.title2.bold())
                    Text("day streak").font(.caption)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                ProgressView(value: Double(levelProgress.current), total: Double(levelProgress.needed))
                    .tint(Color.white)
                Text("\(levelProgress.current) / \(levelProgress.needed) XP to level \(level + 1)")
                    .font(.caption)
            }
            HStack {
                Text("Today: \(today) / \(progress.dailyGoal) XP")
                Spacer()
                if today >= progress.dailyGoal {
                    Label("Daily goal done", systemImage: "checkmark.circle.fill")
                }
            }
            .font(.caption.weight(.semibold))
        }
        .foregroundStyle(.white)
        .padding(18)
        .background(Theme.gradient, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
