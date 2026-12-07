//
//  SleepCoachComponents.swift
//  AIscend
//
//  The sleep area's look: a night-sky surface, the "From WHOOP via Apple Health" badge,
//  and the "Sync your tracker" card that tells people their tracker can fill in nights.
//

import SwiftUI

enum SleepPalette {
    static let night = Color(hex: "1B1440")
    static let nightDeep = Color(hex: "120C2C")
    static let moon = Color(hex: "A39BFF")
    static let measured = Color(hex: "8DA2FF")
    static let dawn = Color(hex: "F2A65A")
    static let stroke = Color.white.opacity(0.08)
}

private struct SleepCardModifier: ViewModifier {
    var padding: CGFloat
    var glow: Color?

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(LinearGradient(colors: [SleepPalette.night, SleepPalette.nightDeep], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(alignment: .topTrailing) {
                        if let glow {
                            Circle()
                                .fill(glow.opacity(0.22))
                                .frame(width: 180, height: 180)
                                .blur(radius: 60)
                                .offset(x: 50, y: -60)
                                .allowsHitTesting(false)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(SleepPalette.stroke, lineWidth: 1)
            )
    }
}

extension View {
    /// The sleep area's card: deep indigo with an optional soft glow in the corner.
    func sleepCard(padding: CGFloat = AIscendTheme.Spacing.mediumLarge, glow: Color? = nil) -> some View {
        modifier(SleepCardModifier(padding: padding, glow: glow))
    }
}

/// Small eyebrow + icon used at the top of each sleep card.
struct SleepCardEyebrow: View {
    let title: String
    let symbol: String
    var tint: Color = SleepPalette.moon

    var body: some View {
        Label(title.uppercased(), systemImage: symbol)
            .font(.system(size: 12, weight: .heavy, design: .rounded))
            .tracking(1.2)
            .foregroundStyle(tint)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Where a night came from: the user's own log or a tracker through Apple Health.
struct SleepSourceBadge: View {
    let entry: SleepLogEntry
    var compact = false

    var body: some View {
        Label {
            Text(text)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        } icon: {
            Image(systemName: entry.isImported ? "applewatch" : "pencil")
        }
        .font(.system(size: compact ? 11 : 12, weight: .bold, design: .rounded))
        .foregroundStyle(entry.isImported ? SleepPalette.measured : AIscendTheme.Colors.textSecondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill((entry.isImported ? SleepPalette.measured : Color.white).opacity(0.12)))
        .accessibilityLabel(entry.isImported ? HealthSleepImport.sourceLine(entry.sourceName) : "Logged by you")
    }

    private var text: String {
        guard entry.isImported else { return "You logged" }
        return compact ? (entry.sourceName ?? "Apple Health") : HealthSleepImport.sourceLine(entry.sourceName)
    }
}

/// Tells people their tracker can fill in their nights, and what state that's in.
/// One primary action: connect Health, or open Connected apps to switch sharing on.
struct SleepSyncCard: View {
    @ObservedObject var health: HealthDataManager
    /// Apps behind the imported nights in view, most nights first.
    let importedSources: [String]
    let importedCount: Int
    let onOpenConnectedApps: () -> Void

    @State private var isConnecting = false

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(SleepPalette.measured.opacity(0.16))
                    Image(systemName: isSyncing ? "checkmark.circle.fill" : "arrow.triangle.2.circlepath")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(isSyncing ? AIscendTheme.Colors.accentMint : SleepPalette.measured)
                }
                .frame(width: 46, height: 46)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(message)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !isSyncing {
                HStack(spacing: 6) {
                    ForEach(["WHOOP", "Oura", "Garmin", "Apple Watch"], id: \.self) { name in
                        Text(name)
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .lineLimit(1)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.white.opacity(0.07)))
                    }
                }
                .minimumScaleFactor(0.8)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Works with WHOOP, Oura, Garmin, Apple Watch and more")
            }

            action

            Label("Read on this iPhone only. Tracker nights are never uploaded or backed up.", systemImage: "lock.fill")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .sleepCard(glow: SleepPalette.measured)
        .accessibilityIdentifier("sleep-sync-card")
    }

    private var isSyncing: Bool { health.isConnected && importedCount > 0 }

    private var title: String {
        if isSyncing { return "Syncing from \(importedSources.prefix(2).joined(separator: " and "))" }
        if health.isConnected { return "No tracker sleep yet" }
        return "Sync your tracker"
    }

    private var message: String {
        if isSyncing {
            return "\(CendiDialogue.count(importedCount, "night")) filled in through Apple Health in the last two weeks. Nights you log yourself always win."
        }
        if health.isConnected {
            return "Apple Health is connected but has no sleep for the last two weeks. Turn on sleep sharing to Apple Health in your tracker’s app, and check Sleep is allowed for AIscend in Health › Sharing."
        }
        return "Wear a WHOOP, Oura, Garmin or Apple Watch? Connect Apple Health and your nights fill in on their own. You can still log or edit any night."
    }

    @ViewBuilder
    private var action: some View {
        if !health.isConnected && health.isAvailable {
            Button {
                isConnecting = true
                Task {
                    await health.connect()
                    await health.refresh(force: true)
                    isConnecting = false
                }
            } label: {
                AIscendButtonLabel(title: isConnecting ? "Connecting…" : "Connect Apple Health", leadingSymbol: "heart.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .disabled(isConnecting)
            .accessibilityIdentifier("sleep-sync-connect")
        } else {
            Button(action: onOpenConnectedApps) {
                Label(isSyncing ? "Manage connected apps" : "Show me how", systemImage: "arrow.right")
                    .labelStyle(TrailingIconLabelStyle())
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("sleep-sync-connected-apps")
        }
    }
}

private struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.title
            configuration.icon
        }
    }
}
