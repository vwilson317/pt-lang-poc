import PapoCore
import SwiftUI
import UIKit

/// See the English, type the Portuguese. Checking is deliberately lenient: accents,
/// small typos and a different conjugation/gender/plural all count as correct.
struct TypeItView: View {
    @Environment(VocabularyStore.self) private var vocabulary
    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss

    static let roundLength = 10

    @State private var queue: [VocabItem] = []
    @State private var total = 0
    @State private var answer = ""
    @State private var verdict: MatchQuality?
    @State private var correctCount = 0
    @State private var xp = 0
    @State private var started = false
    @State private var finished = false
    @State private var successTrigger = 0
    @State private var errorTrigger = 0
    @FocusState private var fieldFocused: Bool

    var body: some View {
        Group {
            if finished {
                SessionSummaryView(
                    title: "Round done",
                    lines: [("Correct", "\(correctCount) / \(total)")],
                    xp: xp,
                    highlight: correctCount == total && total > 0 ? "Perfect round! 🎯" : nil,
                    onPlayAgain: start,
                    onDone: { dismiss() }
                )
            } else if let card = queue.first {
                questionScreen(card)
            } else {
                ContentUnavailableView(
                    "No cards yet",
                    systemImage: "keyboard",
                    description: Text("Add words with meanings first.")
                )
            }
        }
        .navigationTitle("Type it")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if !started { start() }
        }
        .sensoryFeedback(.success, trigger: successTrigger)
        .sensoryFeedback(.error, trigger: errorTrigger)
    }

    private func questionScreen(_ card: VocabItem) -> some View {
        VStack(spacing: 20) {
            ProgressView(value: Double(total - queue.count), total: Double(max(total, 1)))
                .tint(Theme.brand)
            Spacer()
            Text("How do you say…")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(card.english)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.5)

            TextField("in Portuguese", text: $answer)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.title2)
                .multilineTextAlignment(.center)
                .padding()
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .focused($fieldFocused)
                .submitLabel(.done)
                .onSubmit {
                    if verdict == nil { check(card) } else { next() }
                }
                .disabled(verdict != nil)

            if let verdict {
                feedback(verdict, card: card)
            }

            Spacer()

            if verdict == nil {
                HStack(spacing: 12) {
                    Button("I don’t know") {
                        reveal(card)
                    }
                    .buttonStyle(.bordered)
                    Button {
                        check(card)
                    } label: {
                        Text("Check").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(answer.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .controlSize(.large)
            } else {
                Button {
                    next()
                } label: {
                    Text(queue.count > 1 ? "Next" : "Finish").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
        .padding()
        .onAppear { fieldFocused = true }
    }

    private func feedback(_ verdict: MatchQuality, card: VocabItem) -> some View {
        let title: String
        let color: Color
        switch verdict {
        case .exact:
            title = "Perfeito! 🎯"
            color = Theme.known
        case .accents:
            title = "Certo! Just watch the accents:"
            color = Theme.known
        case .typo:
            title = "Close enough ✓"
            color = Theme.known
        case .otherForm:
            title = "Different form — still counts ✓"
            color = Theme.known
        case .wrong:
            title = "Not quite. It’s:"
            color = Theme.learning
        }
        return VStack(spacing: 6) {
            Text(title)
                .font(.headline)
                .foregroundStyle(color)
            if verdict != .exact {
                HStack(spacing: 8) {
                    Text(card.portuguese).font(.title3.bold())
                    Button {
                        Speaker.shared.speak(card.portuguese)
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
        .transition(.scale.combined(with: .opacity))
    }

    private func start() {
        let due = vocabulary.dueItems
        let pool = due.count >= 5 ? due : vocabulary.playableItems.shuffled()
        queue = Array(pool.prefix(Self.roundLength))
        total = queue.count
        correctCount = 0
        xp = 0
        answer = ""
        verdict = nil
        finished = false
        started = true
    }

    private func check(_ card: VocabItem) {
        guard verdict == nil else { return }
        let typed = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        let quality = LenientMatcher.grade(answer: typed, expected: card.portuguese)
        withAnimation(.spring(duration: 0.3)) {
            verdict = quality
        }
        vocabulary.review(card.id, correct: quality.isAccepted)
        progress.update { $0.cardsReviewed += 1 }
        if quality.isAccepted {
            correctCount += 1
            let gain = quality == .exact ? XP.typeItExact : XP.typeItAccepted
            xp += gain
            progress.award(gain, reason: "Type it", toast: false)
            successTrigger += 1
        } else {
            errorTrigger += 1
        }
    }

    private func reveal(_ card: VocabItem) {
        withAnimation(.spring(duration: 0.3)) {
            verdict = .wrong
        }
        vocabulary.review(card.id, correct: false)
        progress.update { $0.cardsReviewed += 1 }
        errorTrigger += 1
    }

    private func next() {
        guard !queue.isEmpty else { return }
        queue.removeFirst()
        answer = ""
        verdict = nil
        if queue.isEmpty {
            finished = true
        } else {
            fieldFocused = true
        }
    }
}
