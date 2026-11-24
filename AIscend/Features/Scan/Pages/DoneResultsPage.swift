//
//  DoneResultsPage.swift
//  AIscend
//

import SwiftUI
import UserNotifications
#if canImport(UIKit)
import UIKit
#endif

/// One-tap "remind me to rescan" from the scan completion flow.
enum ScanRescanReminder {
    static let identifier = "aiscend.notifications.rescan.reminder"
    private static let scheduledKey = "aiscend.rescanReminder.scheduledFor"

    static var scheduledDate: Date? {
        let interval = UserDefaults.standard.double(forKey: scheduledKey)
        guard interval > 0 else { return nil }
        let date = Date(timeIntervalSince1970: interval)
        return date > .now ? date : nil
    }

    static func schedule(inDays days: Int = 7) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            guard granted else { return false }
        } else if settings.authorizationStatus == .denied {
            return false
        }

        let content = UNMutableNotificationContent()
        content.title = "Time for your rescan"
        content.body = "It’s been a week. Take a fresh scan and see what changed."
        content.sound = .default
        content.userInfo = ["deep_link": "aiscend://scan"]
        let seconds = TimeInterval(days * 24 * 60 * 60)
        let request = UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        )
        do {
            try await center.add(request)
            UserDefaults.standard.set(Date.now.addingTimeInterval(seconds).timeIntervalSince1970, forKey: scheduledKey)
            return true
        } catch {
            return false
        }
    }
}

struct DoneResultsPage: View {
    let result: PersistedScanRecord?
    let isPremium: Bool
    let allowsPostResultActions: Bool
    let onPrimary: () -> Void
    let onOpenResults: () -> Void
    let onOpenChat: () -> Void
    let onOpenCheckIn: () -> Void
    let onOpenStreakHub: () -> Void
    let streakDays: Int
    let checkedInToday: Bool
    let badgeCount: Int
    let onShare: () -> Void
    let onReturnHome: () -> Void
    var onUpgrade: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var rescanReminderDate: Date? = ScanRescanReminder.scheduledDate
    @State private var rescanReminderFailed = false

    /// Mirrors the overview page: free scans keep these feature scores behind Premium.
    private static let premiumLockedFeatures: Set<String> = ["Jaw", "Side profile", "Skin"]

