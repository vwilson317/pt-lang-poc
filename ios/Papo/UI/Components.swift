import PapoCore
import SwiftUI
import UIKit

/// "+10 XP" capsule that slides in from the top.
struct XPToastOverlay: View {
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        ZStack {
            if let award = progress.lastAward {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                    Text("+\(award.amount) XP").fontWeight(.bold)
                    Text(award.reason).foregroundStyle(.white.opacity(0.85))
                }
                .font(.subheadline)
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Theme.gradient, in: Capsule())
                .shadow(color: .black.opacity(0.2), radius: 6, y: 3)
                .padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
                .task(id: award.id) {
                    try? await Task.sleep(for: .seconds(1.8))
                    if progress.lastAward?.id == award.id {
                        progress.lastAward = nil
                    }
                }
            }
        }
        .animation(.spring(duration: 0.35), value: progress.lastAward)
        .allowsHitTesting(false)
    }
}

struct StatusPill: View {
    let status: VocabStatus

    var body: some View {
        Text(Theme.label(for: status))
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(Theme.color(for: status))
            .background(Theme.color(for: status).opacity(0.15), in: Capsule())
    }
}

/// Leitner box as filled dots (●●●○○).
struct BoxDots: View {
    let box: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...Leitner.maxBox, id: \.self) { index in
                Circle()
                    .fill(index <= box ? Theme.brand : Color.secondary.opacity(0.25))
                    .frame(width: 5, height: 5)
            }
        }
        .accessibilityLabel("Box \(box) of \(Leitner.maxBox)")
    }
}

struct ModeCard: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let color: Color
    var badge: String?

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(color.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            if let badge {
                Text(badge)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Theme.brand, in: Capsule())
            }
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(Rectangle())
    }
}

/// End-of-round screen shared by the games.
struct SessionSummaryView: View {
    let title: String
    let lines: [(String, String)]
    let xp: Int
    var highlight: String?
    let onPlayAgain: () -> Void
    let onDone: () -> Void

    @State private var appeared = false

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Text("🎉").font(.system(size: 72)).scaleEffect(appeared ? 1 : 0.3)
            Text(title).font(.largeTitle.bold())
            if let highlight {
                Text(highlight).font(.headline).foregroundStyle(Theme.brand)
            }
            VStack(spacing: 8) {
                ForEach(lines.indices, id: \.self) { index in
                    HStack {
                        Text(lines[index].0).foregroundStyle(.secondary)
                        Spacer()
                        Text(lines[index].1).fontWeight(.semibold).monospacedDigit()
                    }
                }
            }
            .padding()
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
            Text("+\(xp) XP")
                .font(.title.bold())
                .foregroundStyle(Theme.gradient)
            Spacer()
            VStack(spacing: 10) {
                Button(action: onPlayAgain) {
                    Text("Play again").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                Button("Done", action: onDone)
                    .controlSize(.large)
            }
        }
        .padding()
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.5)) { appeared = true }
        }
    }
}
