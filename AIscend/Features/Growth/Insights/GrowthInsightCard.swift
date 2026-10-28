//
//  GrowthInsightCard.swift
//  AIscend
//

import SwiftUI

struct GrowthInsightCard: View {
    let insight: GrowthInsight
    let onNextAction: () -> Void
    let onDismiss: (_ hideCategory: Bool) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isRevealed = false

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top) {
                Label("AIscend noticed something", systemImage: "sparkles")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Spacer()
                Menu {
                    Button("Dismiss") { onDismiss(false) }
                    Button("Hide \(categoryTitle) insights") { onDismiss(true) }
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Insight options")
            }

            if isRevealed {
                VStack(alignment: .leading, spacing: 8) {
                    Text(insight.title)
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(insight.detail)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Use this in Today's Next Move", action: onNextAction)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            } else {
                Button {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { isRevealed = true }
                    GrowthAnalytics.log(.insightRevealed, ["insight_id": insight.id, "category": insight.category.rawValue])
                } label: {
                    AIscendButtonLabel(title: "Reveal Insight", leadingSymbol: "sparkles", trailingSymbol: "chevron.down")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
        .accessibilityElement(children: .contain)
    }

    private var categoryTitle: String {
        insight.category.rawValue.replacingOccurrences(of: "_", with: " ").capitalized
    }
}
