//
//  RatingsLoadingViews.swift
//  AIscend
//

import SwiftUI

struct RatingsSummarySkeleton: View {
    var includesChart = false

    var body: some View {
        AIscendSkeletonCard(cornerRadius: 28) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        AIscendSkeletonLine(width: 138, height: 11)
                        AIscendSkeletonLine(width: 106, height: 38)
                    }
                    Spacer()
                    AIscendSkeletonLine(width: 94, height: 28)
                }

                HStack(spacing: AIscendTheme.Spacing.small) {
                    AIscendSkeletonBlock(cornerRadius: 18)
                        .frame(maxWidth: .infinity)
                        .frame(height: 58)
                    AIscendSkeletonBlock(cornerRadius: 18)
                        .frame(maxWidth: .infinity)
                        .frame(height: 58)
                }

                if includesChart {
                    AIscendSkeletonBlock(cornerRadius: 20)
                        .frame(maxWidth: .infinity)
                        .frame(height: 190)
                } else {
                    AIscendSkeletonLine(height: 11)
                    AIscendSkeletonLine(width: 226, height: 11)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading Ratings summary")
    }
}

struct RatingsDashboardSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            RatingsSummarySkeleton()

            LazyVGrid(
                columns: [GridItem(.flexible()), GridItem(.flexible())],
                spacing: AIscendTheme.Spacing.small
            ) {
                ForEach(0..<4, id: \.self) { index in
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        AIscendSkeletonLine(width: index.isMultiple(of: 2) ? 72 : 92, height: 10)
                        AIscendSkeletonLine(width: 94, height: 24)
                    }
                    .padding(AIscendTheme.Spacing.medium)
                    .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                            .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.78))
                    )
                }
            }

            AIscendSkeletonCard {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    AIscendSkeletonLine(width: 142, height: 16)
                    AIscendSkeletonBlock(cornerRadius: 20)
                        .frame(maxWidth: .infinity)
                        .frame(height: 190)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading your Ratings dashboard")
    }
}
