//
//  HomeWidgetsCard.swift
//  AIscend
//
//  Home tab prompt for the Home Screen widgets, which were otherwise only reachable
//  from More → settings. Shows two real widget previews and opens the gallery. The
//  Home tab hides it once an AIscend widget is installed; "Not now" hides it for a week.
//

import SwiftUI
import WidgetKit

struct HomeWidgetsCard: View {
    let isPremium: Bool
    let onOpen: () -> Void

    @AppStorage("aiscend.home.widgetsCard.snoozedUntil") private var snoozedUntil: Double = 0

    private static let snoozeInterval: TimeInterval = 7 * 24 * 60 * 60
    private let sample = AIscendWidgetSnapshot.preview(isPremium: true)

    /// Whether any AIscend widget is on the Home or Lock Screen. The caller checks this
    /// before showing the card: an empty view never runs its own `.task`, so the card
    /// cannot ask for itself while hidden.
    static func isAnyWidgetInstalled() async -> Bool {
        if ProcessInfo.processInfo.arguments.contains("--uitest-show-widgets-card") { return false }
        let configurations = (try? await WidgetCenter.shared.currentConfigurations()) ?? []
        return !configurations.isEmpty
    }

    var body: some View {
        if Date.now.timeIntervalSince1970 >= snoozedUntil {
            card
                .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("HOME SCREEN WIDGETS")
                        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                    Text("Keep your glow-up in sight")
                        .font(.system(size: 19, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text("Your routine, streak and water on your Home Screen. No need to open the app.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button {
                    withAnimation(.smooth(duration: 0.3)) {
                        snoozedUntil = Date.now.addingTimeInterval(Self.snoozeInterval).timeIntervalSince1970
                    }
                    AnalyticsManager.logRaw("home_widgets_card_snoozed", parameters: ["app_area": "home"])
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.white.opacity(0.06)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Not now")
            }

            Button(action: open) {
                VStack(spacing: AIscendTheme.Spacing.medium) {
                    HStack(spacing: 14) {
                        WidgetPreviewFrame(family: .systemSmall) {
                            RoutineProgressWidgetView(snapshot: sample, family: .systemSmall)
                        }
                        WidgetPreviewFrame(family: .systemSmall) {
                            StreakCheckInWidgetView(snapshot: sample, family: .systemSmall)
                        }
                    }

                    HStack(spacing: 6) {
                        Image(systemName: "square.grid.2x2.fill")
                            .font(.system(size: 13, weight: .bold))
                        Text(isPremium ? "Add a widget" : "See all 9 widgets")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .padding(.horizontal, AIscendTheme.Spacing.medium)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                            .fill(Color.white.opacity(0.06))
                    )
                }
            }
            .buttonStyle(PressableScaleButtonStyle())
            .accessibilityHint("Shows the Home Screen widgets and how to add one")
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel()
        .accessibilityIdentifier("home-widgets-card")
    }

    private func open() {
        AIscendHaptics.softImpact()
        AnalyticsManager.logRaw("home_widgets_card_opened", parameters: ["app_area": "home"])
        onOpen()
    }
}
