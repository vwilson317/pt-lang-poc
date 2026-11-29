import Foundation

/// XP rewards. Kept in one place so the game feels consistent.
public enum XP {
    public static let flashcardCorrect = 10
    public static let flashcardAgain = 2
    public static let speedMatchCorrect = 5
    public static let typeItExact = 15
    public static let typeItAccepted = 10
    public static let replyBase = 5
    public static let replyPerKeptWord = 5
    public static let replyPerAttemptedWord = 2
    public static let replyAllPortugueseBonus = 10
    public static let addWord = 1

    /// ×1, ×2 after 3 in a row, ×3 after 6, ×4 after 9.
    public static func comboMultiplier(_ streak: Int) -> Int {
        min(1 + max(streak, 0) / 3, 4)
    }

    /// XP for translating a reply: rewards every Portuguese word the user tried.
    public static func reply(kept: Int, changed: Int, allPortuguese: Bool) -> Int {
        replyBase + kept * replyPerKeptWord + changed * replyPerAttemptedWord + (allPortuguese ? replyAllPortugueseBonus : 0)
    }
}

/// Levels, daily streak and lifetime stats. Stored in Documents/progress.json.
public struct GameProgress: Codable, Equatable, Sendable {
    public var xp: Int = 0
    public var streak: Int = 0
    public var bestStreak: Int = 0
    /// "yyyy-MM-dd" of the last day with any XP.
    public var lastActiveDay: String?
    public var xpOnLastActiveDay: Int = 0
    public var dailyGoal: Int = 50
    public var bestSpeedMatch: Int = 0
    public var cardsReviewed: Int = 0
    public var repliesWritten: Int = 0
    public var portugueseWordsUsed: Int = 0

    public init() {}

    // MARK: Levels

    /// XP needed to go from `level` to `level + 1`: 100, 150, 200, ...
    public static func xpToAdvance(from level: Int) -> Int { 100 + 50 * (max(level, 1) - 1) }

    public var level: Int { levelInfo.level }
    /// XP earned inside the current level and the size of the level.
    public var levelProgress: (current: Int, needed: Int) { (levelInfo.into, levelInfo.needed) }

    private var levelInfo: (level: Int, into: Int, needed: Int) {
        var level = 1
        var remaining = max(xp, 0)
        while remaining >= Self.xpToAdvance(from: level) {
            remaining -= Self.xpToAdvance(from: level)
            level += 1
        }
        return (level, remaining, Self.xpToAdvance(from: level))
    }

    public static func title(forLevel level: Int) -> String {
        switch level {
        case ..<3: return "Turista"
        case 3..<6: return "Gringo curioso"
        case 6..<10: return "Bom de papo"
        case 10..<15: return "Quase carioca"
        default: return "Fluente"
        }
    }

    // MARK: Streaks

    /// Adds XP, extending the streak if yesterday (or today) was active.
    public mutating func award(_ amount: Int, now: Date = Date(), calendar: Calendar = .current) {
        guard amount > 0 else { return }
        let today = Self.dayKey(now, calendar: calendar)
        if lastActiveDay == today {
            xpOnLastActiveDay += amount
        } else {
            let yesterday = calendar.date(byAdding: .day, value: -1, to: now).map { Self.dayKey($0, calendar: calendar) }
            streak = (lastActiveDay != nil && lastActiveDay == yesterday) ? streak + 1 : 1
            xpOnLastActiveDay = amount
            lastActiveDay = today
        }
        bestStreak = max(bestStreak, streak)
        xp += amount
    }

    /// Streak as of `now`: 0 once a full day has been missed.
    public func currentStreak(now: Date = Date(), calendar: Calendar = .current) -> Int {
        guard let last = lastActiveDay else { return 0 }
        let today = Self.dayKey(now, calendar: calendar)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now).map { Self.dayKey($0, calendar: calendar) }
        return (last == today || last == yesterday) ? streak : 0
    }

    public func xpToday(now: Date = Date(), calendar: Calendar = .current) -> Int {
        lastActiveDay == Self.dayKey(now, calendar: calendar) ? xpOnLastActiveDay : 0
    }

    public static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    // MARK: Codable (tolerant of missing keys so new fields never break old files)

    enum CodingKeys: String, CodingKey {
        case xp, streak, bestStreak, lastActiveDay, xpOnLastActiveDay, dailyGoal, bestSpeedMatch
        case cardsReviewed, repliesWritten, portugueseWordsUsed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func int(_ key: CodingKeys, _ fallback: Int = 0) -> Int {
            (try? c.decodeIfPresent(Int.self, forKey: key)) ?? fallback
        }
        xp = int(.xp)
        streak = int(.streak)
        bestStreak = int(.bestStreak)
        lastActiveDay = try? c.decodeIfPresent(String.self, forKey: .lastActiveDay)
        xpOnLastActiveDay = int(.xpOnLastActiveDay)
        dailyGoal = int(.dailyGoal, 50)
        bestSpeedMatch = int(.bestSpeedMatch)
        cardsReviewed = int(.cardsReviewed)
        repliesWritten = int(.repliesWritten)
        portugueseWordsUsed = int(.portugueseWordsUsed)
    }
}
