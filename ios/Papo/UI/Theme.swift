import PapoCore
import SwiftUI

/// Colors follow the existing "Violet Pulse" palette from style.md.
enum Theme {
    static let deep = Color(red: 0x46 / 255, green: 0x29 / 255, blue: 0x64 / 255)
    static let brand = Color(red: 0x9C / 255, green: 0x54 / 255, blue: 0xD5 / 255)
    static let cyan = Color(red: 0x5E / 255, green: 0xE2 / 255, blue: 0xF0 / 255)

    /// Highlight for words you know.
    static let known = Color.green
    /// Highlight for words you're learning.
    static let learning = Color.orange
    /// Highlight for Portuguese words you typed yourself.
    static let typed = cyan

    static let gradient = LinearGradient(
        colors: [deep, brand, cyan],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static func color(for highlight: Highlight) -> Color? {
        switch highlight {
        case .plain: return nil
        case .known: return known
        case .learning: return learning
        }
    }

    static func color(for status: VocabStatus) -> Color {
        switch status {
        case .new: return brand
        case .learning: return learning
        case .known: return known
        }
    }

    static func label(for status: VocabStatus) -> String {
        switch status {
        case .new: return "New"
        case .learning: return "Learning"
        case .known: return "Known"
        }
    }
}
