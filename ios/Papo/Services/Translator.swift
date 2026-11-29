import Foundation
import Observation
import SwiftUI
import Translation

/// Apple's on-device Translation framework (iOS 18+). After the English and Portuguese
/// models are downloaded once, translation runs fully offline. Sessions only come from the
/// `.translationTask` modifier, so `TranslationHost` (attached to the root view) keeps one
/// session per direction alive and hands it to this object.
///
/// Every call returns nil when Apple translation isn't usable (models not downloaded and no
/// network, the Simulator, the user declined the download); callers fall back to the
/// bundled dictionary.
@MainActor
@Observable
final class Translator {
    enum Direction: Hashable {
        case toPortuguese, toEnglish
    }

    enum Availability: Equatable {
        case checking, installed, needsDownload, unsupported
    }

    /// Apple's Translation framework only runs on real devices; in the Simulator it shows a
    /// blocking "not supported" sheet, so Papo goes straight to its dictionary fallback there.
    #if targetEnvironment(simulator)
    static let isSupportedOnThisDevice = false
    #else
    static let isSupportedOnThisDevice = true
    #endif

    static let english = Locale.Language(identifier: "en")
    static let portuguese = Locale.Language(identifier: "pt-BR")

    var toPortugueseConfiguration: TranslationSession.Configuration?
    var toEnglishConfiguration: TranslationSession.Configuration?
    private(set) var availability: Availability = .checking
    private(set) var isPreparing = false
    @ObservationIgnored private var sessions: [Direction: TranslationSession] = [:]

    init() {
        toPortugueseConfiguration = TranslationSession.Configuration(source: Self.english, target: Self.portuguese)
        toEnglishConfiguration = TranslationSession.Configuration(source: Self.portuguese, target: Self.english)
    }

    /// Called from the `.translationTask` closure; keeps the session usable until the task ends.
    func attach(_ session: TranslationSession, for direction: Direction) async {
        sessions[direction] = session
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(3600))
        }
        if sessions[direction] === session {
            sessions[direction] = nil
        }
    }

    func refreshAvailability() async {
        guard Self.isSupportedOnThisDevice else {
            availability = .unsupported
            return
        }
        let status = await LanguageAvailability().status(from: Self.english, to: Self.portuguese)
        switch status {
        case .installed: availability = .installed
        case .supported: availability = .needsDownload
        case .unsupported: availability = .unsupported
        @unknown default: availability = .needsDownload
        }
    }

    func translate(_ text: String, _ direction: Direction) async -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isSupportedOnThisDevice, !trimmed.isEmpty, availability != .unsupported else { return nil }
        guard let session = await session(for: direction) else { return nil }
        do {
            let response = try await session.translate(trimmed)
            return response.targetText
        } catch {
            return nil
        }
    }

    /// Asks the system to download both language models so everything works offline.
    func prepareOfflineLanguages() async {
        guard Self.isSupportedOnThisDevice else { return }
        isPreparing = true
        for direction in [Direction.toPortuguese, Direction.toEnglish] {
            if let session = await session(for: direction) {
                try? await session.prepareTranslation()
            }
        }
        await refreshAvailability()
        isPreparing = false
    }

    private func session(for direction: Direction) async -> TranslationSession? {
        for _ in 0..<20 {
            if let session = sessions[direction] { return session }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return sessions[direction]
    }
}

/// Invisible view that owns the translation sessions. Lives behind the TabView.
struct TranslationHost: View {
    @Environment(Translator.self) private var translator

    var body: some View {
        let translator = self.translator
        ZStack {
            Color.clear
                .translationTask(translator.toPortugueseConfiguration) { [translator] session in
                    await translator.attach(session, for: .toPortuguese)
                }
            Color.clear
                .translationTask(translator.toEnglishConfiguration) { [translator] session in
                    await translator.attach(session, for: .toEnglish)
                }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
