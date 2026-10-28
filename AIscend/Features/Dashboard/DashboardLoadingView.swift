//
//  DashboardLoadingView.swift
//  AIscend
//

import SwiftUI

struct DashboardLoadingView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            header
            streakCard
            scoreGrid
            referralCard
            trendCard
            quickActions
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading your dashboard")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                AIscendSkeletonLine(width: 104, height: 12)
                AIscendSkeletonLine(width: 236, height: 30)
                AIscendSkeletonLine(width: 176, height: 13)
            }

            Spacer(minLength: AIscendTheme.Spacing.medium)

            AIscendSkeletonBlock(cornerRadius: 24)
                .frame(width: 48, height: 48)
        }
    }

    private var streakCard: some View {
        AIscendSkeletonCard {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                AIscendSkeletonBlock(cornerRadius: 26)
                    .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    AIscendSkeletonLine(width: 136, height: 15)
                    AIscendSkeletonLine(height: 11)
                }

                Spacer(minLength: AIscendTheme.Spacing.small)
                AIscendSkeletonLine(width: 52, height: 26)
            }
        }
    }

    private var scoreGrid: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 150), spacing: AIscendTheme.Spacing.small)],
            spacing: AIscendTheme.Spacing.small
        ) {
            ForEach(0..<2, id: \.self) { index in
                AIscendSkeletonCard(cornerRadius: 24) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                        HStack {
                            AIscendSkeletonBlock(cornerRadius: 18)
                                .frame(width: 36, height: 36)
                            Spacer()
                            AIscendSkeletonLine(width: 54, height: 11)
                        }
                        AIscendSkeletonLine(width: index == 0 ? 86 : 110, height: 30)
                        AIscendSkeletonLine(height: 11)
                    }
                }
            }
        }
    }

    private var referralCard: some View {
        AIscendSkeletonCard {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                AIscendSkeletonBlock(cornerRadius: 26)
                    .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    AIscendSkeletonLine(width: 138, height: 16)
                    AIscendSkeletonLine(width: 210, height: 11)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var trendCard: some View {
        AIscendSkeletonCard(cornerRadius: 28) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        AIscendSkeletonLine(width: 94, height: 11)
                        AIscendSkeletonLine(width: 184, height: 20)
                    }
                    Spacer()
                    AIscendSkeletonLine(width: 52, height: 28)
                }
                AIscendSkeletonBlock(cornerRadius: 22)
                    .frame(maxWidth: .infinity)
                    .frame(height: 220)
            }
        }
    }

    private var quickActions: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 150), spacing: AIscendTheme.Spacing.small)],
            spacing: AIscendTheme.Spacing.small
        ) {
            ForEach(0..<4, id: \.self) { index in
                HStack(spacing: AIscendTheme.Spacing.small) {
                    AIscendSkeletonBlock(cornerRadius: 18)
                        .frame(width: 36, height: 36)
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        AIscendSkeletonLine(width: index.isMultiple(of: 2) ? 82 : 104, height: 13)
                        AIscendSkeletonLine(width: 66, height: 10)
                    }
                    Spacer(minLength: 0)
                }
                .padding(AIscendTheme.Spacing.medium)
                .frame(minHeight: 76)
                .background(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                        .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.80))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                        .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                )
            }
        }
    }
}
