//
//  ScanResultsStateUI.swift
//  AIscend
//

import SwiftUI

struct ScanResultsLoadingState: View {
    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.large) {
            Spacer(minLength: 0)

            CendiView(mood: .scanning, size: 150, state: .thinking, isInteractive: false)

            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                Text("Preparing your results")
                    .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)
                Text("Lining up your scores and pages…")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            }

            AIscendSkeletonCard(cornerRadius: 26) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    AIscendSkeletonLine(width: 160, height: 14)
                    AIscendSkeletonLine(height: 11)
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        ForEach(0..<3, id: \.self) { _ in
                            AIscendSkeletonBlock(cornerRadius: 16)
                                .frame(maxWidth: .infinity)
                                .frame(height: 56)
                        }
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(AIscendTheme.Spacing.screenInset)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preparing your scan results")
    }
}

struct ScanResultsEmptyState: View {
    let onOpenScan: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            AIscendBadge(
                title: "No scan found",
                symbol: "viewfinder.circle.fill",
                style: .neutral
            )

            AIscendSectionHeader(
                title: "No scan result is ready right now",
                subtitle: "Run a fresh capture to open the full AIscend reveal flow and unlock the latest result sequence."
            )

            Button(action: onOpenScan) {
                AIscendButtonLabel(title: "Go To Scan", leadingSymbol: "camera.aperture")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
        }
        .frame(maxWidth: 460, alignment: .leading)
        .padding(AIscendTheme.Spacing.xLarge)
        .aiscendChatGlassCard(cornerRadius: 30, glowOpacity: 0.10)
        .padding(AIscendTheme.Spacing.screenInset)
    }
}
