//
//  PremiumWelcomeTourView.swift
//  AIscend
//

import SwiftUI
import UserNotifications

/// Post-purchase tour: celebrate, show what the purchase unlocked, then lock in a
/// daily reminder so the new subscriber comes back tomorrow. The remaining pillars
/// live on the Home checklist instead of more swipe pages.
struct PremiumWelcomeTourView: View {
    let feature: AIScendPremiumFeature
    let destinationTitle: String
    let onFinish: () -> Void
    let onSkip: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pageIndex = 0
    @State private var appeared = false
    @State private var trackedPages: Set<Int> = []
    @State private var reminderTime = PremiumWelcomeTourView.defaultReminderTime
    @State private var isRequestingReminder = false

    private var pillars: [PremiumPillar] { PremiumPillar.tourOrder(startingWith: feature) }
    private var purchasedPillar: PremiumPillar { pillars[0] }
    private let pageCount = 3
    private var isLastPage: Bool { pageIndex == pageCount - 1 }

    private static var defaultReminderTime: Date {
        Calendar.current.date(bySettingHour: 20, minute: 0, second: 0, of: .now) ?? .now
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()

            RadialGradient(
                colors: [AIscendTheme.Colors.accentGlow.opacity(0.24), .clear],
                center: .top,
                startRadius: 12,
                endRadius: 420
            )
            .ignoresSafeArea()
            .accessibilityHidden(true)

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.top, AIscendTheme.Spacing.small)

                TabView(selection: $pageIndex) {
                    celebrationPage
                        .tag(0)

                    pillarPage(purchasedPillar)
                        .tag(1)

                    habitPage
                        .tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                pageDots
                    .padding(.bottom, AIscendTheme.Spacing.medium)

                Button(action: advance) {
                    AIscendButtonLabel(
                        title: primaryButtonTitle,
                        trailingSymbol: isLastPage ? "bell.fill" : "arrow.right"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .disabled(isRequestingReminder)
                .accessibilityIdentifier("premium-tour-next")
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.bottom, isLastPage ? AIscendTheme.Spacing.xSmall : AIscendTheme.Spacing.large)

                if isLastPage {
                    Button {
                        AIscendHaptics.lightTap()
                        AIScendPaywallAnalytics.track("premium_tour_reminder_skipped", params: ["feature": feature.rawValue])
                        finish()
                    } label: {
                        Text("Not now, take me to \(destinationTitle)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("premium-tour-reminder-skip")
                    .padding(.bottom, AIscendTheme.Spacing.medium)
                }
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared || reduceMotion ? 0 : 14)
        }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("premium-welcome-tour")
        .onAppear {
            trackPage(0)
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(.spring(response: 0.52, dampingFraction: 0.82)) {
                    appeared = true
                }
            }
        }
        .onChange(of: pageIndex) { _, newIndex in
            AIscendHaptics.selection()
            trackPage(newIndex)
        }
    }

