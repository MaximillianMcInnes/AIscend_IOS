//
//  MyFitnessPalLinkGuideView.swift
//  AIscend
//
//  "Link MyFitnessPal" guide. MyFitnessPal has no public API, so linking means
//  connecting both apps to Apple Health; this walks the user through it.
//  Reached from the Apple Health sheet and Account → MyFitnessPal.
//

import SwiftUI

struct MyFitnessPalLinkGuideView: View {
    @ObservedObject private var health = HealthDataManager.shared
    let onDismiss: () -> Void

    @State private var isConnecting = false
    @Environment(\.openURL) private var openURL

    private static let appURL = URL(string: "mfp://")
    private static let appStoreURL = URL(string: "https://apps.apple.com/app/id341232718")

    private struct Step: Identifiable {
        let id: Int
        let title: String
        let detail: String
    }

    private let appSteps: [Step] = [
        Step(id: 2, title: "Open MyFitnessPal", detail: "Go to More → Apps & Devices → Apple Health, then tap Connect."),
        Step(id: 3, title: "Turn on every category", detail: "Allow MyFitnessPal to write nutrition, water and weight, and to read your steps."),
        Step(id: 4, title: "Log as usual", detail: "Weight you log in MyFitnessPal shows up in AIscend automatically. Calorie and macro insights are coming soon.")
    ]

    var body: some View {
        ZStack {
            AIscendBackdrop()
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    topBar
                    hero
                    VStack(spacing: AIscendTheme.Spacing.small) {
                        healthStep
                        ForEach(appSteps) { step in
                            stepRow(number: step.id, title: step.title, detail: step.detail, isDone: false)
                        }
                    }
                    actions
                    note
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.medium)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            AnalyticsManager.shared.logEvent("mfp_link_guide_opened", parameters: ["health_connected": health.isConnected])
        }
    }

    private var topBar: some View {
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
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                iconTile(symbol: "fork.knife", colors: [AIscendTheme.Colors.accentCyan, AIscendTheme.Colors.accentGlow])
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                iconTile(symbol: "heart.fill", colors: [Color(hex: "FF5E7E"), Color(hex: "FF2D55")])
            }

            Text("Link MyFitnessPal")
                .aiscendTextStyle(.screenTitle)
            Text("MyFitnessPal connects to AIscend through Apple Health. It takes about a minute, and you only do it once.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
        }
    }

    private func iconTile(symbol: String, colors: [Color]) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white)
                .frame(width: 48, height: 48)
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
        }
    }

    @ViewBuilder
    private var healthStep: some View {
        if health.connectionState == .unavailable {
            stepRow(number: 1, title: "Apple Health unavailable", detail: "Apple Health isn't available on this device, so MyFitnessPal can't be linked.", isDone: false)
        } else {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                stepContent(
                    number: 1,
                    title: "Connect Apple Health in AIscend",
                    detail: health.isConnected ? "Done. AIscend can read your Health data." : "This lets AIscend read what MyFitnessPal writes to Health.",
                    isDone: health.isConnected
                )
                if !health.isConnected {
                    Button {
                        isConnecting = true
                        Task {
                            await health.connect()
                            isConnecting = false
                        }
                    } label: {
                        AIscendButtonLabel(title: isConnecting ? "Connecting…" : "Connect Apple Health", leadingSymbol: "heart.fill")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    .disabled(isConnecting)
                }
            }
            .padding(AIscendTheme.Spacing.medium)
            .aiscendPanel()
        }
    }

    private func stepRow(number: Int, title: String, detail: String, isDone: Bool) -> some View {
        stepContent(number: number, title: title, detail: detail, isDone: isDone)
            .padding(AIscendTheme.Spacing.medium)
            .frame(maxWidth: .infinity, alignment: .leading)
            .aiscendPanel()
    }

    private func stepContent(number: Int, title: String, detail: String, isDone: Bool) -> some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            ZStack {
                Circle()
                    .fill(isDone ? AIscendTheme.Colors.success.opacity(0.18) : Color.white.opacity(0.08))
                    .frame(width: 28, height: 28)
                if isDone {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.success)
                } else {
                    Text("\(number)")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var actions: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            Button(action: openMyFitnessPal) {
                AIscendButtonLabel(title: "Open MyFitnessPal", leadingSymbol: "arrow.up.forward.app")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))

            Button {
                if let url = URL(string: "x-apple-health://") {
                    openURL(url)
                }
            } label: {
                AIscendButtonLabel(title: "Check sharing in Health", leadingSymbol: "heart.text.square")
            }
            .buttonStyle(AIscendButtonStyle(variant: .ghost))
        }
    }

    private var note: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .padding(.top, 2)
            Text("AIscend isn't affiliated with MyFitnessPal. Data moves through Apple Health on your iPhone. You can see what each app shares in Health → Sharing → Apps.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }
    }

    /// Opens the app if installed, otherwise its App Store page.
    private func openMyFitnessPal() {
        guard let appURL = Self.appURL else { return }
        openURL(appURL) { opened in
            AnalyticsManager.shared.logEvent("mfp_link_open_tapped", parameters: ["installed": opened])
            if !opened, let appStoreURL = Self.appStoreURL {
                openURL(appStoreURL)
            }
        }
    }
}

/// "Link MyFitnessPal" row that presents the guide itself.
struct MyFitnessPalLinkButton: View {
    @State private var showingGuide = false

    var body: some View {
        Button {
            showingGuide = true
        } label: {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white)
                        .frame(width: 40, height: 40)
                    Image(systemName: "fork.knife")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(
                            LinearGradient(colors: [AIscendTheme.Colors.accentCyan, AIscendTheme.Colors.accentGlow], startPoint: .top, endPoint: .bottom)
                        )
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Link MyFitnessPal")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text("Sync your food log through Apple Health.")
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
        .sheet(isPresented: $showingGuide) {
            MyFitnessPalLinkGuideView(onDismiss: { showingGuide = false })
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }
}
