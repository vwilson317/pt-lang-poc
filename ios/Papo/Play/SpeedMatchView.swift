import Combine
import PapoCore
import SwiftUI

/// 60-second multiple choice blitz. Consecutive right answers build a combo that
/// multiplies the points (×2 after 3, up to ×4).
struct SpeedMatchView: View {
    @Environment(VocabularyStore.self) private var vocabulary
    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss

    static let roundSeconds = 60

    enum Phase {
        case ready, playing, finished
    }

    struct Question: Equatable {
        let itemID: UUID
        let prompt: String
        let answer: String
        let options: [String]
    }

    @State private var phase: Phase = .ready
    @State private var timeLeft = SpeedMatchView.roundSeconds
    @State private var score = 0
    @State private var combo = 0
    @State private var bestCombo = 0
    @State private var answered = 0
    @State private var rightCount = 0
    @State private var question: Question?
    @State private var picked: String?
    @State private var lastGain: Int?
    @State private var newBest = false
    @State private var successTrigger = 0
    @State private var errorTrigger = 0

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            switch phase {
            case .ready:
                readyScreen
            case .playing:
                playingScreen
            case .finished:
                SessionSummaryView(
                    title: "Time!",
                    lines: [
                        ("Correct", "\(rightCount) / \(answered)"),
                        ("Best combo", "×\(bestCombo)"),
                        ("Score", "\(score)"),
                    ],
                    xp: score,
                    highlight: newBest ? "New personal best! 🏆" : "Personal best: \(progress.progress.bestSpeedMatch)",
                    onPlayAgain: start,
                    onDone: { dismiss() }
                )
            }
        }
        .navigationTitle("Speed match")
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(timer) { _ in
            tick()
        }
        .sensoryFeedback(.success, trigger: successTrigger)
        .sensoryFeedback(.error, trigger: errorTrigger)
    }

    private var readyScreen: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "bolt.fill")
                .font(.system(size: 64))
                .foregroundStyle(Color.orange.gradient)
            Text("Speed match").font(.largeTitle.bold())
            Text("Pick the right meaning as fast as you can.\nThree in a row doubles your points — up to ×4.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                start()
            } label: {
                Text("Start").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding()
    }

    private var playingScreen: some View {
        VStack(spacing: 22) {
            HStack {
                Label("\(timeLeft)s", systemImage: "timer")
                    .foregroundStyle(timeLeft <= 10 ? Color.red : Color.primary)
                Spacer()
                if combo >= 3 {
                    Text("×\(XP.comboMultiplier(combo)) combo")
                        .foregroundStyle(.orange)
                        .transition(.scale)
                }
                Spacer()
                Text("\(score) pts").foregroundStyle(Theme.brand)
            }
            .font(.headline.monospacedDigit())

            ProgressView(value: Double(timeLeft), total: Double(Self.roundSeconds))
                .tint(timeLeft <= 10 ? Color.red : Theme.brand)

            Spacer()

            if let question {
                VStack(spacing: 8) {
                    Text(question.prompt)
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.5)
                    if let lastGain, picked != nil, picked == question.answer {
                        Text("+\(lastGain)")
                            .font(.headline)
                            .foregroundStyle(Theme.known)
                    }
                }
                .frame(minHeight: 110)

                VStack(spacing: 10) {
                    ForEach(question.options, id: \.self) { option in
                        Button {
                            choose(option)
                        } label: {
                            Text(option)
                                .font(.title3.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(.bordered)
                        .tint(tint(for: option, in: question))
                        .allowsHitTesting(picked == nil)
                    }
                }
            } else {
                Text("Add at least two words with meanings to play.")
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding()
        .animation(.spring(duration: 0.25), value: combo)
    }

    private func tint(for option: String, in question: Question) -> Color {
        guard let picked else { return Theme.brand }
        if option == question.answer { return Theme.known }
        if option == picked { return .red }
        return .gray
    }

    private func start() {
        timeLeft = Self.roundSeconds
        score = 0
        combo = 0
        bestCombo = 0
        answered = 0
        rightCount = 0
        picked = nil
        lastGain = nil
        newBest = false
        question = makeQuestion(excluding: nil)
        phase = .playing
    }

    private func tick() {
        guard phase == .playing else { return }
        if timeLeft > 0 { timeLeft -= 1 }
        if timeLeft == 0 { finish() }
    }

    private func finish() {
        phase = .finished
        let finalScore = score
        newBest = finalScore > progress.progress.bestSpeedMatch
        if newBest {
            progress.update { $0.bestSpeedMatch = finalScore }
        }
        progress.award(finalScore, reason: "Speed match", toast: false)
    }

    private func choose(_ option: String) {
        guard picked == nil, phase == .playing, let question else { return }
        picked = option
        answered += 1
        let isRight = option == question.answer
        if isRight {
            combo += 1
            bestCombo = max(bestCombo, combo)
            rightCount += 1
            let gain = XP.speedMatchCorrect * XP.comboMultiplier(combo)
            score += gain
            lastGain = gain
            successTrigger += 1
        } else {
            combo = 0
            lastGain = nil
            errorTrigger += 1
        }
        let previous = question.itemID
        Task {
            try? await Task.sleep(for: .milliseconds(isRight ? 300 : 900))
            guard phase == .playing else { return }
            picked = nil
            self.question = makeQuestion(excluding: previous)
        }
    }

    private func makeQuestion(excluding previous: UUID?) -> Question? {
        let pool = vocabulary.playableItems
        guard pool.count >= 2 else { return nil }
        let candidates = pool.filter { $0.id != previous }
        guard let item = (candidates.isEmpty ? pool : candidates).randomElement() else { return nil }

        let primary = TextNormalizer.primaryMeaning(item.english)
        let answer = primary.isEmpty ? item.english : primary
        var options = [answer]
        var seen: Set<String> = [answer.lowercased()]

        for other in pool.shuffled() where options.count < 4 {
            let meaning = TextNormalizer.primaryMeaning(other.english)
            guard !meaning.isEmpty, seen.insert(meaning.lowercased()).inserted else { continue }
            options.append(meaning)
        }
        // Small decks borrow distractors from the bundled glossary.
        for entry in vocabulary.lexicon.entries.shuffled().prefix(80) where options.count < 4 {
            let meaning = TextNormalizer.primaryMeaning(entry.en)
            guard !meaning.isEmpty, seen.insert(meaning.lowercased()).inserted else { continue }
            options.append(meaning)
        }
        return Question(itemID: item.id, prompt: item.portuguese, answer: answer, options: options.shuffled())
    }
}
