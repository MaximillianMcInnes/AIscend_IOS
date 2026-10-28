//
//  WidgetGalleryView.swift
//  AIscend
//
//  In-app showcase of every Home Screen widget, rendered with the real widget
//  views (AIscendShared/WidgetUI) and sample data, plus how-to-add steps and an
//  unlock CTA for free users.
//

import SwiftUI
import WidgetKit

struct WidgetGalleryView: View {
    let isPremium: Bool
    let onUnlock: () -> Void
    let onDismiss: () -> Void

    private struct GalleryItem: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let family: WidgetFamily
        let isPremium: Bool
        let content: (AIscendWidgetSnapshot, WidgetFamily) -> AnyView
    }

    /// Sample data, always unlocked so free users can see what they'd get.
    private let sample = AIscendWidgetSnapshot.preview(isPremium: true)

    private var items: [GalleryItem] {
        [
            GalleryItem(id: "scan", title: "Scan Progress", subtitle: "% of potential, deltas and your next rescan", family: .systemMedium, isPremium: true) {
                AnyView(ScanProgressWidgetView(snapshot: $0, family: $1))
            },
            GalleryItem(id: "trend", title: "Score Trend", subtitle: "Scan history with a 30-day projected score", family: .systemLarge, isPremium: true) {
                AnyView(ScanTrendWidgetView(snapshot: $0, family: $1))
            },
            GalleryItem(id: "steps", title: "Steps & Streak", subtitle: "Streak, this week's check-ins and steps", family: .systemMedium, isPremium: true) {
                AnyView(StepsStreakWidgetView(snapshot: $0, family: $1))
            },
            GalleryItem(id: "stack", title: "Daily Stack", subtitle: "Routine, water and steps in one glance", family: .systemMedium, isPremium: true) {
                AnyView(DailyStackWidgetView(snapshot: $0, family: $1))
            },
            GalleryItem(id: "grid", title: "Consistency Grid", subtitle: "20 weeks of check-ins as a heatmap", family: .systemMedium, isPremium: true) {
                AnyView(ConsistencyGridWidgetView(snapshot: $0, family: $1))
            },
            GalleryItem(id: "health", title: "Health Stat", subtitle: "Steps, sleep, energy or weight", family: .systemSmall, isPremium: true) {
                AnyView(HealthStatWidgetView(snapshot: $0, family: $1, metric: .sleep))
            },
            GalleryItem(id: "routine", title: "Routine Progress", subtitle: "Today's completion ring", family: .systemSmall, isPremium: false) {
                AnyView(RoutineProgressWidgetView(snapshot: $0, family: $1))
            },
            GalleryItem(id: "water", title: "Water & Electrolytes", subtitle: "Log water right from the widget", family: .systemSmall, isPremium: false) {
                AnyView(HydrationWidgetView(snapshot: $0, family: $1))
            },
            GalleryItem(id: "streak", title: "Streak", subtitle: "Your streak and photo nudge", family: .systemSmall, isPremium: false) {
                AnyView(StreakCheckInWidgetView(snapshot: $0, family: $1))
            }
        ]
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            AIscendBackdrop()
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    header
                    howToAdd
                    section(title: "Premium", items: items.filter(\.isPremium))
                    section(title: "Free", items: items.filter { !$0.isPremium })
                }
                .padding(.horizontal, AIscendTheme.Spacing.medium)
                .padding(.top, AIscendTheme.Spacing.medium)
                .padding(.bottom, isPremium ? AIscendTheme.Spacing.xxLarge : 120)
            }

            if !isPremium {
                Button(action: onUnlock) {
                    AIscendButtonLabel(title: "Unlock all widgets", leadingSymbol: "crown.fill")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.bottom, AIscendTheme.Spacing.medium)
                .background(
                    LinearGradient(
                        colors: [.clear, AIscendTheme.Colors.appBackground],
                        startPoint: .top,
                        endPoint: .center
                    )
                    .ignoresSafeArea()
                )
            }
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            HStack {
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .accessibilityLabel("Close")
            }
            Text("Home Screen widgets")
                .aiscendTextStyle(.screenTitle)
            Text("Keep your scan progress, streak and health on your Home Screen and Lock Screen.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
        }
        .padding(.horizontal, AIscendTheme.Spacing.xSmall)
    }

    private var howToAdd: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("HOW TO ADD")
                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textMuted)
            step(1, "Touch and hold an empty spot on your Home Screen until the apps jiggle.")
            step(2, "Tap Edit in the top corner, then Add Widget.")
            step(3, "Search for AIscend, choose a widget and size, then tap Add Widget.")
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel()
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Text("\(number)")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.black)
                .frame(width: 22, height: 22)
                .background(Circle().fill(WidgetPalette.glowGradient))
            Text(text)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
        }
    }

    private func section(title: String, items: [GalleryItem]) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Text(title.uppercased())
                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textMuted)
                .padding(.horizontal, AIscendTheme.Spacing.xSmall)

            let wide = items.filter { $0.family != .systemSmall }
            let small = items.filter { $0.family == .systemSmall }

            ForEach(wide) { item in
                tile(item)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                ForEach(small) { item in
                    tile(item)
                }
            }
        }
    }

    private func tile(_ item: GalleryItem) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            WidgetPreviewFrame(family: item.family) {
                item.content(sample, item.family)
            }
            HStack(spacing: 6) {
                Text(item.title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                if item.isPremium && !isPremium {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(WidgetPalette.glowStart)
                }
            }
            .padding(.horizontal, 4)
            Text(item.subtitle)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .lineLimit(2)
                .padding(.horizontal, 4)
        }
    }
}

/// Draws a widget view at its real point size inside a widget-shaped card,
/// scaled down to the available width.
struct WidgetPreviewFrame<Content: View>: View {
    let family: WidgetFamily
    @ViewBuilder let content: Content

    private var size: CGSize {
        switch family {
        case .systemSmall: CGSize(width: 170, height: 170)
        case .systemLarge: CGSize(width: 364, height: 382)
        default: CGSize(width: 364, height: 170)
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let scale = min(1, proxy.size.width / size.width)
            content
                .padding(16)
                .frame(width: size.width, height: size.height)
                .background(WidgetPalette.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
                )
                .scaleEffect(scale, anchor: .topLeading)
                .shadow(color: .black.opacity(0.4), radius: 18, y: 10)
        }
        .aspectRatio(size.width / size.height, contentMode: .fit)
        .allowsHitTesting(false)
    }
}