    private var topBar: some View {
        HStack {
            Label("Premium", systemImage: "crown.fill")
                .font(.footnote.weight(.bold))
                .foregroundStyle(AIscendTheme.Colors.accentMint)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(Color.white.opacity(0.07), in: Capsule(style: .continuous))

            Spacer()

            if !isLastPage {
                Button {
                    AIscendHaptics.lightTap()
                    AIScendPaywallAnalytics.track(
                        "premium_tour_skipped",
                        params: ["page": "\(pageIndex)", "feature": feature.rawValue]
                    )
                    onSkip()
                } label: {
                    Text("Skip")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Continues to \(destinationTitle)")
                .accessibilityIdentifier("premium-tour-skip")
            }
        }
        .frame(height: 44)
    }

    private var celebrationPage: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: AIscendTheme.Spacing.xLarge) {
                PremiumCrownMark()
                    .padding(.top, AIscendTheme.Spacing.xLarge)

                VStack(spacing: AIscendTheme.Spacing.small) {
                    Text("Welcome to Premium")
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)

                    Text("Everything in AIscend is now unlocked. Two quick steps, then we'll take you straight to \(destinationTitle).")
                        .font(.body)
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                    ForEach(pillars) { pillar in
                        HStack(spacing: 8) {
                            Image(systemName: pillar.symbol)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                .frame(width: 18)
                            Text(pillar.title)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: 40)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }

                PremiumDontRenewCard()
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.bottom, AIscendTheme.Spacing.large)
        }
    }

    private func pillarPage(_ pillar: PremiumPillar) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                ZStack {
                    Circle()
                        .fill(AIscendTheme.Colors.accentGlow.opacity(0.13))
                        .frame(width: 112, height: 112)
                    Image(systemName: pillar.symbol)
                        .font(.system(size: 44, weight: .bold))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [AIscendTheme.Colors.accentMint, AIscendTheme.Colors.accentGlow],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
                .frame(maxWidth: .infinity)
                .padding(.top, AIscendTheme.Spacing.large)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    HStack(spacing: 8) {
                        Text(pillar.title.uppercased())
                            .font(.caption.weight(.black))
                            .tracking(1.4)
                            .foregroundStyle(AIscendTheme.Colors.accentMint)
                        Text("WHAT YOU UNLOCKED")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(AIscendTheme.Colors.accentGlow.opacity(0.28), in: Capsule())
                    }

                    Text(pillar.headline)
                        .font(.title.weight(.bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }

                VStack(alignment: .leading, spacing: 14) {
                    ForEach(pillar.bullets, id: \.self) { bullet in
                        Label {
                            Text(bullet)
                                .font(.body)
                                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        } icon: {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(AIscendTheme.Colors.accentMint)
                        }
                    }
                }
                .padding(AIscendTheme.Spacing.large)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )

                Label("The other \(pillars.count - 1) are waiting in your Premium checklist on Home", systemImage: "checklist")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.bottom, AIscendTheme.Spacing.large)
        }
    }

    private var habitPage: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: AIscendTheme.Spacing.large) {
                CendiView(mood: .happy, size: 140, wavesOnAppear: true)
                    .padding(.top, AIscendTheme.Spacing.large)

                VStack(spacing: AIscendTheme.Spacing.small) {
                    Text("Glow-ups come from showing up")
                        .font(.title.weight(.bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)

                    Text("Results come from small daily steps. Pick a time and we'll remind you what's on today's plan.")
                        .font(.body)
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                DatePicker("Daily reminder", selection: $reminderTime, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .colorScheme(.dark)
                    .frame(maxWidth: .infinity)
                    .frame(height: 150)
                    .clipped()
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .accessibilityIdentifier("premium-tour-reminder-time")

                HStack(spacing: AIscendTheme.Spacing.small) {
                    ForEach(["Day 1 check-in", "Weekly progress photo", "Rescan in 2 weeks"], id: \.self) { step in
                        Text(step)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .padding(.horizontal, 6)
                            .background(AIscendTheme.Colors.accentGlow.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Your plan: day 1 check-in, weekly progress photo, rescan in 2 weeks")
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.bottom, AIscendTheme.Spacing.large)
        }
    }

    private var primaryButtonTitle: String {
        switch pageIndex {
        case 0: "See what's unlocked"
        case 1: "Next"
        default: "Remind me at \(reminderTime.formatted(date: .omitted, time: .shortened))"
        }
    }

    private var pageDots: some View {
        HStack(spacing: 6) {
            ForEach(0..<pageCount, id: \.self) { index in
                Capsule()
                    .fill(index == pageIndex ? AIscendTheme.Colors.accentGlow : Color.white.opacity(0.2))
                    .frame(width: index == pageIndex ? 18 : 6, height: 6)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: pageIndex)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(pageIndex + 1) of \(pageCount)")
    }

    private func advance() {
        if isLastPage {
            scheduleReminderAndFinish()
            return
        }
        AIscendHaptics.mediumImpact()
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
            pageIndex += 1
        }
    }

    private func scheduleReminderAndFinish() {
        guard !isRequestingReminder else { return }
        isRequestingReminder = true
        let components = Calendar.current.dateComponents([.hour, .minute], from: reminderTime)
        Task { @MainActor in
            // Ask here so the system prompt appears while the reminder pitch is on screen.
            let granted = (try? await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .badge, .sound])) ?? false
            PremiumReminderHandoff.post(hour: components.hour ?? 20, minute: components.minute ?? 0)
            AIScendPaywallAnalytics.track(
                "premium_tour_reminder_set",
                params: [
                    "feature": feature.rawValue,
                    "hour": "\(components.hour ?? 20)",
                    "permission_granted": granted ? "true" : "false"
                ]
            )
            isRequestingReminder = false
            finish()
        }
    }

    private func finish() {
        AIscendHaptics.success()
        AIScendPaywallAnalytics.track("premium_tour_completed", params: ["feature": feature.rawValue])
        onFinish()
    }

    private func trackPage(_ index: Int) {
        guard !trackedPages.contains(index) else { return }
        trackedPages.insert(index)
        let page = switch index {
        case 0: "welcome"
        case 1: purchasedPillar.rawValue
        default: "daily_reminder"
        }
        AIScendPaywallAnalytics.track(
            index == 0 ? "premium_tour_viewed" : "premium_tour_page",
            params: ["page": page, "feature": feature.rawValue]
        )
    }
}

/// Hands the chosen reminder time to the app's live NotificationManager, which owns
/// persistence and scheduling (MainTabContainer listens for this).
enum PremiumReminderHandoff {
    static let chosen = Notification.Name("aiscendPremiumReminderChosen")

    static func post(hour: Int, minute: Int) {
        NotificationCenter.default.post(name: chosen, object: nil, userInfo: ["hour": hour, "minute": minute])
    }

    static func time(from notification: Notification) -> (hour: Int, minute: Int)? {
        guard let hour = notification.userInfo?["hour"] as? Int,
              let minute = notification.userInfo?["minute"] as? Int
        else { return nil }
        return (hour, minute)
    }
}

/// Crown badge shared by the purchase success screen and the welcome tour.
struct PremiumCrownMark: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(AIscendTheme.Colors.accentGlow.opacity(0.13))
                .frame(width: 118, height: 118)

            Circle()
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.30), lineWidth: 1)
                .frame(width: 98, height: 98)

            Image(systemName: "crown.fill")
                .font(.system(size: 42, weight: .bold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [AIscendTheme.Colors.accentMint, AIscendTheme.Colors.accentGlow],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        }
        .accessibilityHidden(true)
    }
}

#Preview("Premium Welcome Tour") {
    PremiumWelcomeTourView(
        feature: .chatQuota,
        destinationTitle: "AI coaching",
        onFinish: {},
        onSkip: {}
    )
}
