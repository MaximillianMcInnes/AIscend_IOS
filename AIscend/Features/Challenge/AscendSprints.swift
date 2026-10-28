//
//  AscendSprints.swift
//  AIscend
//
//  Two short, local challenges aimed at free users: a 7-day Kickstart Sprint
//  and a 14-day Glow-Up Sprint (unlocked by finishing the first). Progress is
//  read from the existing daily check-in, daily photo and scan signals, so
//  there is no separate tracking to keep in sync. Rewards are things the app
//  can actually grant: bonus free scans, XP and a badge.
//

import Foundation
import SwiftUI

enum AscendSprintKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case week
    case fortnight

    var id: String { rawValue }

    var days: Int { self == .week ? 7 : 14 }

    var title: String { self == .week ? "7-Day Kickstart Sprint" : "14-Day Glow-Up Sprint" }

    var shortTitle: String { self == .week ? "1-week sprint" : "2-week sprint" }

    var pitch: String {
        self == .week
            ? "Prove the habit. A week of small wins sets your baseline."
            : "Make it visible. Two weeks is long enough to see it in your photos."
    }

    var symbol: String { self == .week ? "bolt.fill" : "flame.fill" }

    var tint: Color { self == .week ? AIscendTheme.Colors.accentGlow : Color(hex: "FB923C") }

    var goals: [AscendSprintGoal] {
        switch self {
        case .week:
            [
                AscendSprintGoal(kind: .routineDays, target: 6, title: "Complete your routine on 6 of 7 days"),
                AscendSprintGoal(kind: .dailyPhotos, target: 3, title: "Take 3 daily progress photos")
            ]
        case .fortnight:
            [
                AscendSprintGoal(kind: .routineDays, target: 12, title: "Complete your routine on 12 of 14 days"),
                AscendSprintGoal(kind: .dailyPhotos, target: 7, title: "Take 7 daily progress photos"),
                AscendSprintGoal(kind: .faceScans, target: 1, title: "Finish with a fresh face scan")
            ]
        }
    }

    var reward: AscendSprintReward {
        switch self {
        case .week:
            AscendSprintReward(bonusScans: 1, xp: 300, badge: "Sprinter")
        case .fortnight:
            AscendSprintReward(bonusScans: 2, xp: 900, badge: "Glow-Up Finisher")
        }
    }
}

struct AscendSprintGoal: Identifiable, Hashable, Sendable {
    enum Kind: String, Hashable, Sendable {
        case routineDays
        case dailyPhotos
        case faceScans

        var symbol: String {
            switch self {
            case .routineDays: "checkmark.circle.fill"
            case .dailyPhotos: "camera.fill"
            case .faceScans: "faceid"
            }
        }
    }

    let kind: Kind
    let target: Int
    let title: String

    var id: String { kind.rawValue }
}

struct AscendSprintReward: Hashable, Sendable {
    let bonusScans: Int
    let xp: Int
    let badge: String

    var lines: [(symbol: String, text: String)] {
        [
            ("faceid", bonusScans == 1 ? "1 bonus free face scan" : "\(bonusScans) bonus free face scans"),
            ("sparkles", "+\(xp) XP"),
            ("rosette", "“\(badge)” badge")
        ]
    }
}

struct AscendSprintRun: Codable, Hashable, Sendable {
    var startedAt: Date
    var completedAt: Date?
    var rewardClaimed: Bool
    /// Face scans finished since the run started (the scan archive is async, so
    /// completions are counted as they happen).
    var scansCompleted: Int
}

struct AscendSprintProgress: Sendable {
    let kind: AscendSprintKind
    let dayNumber: Int
    let goalCounts: [AscendSprintGoal.Kind: Int]
    let completedDays: Set<Int>
    let isExpired: Bool

    func count(for goal: AscendSprintGoal) -> Int { min(goalCounts[goal.kind] ?? 0, goal.target) }

    var isComplete: Bool {
        kind.goals.allSatisfy { (goalCounts[$0.kind] ?? 0) >= $0.target }
    }

    var fraction: Double {
        let goals = kind.goals
        guard !goals.isEmpty else { return 0 }
        return goals.reduce(0) { $0 + Double(count(for: $1)) / Double($1.target) } / Double(goals.count)
    }
}

@MainActor
final class AscendSprintStore: ObservableObject {
    static let shared = AscendSprintStore()

    @Published private(set) var runs: [AscendSprintKind: AscendSprintRun] = [:]
    @Published private(set) var completedKinds: Set<AscendSprintKind> = []
    @Published var justClaimed: AscendSprintKind?