    var body: some View {
        GeometryReader { geometry in
            ScrollView(showsIndicators: false) {
                VStack(spacing: AIscendTheme.Spacing.large) {
                    header
                        .doneEntrance(appeared, index: 0, reduceMotion: reduceMotion)

                    if let score = overallScore {
                        summaryCard(score: score)
                            .doneEntrance(appeared, index: 1, reduceMotion: reduceMotion)
                    }

                    if !isPremium, allowsPostResultActions {
                        premiumUnlockCard
                            .doneEntrance(appeared, index: 2, reduceMotion: reduceMotion)
                    }

                    if allowsPostResultActions {
                        nextStepsSection
                            .doneEntrance(appeared, index: 3, reduceMotion: reduceMotion)
                    }

                    footerActions
                        .doneEntrance(appeared, index: 4, reduceMotion: reduceMotion)
                }
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, geometry.safeAreaInsets.top + 56)
                .padding(.bottom, geometry.safeAreaInsets.bottom + AIscendTheme.Spacing.large)
            }
            .overlay(alignment: .topTrailing) {
                Button(action: onReturnHome) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(width: 38, height: 38)
                        .background(Color.white.opacity(0.10), in: Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.14), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
                .padding(.top, geometry.safeAreaInsets.top + AIscendTheme.Spacing.small)
                .padding(.trailing, AIscendTheme.Spacing.screenInset)
            }
        }
        .onAppear {
            guard !appeared else { return }
            notify(.success)
            withAnimation(ResultsMotion.animation(ResultsMotion.gentleSpring, reduceMotion: reduceMotion)) {
                appeared = true
            }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(spacing: AIscendTheme.Spacing.medium) {
            ResultsSuccessMark()

            VStack(spacing: 6) {
                Text("Scan complete")
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)

                Text(savedLine)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var savedLine: String {
        let date = (result?.savedAt ?? .now).formatted(.dateTime.month(.abbreviated).day())
        return "Saved to your account · \(date)"
    }

    // MARK: Summary

    private func summaryCard(score: Double) -> some View {
        ResultsAuroraPanel(intensity: .hero, cornerRadius: 28) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                HStack(spacing: AIscendTheme.Spacing.mediumLarge) {
                    AnimatedMetricRing(score: score, diameter: 104, lineWidth: 10)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("OVERALL")
                            .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)

                        Text(result?.tierTitle ?? "Your read")
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        if let potentialLine {
                            Label(potentialLine, systemImage: "arrow.up.right")
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.accentMint)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }

                    Spacer(minLength: 0)
                }

                if !highlights.isEmpty {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        ForEach(highlights) { highlight in
                            if highlight.isLocked {
                                Button {
                                    impact(.soft)
                                    onUpgrade()
                                } label: {
                                    highlightChip(highlight)
                                }
                                .buttonStyle(.plain)
                            } else {
                                highlightChip(highlight)
                            }
                        }
                    }
                }
            }
        }
    }

    private func highlightChip(_ highlight: DoneHighlight) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(highlight.label.uppercased())
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(AIscendTheme.Colors.textMuted)

            HStack(spacing: 6) {
                Image(systemName: highlight.symbol)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(highlight.tint)

                Text(highlight.value)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    // MARK: Premium

    private var lockedScoreCount: Int {
        guard let scores = result?.payload.result.scores else { return 0 }
        return [scores.jaw, scores.sideProfile, scores.skin].compactMap { $0 }.count
    }

    private var premiumUnlockCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(spacing: 8) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 13, weight: .bold))
                Text("PREMIUM")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .tracking(1)
            }
            .foregroundStyle(Color(hex: "FFD66B"))

            Text(premiumHeadline)
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                premiumBenefit(lockedScoreCount > 0
                    ? "Your \(lockedScoreCount) locked feature scores"
                    : "Every feature score, explained")
                premiumBenefit("Why each score landed where it did")
                premiumBenefit("A routine built from this exact scan")
                premiumBenefit("Unlimited AI coach + rescans to track change")
            }

            Button {
                impact(.medium)
                onUpgrade()
            } label: {
                HStack(spacing: 8) {
                    Text("Unlock my full results")
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                    Image(systemName: "arrow.right")
                        .font(.system(size: 15, weight: .bold))
                }
                .foregroundStyle(Color(hex: "2A0E5C"))
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(Capsule(style: .continuous).fill(Color.white))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("done-unlock-premium")
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "7C3AED"), Color(hex: "4C1D95"), Color(hex: "1E1238")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.45), radius: 24, x: 0, y: 12)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 1)
        )
    }

    private var premiumHeadline: String {
        if let overall = overallScore,
           let potential = result?.potentialScoreValue,
           potential.isFinite {
            let gain = Int(min(max(potential, 0), 100).rounded()) - Int(overall.rounded())
            if gain > 0 {
                return "See exactly how to gain your +\(gain) points."
            }
        }
        return "You've only seen part of your scan."
    }

    private func premiumBenefit(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentMint)
            Text(text)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Next steps

    private var nextStepsSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("WHAT'S NEXT")
                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textMuted)
                .padding(.leading, 4)

            // Cendi leans in beside the next step. Same words whatever the score.
            HStack(spacing: 10) {
                CendiView(size: 40, state: .curious, isInteractive: false)
                Text("Your plan turns these results into a few small steps a day.")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 2)
            .accessibilityElement(children: .combine)

            Button {
                impact(.medium)
                onPrimary()
            } label: {
                AIscendButtonLabel(
                    title: isPremium ? "Build my Glow-Up plan" : "See my Glow-Up plan",
                    trailingSymbol: "arrow.right"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                spacing: 10
            ) {
                actionTile(title: "Ask the AI", detail: "About any score", symbol: "sparkles", action: onOpenChat)
                actionTile(title: "Share", detail: "Your result card", symbol: "square.and.arrow.up", action: onShare)
                actionTile(
                    title: checkedInToday ? "Checked in" : "Check in",
                    detail: streakDays > 0 ? "\(streakDays)-day streak" : "Start a streak",
                    symbol: checkedInToday ? "checkmark.circle.fill" : "flame.fill",
                    action: onOpenCheckIn
                )
                actionTile(title: "Review", detail: "Every result page", symbol: "chart.bar.xaxis", action: onOpenResults)
            }

            rescanReminderRow
        }
    }

    private func actionTile(title: String, detail: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            impact(.soft)
            action()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.14)))

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    Text(detail)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(height: 60)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.09), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var rescanReminderRow: some View {
        Button {
            impact(.soft)
            Task {
                if await ScanRescanReminder.schedule() {
                    rescanReminderDate = ScanRescanReminder.scheduledDate
                    rescanReminderFailed = false
                    notify(.success)
                } else {
                    rescanReminderFailed = true
                    notify(.warning)
                }
            }
        } label: {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: rescanReminderDate == nil ? "bell.badge.fill" : "checkmark.circle.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(rescanReminderDate == nil ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.success)

                Text(rescanReminderText)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, AIscendTheme.Spacing.medium)
            .padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(AIscendTheme.Colors.accentPrimary.opacity(0.14)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(AIscendTheme.Colors.accentGlow.opacity(0.26), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(rescanReminderDate != nil)
    }

    private var rescanReminderText: String {
        if let date = rescanReminderDate {
            return "Rescan reminder set for \(date.formatted(.dateTime.weekday(.wide).day().month()))"
        }
        if rescanReminderFailed {
            return "Turn on notifications in Settings to get your rescan reminder"
        }
        return "Remind me to rescan in 7 days"
    }

    // MARK: Footer

    private var footerActions: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            if !allowsPostResultActions {
                Button(action: onReturnHome) {
                    AIscendButtonLabel(title: "Back to Dashboard", trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            } else {
                Button(action: onReturnHome) {
                    AIscendButtonLabel(title: "Back to Dashboard")
                }
                .buttonStyle(AIscendButtonStyle(variant: .ghost))
            }

            if isPremium, let result {
                Button {
                    if let url = ReportPDFExport.makePDF(for: result) {
                        AIscendShareLinks.presentShareSheet(items: [url])
                    }
                } label: {
                    Label("Save report as PDF", systemImage: "doc.richtext")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("save-report-pdf")
            }

            if allowsPostResultActions, badgeCount > 0 {
                Button(action: onOpenStreakHub) {
                    Label("\(badgeCount) \(badgeCount == 1 ? "badge" : "badges") earned", systemImage: "rosette")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Data

    private var overallScore: Double? {
        result?.overallScoreValue.map { min(max($0, 0), 100) }
    }

    private var potentialLine: String? {
        guard let overall = overallScore,
              let potential = result?.potentialScoreValue,
              potential.isFinite
        else { return nil }
        let rounded = Int(min(max(potential, 0), 100).rounded())
        let gain = rounded - Int(overall.rounded())
        return gain > 0 ? "Potential \(rounded) · +\(gain) to unlock" : "Potential \(rounded)"
    }

    private var highlights: [DoneHighlight] {
        guard let scores = result?.payload.result.scores else { return [] }
        let all: [(String, Double?)] = [
            ("Eyes", scores.eyes),
            ("Jaw", scores.jaw),
            ("Side profile", scores.sideProfile),
            ("Skin", scores.skin)
        ]
        let visible = all.compactMap { name, value -> (String, Double)? in
            guard let value, value.isFinite else { return nil }
            guard isPremium || !Self.premiumLockedFeatures.contains(name) else { return nil }
            return (name, value)
        }
        let hasLockedScores = !isPremium && all.contains { name, value in
            value != nil && Self.premiumLockedFeatures.contains(name)
        }

        var items: [DoneHighlight] = []
        if let strongest = visible.max(by: { $0.1 < $1.1 }) {
            items.append(DoneHighlight(
                label: "Strongest",
                value: "\(strongest.0) \(Int(strongest.1.rounded()))",
                symbol: "star.fill",
                tint: AIscendTheme.Colors.accentMint
            ))
        }
        if hasLockedScores {
            items.append(DoneHighlight(
                label: "Focus first",
                value: "Unlock",
                symbol: "lock.fill",
                tint: AIscendTheme.Colors.accentGlow,
                isLocked: true
            ))
        } else if visible.count > 1, let weakest = visible.min(by: { $0.1 < $1.1 }) {
            items.append(DoneHighlight(
                label: "Focus first",
                value: "\(weakest.0) \(Int(weakest.1.rounded()))",
                symbol: "scope",
                tint: AIscendTheme.Colors.accentGlow
            ))
        }
        return items
    }

    private func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: style).impactOccurred()
        #endif
    }

    private func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(type)
        #endif
    }
}

private struct DoneHighlight: Identifiable {
    let label: String
    let value: String
    let symbol: String
    let tint: Color
    var isLocked = false

    var id: String { label }
}

private extension View {
    func doneEntrance(_ appeared: Bool, index: Int, reduceMotion: Bool) -> some View {
        self
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared || reduceMotion ? 0 : 14)
            .animation(
                ResultsMotion.animation(ResultsMotion.gentleSpring, reduceMotion: reduceMotion)
                    .delay(reduceMotion ? 0 : Double(index) * 0.07),
                value: appeared
            )
    }
}

private struct ResultsSuccessMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn = false

    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0, to: drawn || reduceMotion ? 1 : 0.001)
                .stroke(
                    LinearGradient(
                        colors: [AIscendTheme.Colors.accentCyan, AIscendTheme.Colors.accentGlow],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: 5, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            ResultsCheckmarkShape()
                .trim(from: 0, to: drawn || reduceMotion ? 1 : 0.001)
                .stroke(
                    AIscendTheme.Colors.accentGlow,
                    style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)
                )
                .padding(19)

            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(index == 1 ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.accentCyan)
                    .frame(width: 5, height: 5)
                    .offset(y: -49)
                    .rotationEffect(.degrees(Double(index) * 120 + 18))
                    .scaleEffect(drawn || reduceMotion ? 1 : 0.2)
                    .opacity(drawn || reduceMotion ? 0.78 : 0)
            }
        }
        .frame(width: 94, height: 94)
        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.22), radius: 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Scan completed successfully")
        .onAppear {
            guard !drawn else { return }
            withAnimation(ResultsMotion.animation(ResultsMotion.progressDraw, reduceMotion: reduceMotion)) {
                drawn = true
            }
        }
    }
}

private struct ResultsCheckmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.42, y: rect.maxY - rect.height * 0.18))
            path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.08, y: rect.minY + rect.height * 0.16))
        }
    }
}
