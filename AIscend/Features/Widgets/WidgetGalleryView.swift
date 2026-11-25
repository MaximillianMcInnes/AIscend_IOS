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
    private var sample: AIscendWidgetSnapshot {
        var snapshot = AIscendWidgetSnapshot.preview(isPremium: true)
        snapshot.hidesPersonalDetails = hidesPersonalDetails
        return snapshot
    }

    @State private var hidesPersonalDetails = WidgetBridge.shared.hidesPersonalDetails

    private var items: [GalleryItem] {
        [
            GalleryItem(id: "cendi-day", title: "Cendi’s Day", subtitle: "Next step, progress, water and bedtime in one summary", family: .systemMedium, isPremium: true) {
                AnyView(CendiDayWidgetView(snapshot: $0, family: $1))
            },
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
            GalleryItem(id: "cendi-next", title: "Cendi · Next step", subtitle: "Opens straight into your next step", family: .systemMedium, isPremium: false) {
                AnyView(CendiWidgetView(content: .make(mode: .nextStep, snapshot: $0), family: $1))
            },
            GalleryItem(id: "cendi-water", title: "Cendi · Water", subtitle: "Log a glass without opening the app", family: .systemSmall, isPremium: false) {
                AnyView(CendiWidgetView(content: .make(mode: .water, snapshot: $0), family: $1))
            },
            GalleryItem(id: "cendi-bedtime", title: "Cendi · Bedtime", subtitle: "Tonight’s wind-down and bedtime", family: .systemSmall, isPremium: false) {
                AnyView(CendiWidgetView(content: .make(mode: .bedtime, snapshot: $0), family: $1))
            },
            GalleryItem(id: "cendi-daily", title: "Cendi · Today", subtitle: "How much of today’s plan is done", family: .systemSmall, isPremium: false) {
                AnyView(CendiWidgetView(content: .make(mode: .daily, snapshot: $0), family: $1))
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

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xLarge) {
                    header
                    howToAdd
                    section(title: "Free", items: items.filter { !$0.isPremium })
                    section(title: "Premium", items: items.filter(\.isPremium))
                    privacyOption
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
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
        SettingsSheetHeader(
            eyebrow: "Widgets",
            title: "Home Screen widgets",
            subtitle: "Keep your scan progress, streak and health on your Home Screen and Lock Screen. I'll keep them up to date.",
            onDone: onDismiss
        )
    }

    private var howToAdd: some View {
        SettingsSection(title: "How to add") {
            step(1, "Touch and hold an empty spot on your Home Screen until the apps jiggle.")
            step(2, "Tap Edit in the top corner, then Add Widget.")
            step(3, "Search for AIscend, choose a widget and size, then tap Add Widget.")
        }
    }

    /// Widgets sit on the Home and Lock Screen where others can see them.
    private var privacyOption: some View {
        SettingsSection(
            title: "Privacy",
            footer: "Widgets refresh about every 30 minutes and whenever you use the app. If today’s plan hasn’t loaded yet, Cendi says so instead of guessing."
        ) {
            SettingsToggleRow(
                title: "Hide details on widgets",
                subtitle: "Shows “Your next step” and “Evening plan” instead of step names and bedtimes. iOS can also hide them on the Lock Screen while your iPhone is locked.",
                symbol: "eye.slash.fill",
                isOn: Binding(
                    get: { hidesPersonalDetails },
                    set: { value in
                        hidesPersonalDetails = value
                        WidgetBridge.shared.setHidesPersonalDetails(value)
                    }
                )
            )
            .accessibilityIdentifier("widgets-hide-details")
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
            Text("\(number)")
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(.black)
                .frame(width: SettingsIconTile.side, height: SettingsIconTile.side)
                .background(Circle().fill(WidgetPalette.glowGradient))
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Step \(number). \(text)")
    }

    private func section(title: String, items: [GalleryItem]) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Text(title.uppercased())
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .tracking(0.9)
                .foregroundStyle(AIscendTheme.Colors.accentGlow.opacity(0.85))
                .padding(.leading, AIscendTheme.Spacing.medium)
                .accessibilityAddTraits(.isHeader)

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