    private let defaults: UserDefaults
    private let runsKey = "aiscend.sprints.runs.v1"
    private let completedKey = "aiscend.sprints.completed.v1"
    private var scanObserver: NSObjectProtocol?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
        scanObserver = NotificationCenter.default.addObserver(
            forName: .aiscendScanCompleted,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.recordScanCompleted() }
        }
    }

    /// The sprint to show: an active run first, otherwise the next one to start.
    var featuredKind: AscendSprintKind? {
        if let active = AscendSprintKind.allCases.first(where: { runs[$0] != nil && runs[$0]?.rewardClaimed == false }) {
            return active
        }
        return AscendSprintKind.allCases.first { isUnlocked($0) && !completedKinds.contains($0) }
    }

    func isUnlocked(_ kind: AscendSprintKind) -> Bool {
        kind == .week || completedKinds.contains(.week)
    }

    func start(_ kind: AscendSprintKind, now: Date = .now) {
        guard isUnlocked(kind) else { return }
        runs[kind] = AscendSprintRun(startedAt: Calendar.current.startOfDay(for: now), completedAt: nil, rewardClaimed: false, scansCompleted: 0)
        persist()
        AnalyticsManager.logRaw("ascend_sprint_started", parameters: ["sprint": kind.rawValue])
    }

    func restart(_ kind: AscendSprintKind) {
        start(kind)
    }

    func progress(
        for kind: AscendSprintKind,
        checkIns: DailyCheckInStore,
        photos: DailyPhotoStore,
        now: Date = .now
    ) -> AscendSprintProgress? {
        guard let run = runs[kind] else { return nil }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: run.startedAt)
        let today = calendar.startOfDay(for: now)
        let elapsed = (calendar.dateComponents([.day], from: start, to: today).day ?? 0)
        let windowDays = min(elapsed + 1, kind.days)

        var routineDays = Set<Int>()
        var photoDays = 0
        for offset in 0..<max(windowDays, 1) {
            guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
            if checkIns.routineCompletionCount(days: 1, now: date) > 0 {
                routineDays.insert(offset + 1)
            }
            if photos.entriesByDay[DailyPhotoStore.ymd(for: date)] != nil {
                photoDays += 1
            }
        }

        return AscendSprintProgress(
            kind: kind,
            dayNumber: min(elapsed + 1, kind.days),
            goalCounts: [
                .routineDays: routineDays.count,
                .dailyPhotos: photoDays,
                .faceScans: run.scansCompleted
            ],
            completedDays: routineDays,
            isExpired: elapsed >= kind.days
        )
    }

    func claimReward(for kind: AscendSprintKind, gamification: GamificationStore?, streakDays: Int) {
        guard var run = runs[kind], !run.rewardClaimed else { return }
        run.rewardClaimed = true
        run.completedAt = .now
        runs[kind] = run
        completedKinds.insert(kind)
        persist()

        let reward = kind.reward
        PremiumAccessManager.shared.grantBonusScans(reward.bonusScans)
        gamification?.awardXP(
            reason: .achievementUnlocked,
            title: kind.title,
            baseAmount: reward.xp,
            streakDays: 0
        )
        justClaimed = kind
        AIscendHaptics.success()
        AnalyticsManager.logRaw("ascend_sprint_reward_claimed", parameters: ["sprint": kind.rawValue])
    }

    private func recordScanCompleted() {
        var changed = false
        for kind in AscendSprintKind.allCases {
            guard var run = runs[kind], !run.rewardClaimed else { continue }
            run.scansCompleted += 1
            runs[kind] = run
            changed = true
        }
        if changed { persist() }
    }

    private func load() {
        if let data = defaults.data(forKey: runsKey),
           let decoded = try? JSONDecoder().decode([String: AscendSprintRun].self, from: data) {
            runs = Dictionary(uniqueKeysWithValues: decoded.compactMap { key, value in
                AscendSprintKind(rawValue: key).map { ($0, value) }
            })
        }
        let completed = defaults.stringArray(forKey: completedKey) ?? []
        completedKinds = Set(completed.compactMap(AscendSprintKind.init(rawValue:)))
    }

    private func persist() {
        let encodable = Dictionary(uniqueKeysWithValues: runs.map { ($0.key.rawValue, $0.value) })
        if let data = try? JSONEncoder().encode(encodable) {
            defaults.set(data, forKey: runsKey)
        }
        defaults.set(completedKinds.map(\.rawValue), forKey: completedKey)
    }
}

