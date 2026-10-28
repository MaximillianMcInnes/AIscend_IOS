import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

enum RatingsFeatureAvailability {
    static let rankingsEnabled = false
}

private enum RatingsMainTab: String, CaseIterable, Identifiable {
    case rate
    case photo

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rate: "Rate"
        case .photo: "My Photo"
        }
    }

    var symbol: String {
        switch self {
        case .rate: "rectangle.split.2x1"
        case .photo: "person.crop.rectangle"
        }
    }
}

struct RatingsView: View {
    @State private var selectedTab: RatingsMainTab = .rate
    @State private var battleModel = RatingsBattleViewModel()
    @State private var photoModel = RatingsPhotoManagerViewModel()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ratingsNavigation
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, 8)
                .background(AIscendTheme.Colors.appBackground)

                RatingsBrandPill()
                    .padding(.top, AIscendTheme.Spacing.xSmall)
                    .padding(.bottom, AIscendTheme.Spacing.small)

                selectedContent
                    .id(selectedTab)
            }
            .background(AIscendBackdrop())
        }
        .accessibilityIdentifier("ratings-root-tabs")
    }

    private var ratingsNavigation: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            tabButton(.rate)

            Button(action: {}) {
                VStack(spacing: 2) {
                    Label("Ranking", systemImage: "trophy.fill")
                        .font(.caption.weight(.semibold))
                    Text("Coming Soon")
                        .font(.caption2.weight(.bold))
                }
                .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.plain)
            .foregroundStyle(AIscendTheme.Colors.textMuted)
            .background(AIscendTheme.Colors.surfaceMuted.opacity(0.72), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
            .disabled(!RatingsFeatureAvailability.rankingsEnabled)
            .accessibilityLabel("Ranking, coming soon")
            .accessibilityHint("This feature is not currently available")
            .accessibilityIdentifier("ratings-ranking-coming-soon")

            tabButton(.photo)
        }
        .accessibilityElement(children: .contain)
    }

    private func tabButton(_ tab: RatingsMainTab) -> some View {
        let isSelected = selectedTab == tab
        return Button {
            selectedTab = tab
            #if canImport(UIKit)
            UISelectionFeedbackGenerator().selectionChanged()
            #endif
        } label: {
            Label(tab.title, systemImage: tab.symbol)
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundStyle(isSelected ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
                .background(isSelected ? AIscendTheme.Colors.accentPrimary.opacity(0.30) : Color.clear, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("ratings-tab-\(tab.rawValue)")
    }

    @ViewBuilder
    private var selectedContent: some View {
        switch selectedTab {
        case .rate:
            RatingsBattleView(model: battleModel)
        case .photo:
            RatingsPhotoManagerView(model: photoModel)
        }
    }
}

struct RatingsBrandPill: View {
    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            AIscendBrandMark(size: 28, showsWordmark: false)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text("AISCEND")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .tracking(1.25)
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)

                Text("AIscend.co.uk")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .tracking(0.3)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .accessibilityLabel("AIscend dot co dot UK")
                    .accessibilityIdentifier("ratings-brand-watermark")
            }
            .fixedSize(horizontal: true, vertical: true)
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .fixedSize(horizontal: true, vertical: true)
        .background(
            Capsule(style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.88))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}
