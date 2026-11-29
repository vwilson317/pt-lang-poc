import PapoCore
import SwiftUI

/// Renders annotated text: words in your vocabulary get a colored background (green = known,
/// orange = learning); a dotted underline means a related form ("falou" when you know "falar").
/// Every word is tappable.
struct HighlightedTextView: View {
    let lines: [[DisplayUnit]]
    var onTap: ((AnnotatedWord) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(lines.indices, id: \.self) { lineIndex in
                FlowLayout(spacing: 4, lineSpacing: 4) {
                    ForEach(lines[lineIndex]) { unit in
                        DisplayUnitView(unit: unit, onTap: onTap)
                    }
                }
            }
        }
    }
}

private struct DisplayUnitView: View {
    let unit: DisplayUnit
    let onTap: ((AnnotatedWord) -> Void)?

    var body: some View {
        HStack(spacing: 0) {
            if !unit.leading.isEmpty {
                Text(unit.leading)
            }
            if let word = unit.word {
                wordView(word)
            }
            if !unit.trailing.isEmpty {
                Text(unit.trailing)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if let word = unit.word {
                onTap?(word)
            }
        }
    }

    @ViewBuilder
    private func wordView(_ word: AnnotatedWord) -> some View {
        if let color = Theme.color(for: word.highlight) {
            Text(word.text)
                .underline(word.isFamilyMatch, pattern: .dot, color: color)
                .padding(.horizontal, 3)
                .background(
                    color.opacity(word.isFamilyMatch ? 0.14 : 0.3),
                    in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                )
        } else {
            Text(word.text)
        }
    }
}

/// Small key explaining the highlight colors.
struct HighlightLegend: View {
    var body: some View {
        HStack(spacing: 14) {
            legendItem("known", color: Theme.known, dotted: false)
            legendItem("learning", color: Theme.learning, dotted: false)
            legendItem("related form", color: Theme.learning, dotted: true)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func legendItem(_ title: String, color: Color, dotted: Bool) -> some View {
        Text(title)
            .underline(dotted, pattern: .dot, color: color)
            .padding(.horizontal, 4)
            .background(color.opacity(dotted ? 0.14 : 0.3), in: RoundedRectangle(cornerRadius: 4))
    }
}
