import Foundation
import Observation
import PapoCore

struct XPAward: Identifiable, Equatable {
    let id = UUID()
    let amount: Int
    let reason: String
}

/// XP, level and streak, stored in Documents/progress.json.
@MainActor
@Observable
final class ProgressStore {
    static let fileName = "progress.json"

    private(set) var progress: GameProgress
    /// Drives the "+10 XP" toast.
    var lastAward: XPAward?

    init() {
        progress = (try? FileStore.load(GameProgress.self, from: Self.fileName)) ?? GameProgress()
    }

    /// Adds XP. Games pass `toast: false` (they show their own score); a level-up always toasts.
    func award(_ amount: Int, reason: String, toast: Bool = true) {
        guard amount > 0 else { return }
        let levelBefore = progress.level
        progress.award(amount)
        if progress.level > levelBefore {
            lastAward = XPAward(amount: amount, reason: "Level \(progress.level) · \(GameProgress.title(forLevel: progress.level))!")
        } else if toast {
            lastAward = XPAward(amount: amount, reason: reason)
        }
        save()
    }

    func update(_ change: (inout GameProgress) -> Void) {
        change(&progress)
        save()
    }

    func reset() {
        progress = GameProgress()
        save()
    }

    private func save() {
        try? FileStore.save(progress, to: Self.fileName)
    }
}