// MARK: - Home card

struct AscendSprintsCard: View {
    @ObservedObject var checkIns: DailyCheckInStore
    @ObservedObject var photos: DailyPhotoStore
    var gamification: GamificationStore? = nil
    let isPremium: Bool
    var onUpgrade: () -> Void = {}

    @ObservedObject private var store = AscendSprintStore.shared
    @State private var showingDetail = false

    var body: some View {
        if let kind = store.featuredKind {
            Button { showingDetail = true } label: {
                card(for: kind)
            }
            .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.985, pressedOpacity: 0.96))
            .accessibilityIdentifier("ascend-sprint-card")
            .sheet(isPresented: $showingDetail) {
                AscendSprintDetailView(
                    kind: kind,
                    checkIns: checkIns,
                    photos: photos,
                    gamification: gamification,
                    isPremium: isPremium,
                    onUpgrade: {
                        showingDetail = false
                        onUpgrade()
                    }
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
        }
    }

    private func card(for kind: AscendSprintKind) -> some View {
        let progress = store.progress(for: kind, checkIns: checkIns, photos: photos)

        return HStack(spacing: AIscendTheme.Spacing.medium) {
            ZStack {
                Circle()
                    .stroke(kind.tint.opacity(0.18), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: progress?.fraction ?? 0)
                    .stroke(kind.tint, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: kind.symbol)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(kind.tint)
            }
            .frame(width: 56, height: 56)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    AIscendBadge(title: kind.shortTitle, symbol: "trophy.fill", style: .accent)
                    if let progress, progress.isComplete {
                        AIscendBadge(title: "Reward ready", symbol: "gift.fill", style: .accent)
                    }
                }
                Text(kind.title)
                    .aiscendTextStyle(.cardTitle)
                Text(subtitle(kind: kind, progress: progress))
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(kind.tint)
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [kind.tint.opacity(0.20), AIscendTheme.Colors.surfaceMuted.opacity(0.95)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(kind.tint.opacity(0.35), lineWidth: 1)
        )
    }

    private func subtitle(kind: AscendSprintKind, progress: AscendSprintProgress?) -> String {
        guard let progress else {
            return "Earn \(kind.reward.lines[0].text) + \(kind.reward.xp) XP. Tap to start."
        }
        if progress.isComplete { return "You did it. Tap to claim your reward." }
        if progress.isExpired { return "This run ended. Tap to try again." }
        return "Day \(progress.dayNumber) of \(kind.days) · \(Int((progress.fraction * 100).rounded()))% done"
    }
}

// MARK: - Detail

