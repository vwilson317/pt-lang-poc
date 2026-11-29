import PapoCore
import SwiftUI

/// Classic flip cards over the cards that are due (Leitner spaced repetition).
/// When nothing is due it switches to a casual practice round that doesn't touch the schedule.
struct FlashcardSessionView: View {
    @Environment(VocabularyStore.self) private var vocabulary
    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @AppStorage("cardDirection") private var cardDirection = CardDirection.mixed.rawValue

    @State private var queue: [VocabItem] = []
    @State private var total = 0
    @State private var showPortugueseFirst = true
    @State private var flipped = false
    @State private var correct = 0
    @State private var again = 0
    @State private var xp = 0
    @State private var retried: Set<UUID> = []
    @State private var practiceMode = false
    @State private var started = false
    @State private var finished = false
    @State private var successTrigger = 0

    var body: some View {
        Group {
            if finished {
                SessionSummaryView(
                    title: practiceMode ? "Practice done" : "Reviews done",
                    lines: [("Got it", "\(correct)"), ("Again", "\(again)")],
                    xp: xp,
                    highlight: practiceMode ? nil : "Your next reviews are scheduled.",
                    onPlayAgain: start,
                    onDone: { dismiss() }
                )
            } else if let card = queue.first {
                cardScreen(card)
            } else {
                ContentUnavailableView(
                    "No cards yet",
                    systemImage: "rectangle.stack",
                    description: Text("Add words from a chat or the Words tab first.")
                )
            }
        }
        .navigationTitle("Flashcards")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if !started { start() }
        }
        .sensoryFeedback(.success, trigger: successTrigger)
    }

    private func cardScreen(_ card: VocabItem) -> some View {
        let front = showPortugueseFirst ? card.portuguese : card.english
        let back = showPortugueseFirst ? card.english : card.portuguese
        return VStack(spacing: 18) {
            ProgressView(value: Double(total - queue.count), total: Double(max(total, 1)))
                .tint(Theme.brand)
            HStack {
                Label("\(correct)", systemImage: "checkmark").foregroundStyle(Theme.known)
                Spacer()
                Text(practiceMode ? "Practice round" : "Due reviews")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Label("\(xp) XP", systemImage: "sparkles").foregroundStyle(Theme.brand)
            }
            .font(.subheadline.weight(.semibold))

            Spacer()

            ZStack {
                CardFace(
                    text: front,
                    caption: showPortugueseFirst ? "Português" : "English",
                    detail: nil,
                    color: Theme.deep,
                    speakText: showPortugueseFirst ? card.portuguese : nil
                )
                .opacity(flipped ? 0 : 1)
                CardFace(
                    text: back,
                    caption: showPortugueseFirst ? "English" : "Português",
                    detail: card.example,
                    color: Theme.brand,
                    speakText: card.portuguese
                )
                .opacity(flipped ? 1 : 0)
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
            }
            .rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (x: 0, y: 1, z: 0))
            .onTapGesture {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
                    flipped.toggle()
                }
            }
            .id(card.id)

            Spacer()

            if flipped {
                HStack(spacing: 12) {
                    Button {
                        grade(card, isCorrect: false)
                    } label: {
                        Label("Again", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(Theme.learning)
                    Button {
                        grade(card, isCorrect: true)
                    } label: {
                        Label("Got it", systemImage: "checkmark").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.known)
                }
                .controlSize(.large)
            } else {
                Text("Tap the card to flip it")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(height: 50)
            }
        }
        .padding()
    }

    private func start() {
        let due = vocabulary.dueItems
        practiceMode = due.isEmpty
        queue = practiceMode ? Array(vocabulary.playableItems.shuffled().prefix(10)) : due
        total = queue.count
        correct = 0
        again = 0
        xp = 0
        retried = []
        flipped = false
        finished = false
        started = true
        pickDirection()
    }

    private func pickDirection() {
        switch CardDirection(rawValue: cardDirection) ?? .mixed {
        case .portugueseFirst: showPortugueseFirst = true
        case .englishFirst: showPortugueseFirst = false
        case .mixed: showPortugueseFirst = Bool.random()
        }
    }

    private func grade(_ card: VocabItem, isCorrect: Bool) {
        if !practiceMode {
            vocabulary.review(card.id, correct: isCorrect)
        }
        let gain = isCorrect ? XP.flashcardCorrect : XP.flashcardAgain
        xp += gain
        progress.award(gain, reason: "Flashcards", toast: false)
        progress.update { $0.cardsReviewed += 1 }
        if isCorrect {
            correct += 1
            successTrigger += 1
        } else {
            again += 1
        }

        queue.removeFirst()
        // A missed card comes back once at the end of the round.
        if !isCorrect && !retried.contains(card.id) {
            retried.insert(card.id)
            queue.append(card)
            total += 1
        }
        flipped = false
        if queue.isEmpty {
            finished = true
        } else {
            pickDirection()
        }
    }
}

private struct CardFace: View {
    let text: String
    let caption: String
    let detail: String?
    let color: Color
    let speakText: String?

    var body: some View {
        VStack(spacing: 16) {
            Text(caption.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(1.5)
                .opacity(0.7)
            Text(text.isEmpty ? "(no meaning yet)" : text)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.5)
            if let detail, !detail.isEmpty {
                Text("“\(detail)”")
                    .font(.callout)
                    .italic()
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                    .opacity(0.85)
            }
            if let speakText {
                Button {
                    Speaker.shared.speak(speakText)
                } label: {
                    Image(systemName: "speaker.wave.2.fill").font(.title3)
                }
                .buttonStyle(.borderless)
                .tint(Color.white)
                .accessibilityLabel("Pronounce")
            }
        }
        .foregroundStyle(.white)
        .padding(28)
        .frame(maxWidth: .infinity, minHeight: 300)
        .background(color.gradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: color.opacity(0.35), radius: 16, y: 8)
    }
}
