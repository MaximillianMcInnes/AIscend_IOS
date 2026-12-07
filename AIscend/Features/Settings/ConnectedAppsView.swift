//
//  ConnectedAppsView.swift
//  AIscend
//
//  Connected apps: Apple Health as the hub, and how to make food and fitness apps
//  share into Health. Read-only import: no food logging here.
//  Opened from the Apple Health sheet and `aiscend://connected-apps`.
//

import SwiftUI

struct ConnectedAppsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @ObservedObject private var health = HealthDataManager.shared
    @State private var isConnectingHealth = false

    var body: some View {
        ZStack {
            AIscendBackdrop()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    SettingsSheetHeader(
                        eyebrow: "Settings",
                        title: "Connected apps",
                        subtitle: "Link your tracker and food app. I only read, and it all stays on your iPhone.",
                        onDone: { dismiss() }
                    )

                    healthSection
                    if hasTodayData { todaySection }
                    guideSection(title: "Food apps", kind: .food)
                    guideSection(title: "Watches & trackers", kind: .fitness)
                    privacyNote
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.medium)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
        }
        .preferredColorScheme(.dark)
        .task { await health.refresh(force: true) }
        .accessibilityIdentifier("connected-apps")
    }

    // MARK: - Apple Health

    private var healthSection: some View {
        SettingsSection(
            title: "Apple Health",
            footer: "Most calorie and fitness apps share through Apple Health. Connect it once and they all reach AIscend."
        ) {
            SettingsValueRow(
                title: "Apple Health",
                subtitle: healthSubtitle,
                symbol: "heart.fill",
                tint: Color(hex: "FF2D55")
            ) {
                healthAction
            }
        }
    }

    private var healthSubtitle: String {
        switch health.connectionState {
        case .unavailable: "Not available on this device"
        case .requested: health.needsPermissionUpgrade ? "Allow heart rate and macros too" : "Connected"
        case .notDetermined: "Not connected"
        }
    }

    @ViewBuilder
    private var healthAction: some View {
        if health.isAvailable, !health.isConnected || health.needsPermissionUpgrade {
            Button(isConnectingHealth ? "Connecting…" : (health.isConnected ? "Allow" : "Connect")) {
                isConnectingHealth = true
                Task {
                    await health.connect()
                    isConnectingHealth = false
                }
            }
            .buttonStyle(ConnectedAppsPillStyle())
            .disabled(isConnectingHealth)
            .accessibilityIdentifier("connected-apps-health-connect")
        } else if health.isConnected {
            Button("Manage") {
                if let url = URL(string: "x-apple-health://") { openURL(url) }
            }
            .buttonStyle(ConnectedAppsPillStyle(isProminent: false))
        }
    }

    // MARK: - Today

    private var hasTodayData: Bool {
        health.nutritionToday != nil || health.sleepLastNight != nil || health.restingHeartRate != nil
            || health.steps > 0 || health.activeMinutesToday != nil
    }

    private var todaySection: some View {
        SettingsSection(
            title: "Today from your apps"
        ) {
            if let food = health.nutritionToday {
                todayRow("Calories eaten", detail: macroLine(food), value: "\(Int(food.kcal.rounded())) kcal",
                         symbol: "fork.knife", tint: AIscendTheme.Colors.accentCyan)
            }
            if health.steps > 0 {
                todayRow("Steps", detail: nil, value: health.steps.formatted(),
                         symbol: "shoeprints.fill", tint: AIscendTheme.Colors.success)
            }
            if let minutes = health.activeMinutesToday {
                todayRow("Active minutes", detail: nil, value: "\(minutes) min",
                         symbol: "figure.walk", tint: AIscendTheme.Colors.success)
            }
            if let sleep = health.sleepLastNight {
                todayRow("Asleep last night", detail: health.sleepNights.first?.sourceName.map { "from \($0)" }, value: SleepCoach.duration(Int(sleep / 60)),
                         symbol: "bed.double.fill", tint: AIscendTheme.Colors.accentGlow)
            }
            if let bpm = health.restingHeartRate {
                todayRow("Resting heart rate", detail: nil, value: "\(Int(bpm.rounded())) bpm",
                         symbol: "heart.text.square.fill", tint: AIscendTheme.Colors.error)
            }
        }
    }

    private func macroLine(_ food: NutritionDay) -> String? {
        let parts = [("P", food.proteinGrams), ("C", food.carbsGrams), ("F", food.fatGrams)]
            .compactMap { label, grams in grams.map { "\(label) \(Int($0.rounded()))g" } }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func todayRow(_ title: String, detail: String?, value: String, symbol: String, tint: Color) -> some View {
        SettingsValueRow(title: title, subtitle: detail, symbol: symbol, tint: tint) {
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
        }
    }

    // MARK: - Guides

    private func guideSection(title: String, kind: ConnectedAppGuide.Kind) -> some View {
        let connectFirst = health.isConnected ? nil : "Connect Apple Health first to see which apps are already sharing."
        let sleepLine = "Sleep they share fills in your nights in Sleep on its own, one tracker per night, and stays on this iPhone. Nights you log yourself always win."
        let footer = kind == .fitness ? [sleepLine, connectFirst].compactMap { $0 }.joined(separator: " ") : connectFirst
        return SettingsSection(title: title, footer: footer) {
            ForEach(ConnectedAppGuide.all.filter { $0.kind == kind }) { guide in
                ConnectedAppGuideRow(guide: guide, isSharing: health.healthSources.contains(where: guide.matches))
            }
        }
    }

    private var privacyNote: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: "lock.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .padding(.top, 2)
            Text("AIscend only reads. Data from Apple Health stays on this iPhone: it's never uploaded to AIscend's servers or backed up to your account. Keep logging food in your food app; AIscend doesn't log meals.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
    }
}

private struct ConnectedAppGuideRow: View {
    let guide: ConnectedAppGuide
    let isSharing: Bool

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            SettingsIconTile(symbol: guide.symbol, tint: isSharing ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentGlow)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Text(guide.name)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    if isSharing {
                        Label("Connected", systemImage: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.success)
                    }
                }
                if !isSharing {
                    Text(guide.howTo)
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("connected-apps-guide-\(guide.id)")
    }
}

private struct ConnectedAppsPillStyle: ButtonStyle {
    var isProminent = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundStyle(isProminent ? Color.white : AIscendTheme.Colors.textSecondary)
            .padding(.horizontal, 14)
            .frame(minHeight: 34)
            .background(Capsule().fill(isProminent ? AIscendTheme.Colors.accentPrimary : Color.white.opacity(0.08)))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .fixedSize()
    }
}

/// Row on the Apple Health sheet that opens Connected apps.
struct ConnectedAppsLinkButton: View {
    @State private var showingConnectedApps = false

    var body: some View {
        Button {
            showingConnectedApps = true
        } label: {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                SettingsIconTile(symbol: "link", tint: AIscendTheme.Colors.accentCyan)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connected apps")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text("MyFitnessPal and other food and fitness apps.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(AIscendTheme.Spacing.medium)
            .aiscendPanel()
        }
        .buttonStyle(PressableScaleButtonStyle())
        .accessibilityIdentifier("health-connected-apps")
        .sheet(isPresented: $showingConnectedApps) {
            ConnectedAppsView()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }
}