struct AscendSprintDetailView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let kind: AscendSprintKind
    @ObservedObject var checkIns: DailyCheckInStore
    @ObservedObject var photos: DailyPhotoStore
    var gamification: GamificationStore?
    let isPremium: Bool
    let onUpgrade: () -> Void

    @ObservedObject private var store = AscendSprintStore.shared
    @State private var celebrate = false

    var body: some View {
        let progress = store.progress(for: kind, checkIns: checkIns, photos: photos)
        let claimed = store.runs[kind]?.rewardClaimed == true

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                VStack(alignment: .leading, spacing: 8) {
                    Label(kind.shortTitle, systemImage: kind.symbol)
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .textCase(.uppercase)
                        .tracking(1.2)
                        .foregroundStyle(kind.tint)
                    Text(kind.title)
                        .font(.system(size: 30, weight: .black, design: .rounded))
                    Text(kind.pitch)
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                dayTrack(progress: progress)

                VStack(spacing: AIscendTheme.Spacing.small) {
                    ForEach(kind.goals) { goal in
                        goalRow(goal, count: progress?.count(for: goal) ?? 0)
                    }
                }

                rewardCard(claimed: claimed)

                actionButton(progress: progress, claimed: claimed)

                if !isPremium {
                    Button(action: onUpgrade) {
                        HStack(spacing: 10) {
                            Image(systemName: "crown.fill")
                                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            Text("Premium members sprint with unlimited scans and the full routine — every day counts more.")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .padding(AIscendTheme.Spacing.medium)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(AIscendTheme.Colors.accentPrimary.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(AIscendTheme.Spacing.large)
        }
        .background(
            LinearGradient(colors: [kind.tint.opacity(0.18), AIscendTheme.Colors.appBackground], startPoint: .top, endPoint: .center)
                .ignoresSafeArea()
        )
        .background(AIscendTheme.Colors.appBackground.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .overlay {
            if celebrate {
                SprintCelebrationOverlay(kind: kind) { celebrate = false }
                    .transition(.opacity)
            }
        }
    }

    private func dayTrack(progress: AscendSprintProgress?) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
        return LazyVGrid(columns: columns, spacing: 6) {
            ForEach(1...kind.days, id: \.self) { day in
                let done = progress?.completedDays.contains(day) == true
                let isToday = progress?.dayNumber == day && progress?.isExpired == false
                VStack(spacing: 4) {
                    ZStack {
                        Circle()
                            .fill(done ? kind.tint : Color.white.opacity(0.06))
                        if done {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .black))
                                .foregroundStyle(.black)
                        } else {
                            Text("\(day)")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        }
                    }
                    .frame(width: 34, height: 34)
                    .overlay(Circle().stroke(isToday ? kind.tint : .clear, lineWidth: 2).padding(-3))
                }
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.04)))
    }

    private func goalRow(_ goal: AscendSprintGoal, count: Int) -> some View {
        let done = count >= goal.target
        return HStack(spacing: AIscendTheme.Spacing.medium) {
            Image(systemName: done ? "checkmark.circle.fill" : goal.kind.symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(done ? AIscendTheme.Colors.success : kind.tint)
                .frame(width: 36, height: 36)
                .background(Circle().fill((done ? AIscendTheme.Colors.success : kind.tint).opacity(0.14)))
            VStack(alignment: .leading, spacing: 6) {
                Text(goal.title)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                SwiftUI.ProgressView(value: Double(count), total: Double(goal.target))
                    .tint(done ? AIscendTheme.Colors.success : kind.tint)
            }
            Text("\(count)/\(goal.target)")
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(AIscendTheme.Colors.surfaceGlass.opacity(0.8)))
    }

    private func rewardCard(claimed: Bool) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Label(claimed ? "Reward claimed" : "Your reward", systemImage: "gift.fill")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(kind.tint)
            ForEach(Array(kind.reward.lines.enumerated()), id: \.offset) { _, line in
                Label(line.text, systemImage: line.symbol)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
            }
            if kind == .week {
                Label("Unlocks the 14-Day Glow-Up Sprint", systemImage: "lock.open.fill")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(kind.tint.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(kind.tint.opacity(0.3), lineWidth: 1))
    }

    @ViewBuilder
    private func actionButton(progress: AscendSprintProgress?, claimed: Bool) -> some View {
        if claimed {
            Label("Completed", systemImage: "checkmark.seal.fill")
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.success)
                .frame(maxWidth: .infinity)
        } else if let progress, progress.isComplete {
            Button {
                store.claimReward(for: kind, gamification: gamification, streakDays: checkIns.snapshot.currentStreak)
                withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.8)) { celebrate = true }
            } label: {
                AIscendButtonLabel(title: "Claim reward", leadingSymbol: "gift.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
        } else if progress == nil || progress?.isExpired == true {
            Button {
                AIscendHaptics.softImpact()
                store.start(kind)
            } label: {
                AIscendButtonLabel(title: progress == nil ? "Start the sprint" : "Start a new run", leadingSymbol: "flag.checkered")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
        } else {
            Text("Keep going — today counts once your routine is done.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .frame(maxWidth: .infinity)
        }
    }
}

private struct SprintCelebrationOverlay: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let kind: AscendSprintKind
    let onDone: () -> Void

    @State private var burst = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.85).ignoresSafeArea()
            ForEach(0..<18, id: \.self) { index in
                let angle = Double(index) / 18 * 2 * .pi
                Circle()
                    .fill(index.isMultiple(of: 2) ? kind.tint : AIscendTheme.Colors.accentGlow)
                    .frame(width: 10, height: 10)
                    .offset(x: burst ? cos(angle) * 150 : 0, y: burst ? sin(angle) * 150 : 0)
                    .opacity(burst ? 0 : 1)
            }
            VStack(spacing: AIscendTheme.Spacing.medium) {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 64, weight: .bold))
                    .foregroundStyle(kind.tint)
                    .scaleEffect(burst ? 1 : 0.4)
                Text("Sprint complete")
                    .font(.system(size: 30, weight: .black, design: .rounded))
                Text("\(kind.reward.lines[0].text) added · +\(kind.reward.xp) XP · “\(kind.reward.badge)” badge")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                Button("Nice", action: onDone)
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                    .frame(maxWidth: 220)
            }
            .padding(AIscendTheme.Spacing.large)
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.7)) { burst = true }
        }
    }
}
