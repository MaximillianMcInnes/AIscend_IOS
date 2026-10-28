//
//  GrowthHubView.swift
//  AIscend
//

import SwiftUI

struct GrowthHubView: View {
    let userID: String
    @ObservedObject var journey: GrowthJourneyCoordinator
    let service: GrowthSystemService
    @ObservedObject var notificationManager: NotificationManager
    let onStartNextAction: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var builderKind: GrowthHabitPlanKind?
    @State private var automaticityPlan: GrowthHabitPlan?
    @State private var showingNewChapterSetup = false
    @State private var ringsRevealed = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                header
                dueCards
                habitPlansSection
                weeklySection
                GrowthProgressTimelineView(userID: userID, onNextMove: onStartNextAction)
                ascendTogetherSection
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.vertical, AIscendTheme.Spacing.large)
        }
        .background(AIscendBackdrop())
        .accessibilityIdentifier("growth-hub-root")
        .navigationTitle("Growth")
        .navigationBarTitleDisplayMode(.inline)
        .preferredColorScheme(.dark)
        .sheet(item: $builderKind) { kind in
            HabitBuilderFlowView(userID: userID, kind: kind) { plan in
                try await journey.saveHabitPlan(plan)
                await journey.reconcile(
                    trigger: .planChange,
                    userID: userID,
                    service: service,
                    notificationManager: notificationManager,
                    timeZoneIdentifier: TimeZone.current.identifier
                )
            }
        }
        .sheet(item: $automaticityPlan) { plan in
            HabitAutomaticityCheckInView(plan: plan) { checkIn in
                try await journey.recordAutomaticityCheckIn(checkIn)
            }
        }
        .sheet(isPresented: $showingNewChapterSetup) {
            NewChapterSetupView(userID: userID, journey: journey) {
                onStartNextAction()
            }
        }
        .task(id: userID) {
            await journey.reconcile(
                trigger: .foreground,
                userID: userID,
                service: service,
                notificationManager: notificationManager,
                timeZoneIdentifier: TimeZone.current.identifier
            )
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.9, dampingFraction: 0.8).delay(0.15)) {
                ringsRevealed = true
            }
        }
    }

    // MARK: Header

    private var overallAdherence: Double {
        let plans = activeHabitPlans
        guard !plans.isEmpty else { return 0 }
        let total = plans.reduce(0.0) { sum, plan in
            let values = journey.opportunities.filter { $0.habitPlanID == plan.id }
            return sum + GrowthHabitMetricsCalculator().calculate(values).opportunityAdherence
        }
        return total / Double(plans.count)
    }

    private var weeklyMeaningfulText: String {
        guard let report = journey.latestWeeklyReport?.report else { return "—" }
        return "\(report.meaningfulDays)/\(max(report.eligibleDays, 1))"
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.large) {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.08), lineWidth: 12)
                    Circle()
                        .trim(from: 0, to: ringsRevealed ? max(overallAdherence, 0.02) : 0)
                        .stroke(
                            AngularGradient(
                                colors: [AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentGlow, AIscendTheme.Colors.accentMint],
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 12, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.5), radius: 10)
                    VStack(spacing: 0) {
                        Text("\(Int((overallAdherence * 100).rounded()))%")
                            .font(.system(size: 26, weight: .black, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .monospacedDigit()
                        Text("on track")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }
                }
                .frame(width: 118, height: 118)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    AIscendBadge(title: "Growth", symbol: "arrow.up.right.circle.fill", style: .accent)
                    Text("Build what lasts")
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Small daily wins, tracked honestly, compound into the glow-up.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: AIscendTheme.Spacing.small) {
                heroStat(value: "\(activeHabitPlans.count)", label: "Habits", symbol: "repeat.circle.fill")
                heroStat(value: weeklyMeaningfulText, label: "Good days", symbol: "calendar")
                heroStat(value: journey.habitPlans.isEmpty ? "Start" : "Live", label: "Status", symbol: "bolt.fill")
            }

            Button(action: onStartNextAction) {
                AIscendButtonLabel(title: "Do today’s next action", leadingSymbol: "play.fill", trailingSymbol: "arrow.right")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .frame(minHeight: 44)
        }
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [AIscendTheme.Colors.accentDeep.opacity(0.55), AIscendTheme.Colors.surfaceMuted.opacity(0.95)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(AIscendTheme.Colors.accentGlow.opacity(0.25), lineWidth: 1))
    }

    private func heroStat(value: String, label: String, symbol: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
            Text(value)
                .font(.system(size: 18, weight: .black, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .monospacedDigit()
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(0.22)))
    }

    // MARK: Due cards

    @ViewBuilder
    private var dueCards: some View {
        if let offer = journey.newChapterOffer, offer.shouldOffer {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                Image(systemName: "sunrise.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Color(hex: "FB923C"))
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(Color(hex: "FB923C").opacity(0.16)))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Fresh start?")
                        .aiscendTextStyle(.cardTitle)
                    Text("You’ve been away \(offer.absenceDays) days. Keep your history, clear the backlog, and restart with one tiny action.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Start a new chapter") { showingNewChapterSetup = true }
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color(hex: "FB923C"))
                        .padding(.top, 2)
                }
            }
            .padding(AIscendTheme.Spacing.medium)
            .aiscendPanel(.standard)
        }

        ForEach(journey.habitPlans.filter { journey.dueAutomaticityPlanIDs.contains($0.id) }, id: \.id) { plan in
            Button {
                automaticityPlan = plan
            } label: {
                HStack(spacing: AIscendTheme.Spacing.medium) {
                    Image(systemName: "brain.head.profile.fill")
                        .font(.title2)
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Is “\(plan.title)” sticking?")
                            .font(.headline)
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        Text("30-second check-in on how automatic it feels.")
                            .font(.subheadline)
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                .padding(AIscendTheme.Spacing.medium)
                .aiscendPanel(.standard)
            }
            .buttonStyle(.plain)
            .frame(minHeight: 44)
        }
    }

    // MARK: Habits

    private var habitPlansSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            DashboardSectionHeading(
                eyebrow: "Your habits",
                title: "Habits",
                subtitle: "Tie each habit to a cue you already do. Keep the minimum tiny — you can always do more."
            )

            HStack(spacing: AIscendTheme.Spacing.small) {
                habitActionTile(
                    title: "Build a habit",
                    detail: "Start something new",
                    symbol: "plus.circle.fill",
                    tint: AIscendTheme.Colors.accentGlow,
                    identifier: "growth-build-habit"
                ) { builderKind = .formation }
                habitActionTile(
                    title: "Break a habit",
                    detail: "Swap an old one out",
                    symbol: "arrow.triangle.swap",
                    tint: Color(hex: "FB923C"),
                    identifier: "growth-replace-habit"
                ) { builderKind = .replacement }
            }

            if journey.habitPlans.isEmpty {
                HStack(spacing: AIscendTheme.Spacing.medium) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    Text("No habits yet. Tap “Build a habit” and pick a template — it takes 10 seconds.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(AIscendTheme.Spacing.medium)
                .aiscendPanel(.standard)
            } else {
                ForEach(activeHabitPlans) { plan in
                    habitPlanCard(plan)
                }
            }
        }
    }

    private func habitActionTile(
        title: String,
        detail: String,
        symbol: String,
        tint: Color,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(tint)
                Text(title)
                    .aiscendTextStyle(.cardTitle)
                Text(detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: [tint.opacity(0.18), AIscendTheme.Colors.surfaceMuted.opacity(0.9)], startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(tint.opacity(0.3), lineWidth: 1))
        }
        .buttonStyle(PressableScaleButtonStyle())
        .accessibilityIdentifier(identifier)
    }

    private var activeHabitPlans: [GrowthHabitPlan] {
        journey.habitPlans.filter { $0.status != .archived }
    }

    private func habitPlanCard(_ plan: GrowthHabitPlan) -> some View {
        let values = journey.opportunities.filter { $0.habitPlanID == plan.id }
        let metrics = GrowthHabitMetricsCalculator().calculate(values)
        let tint = plan.kind == .replacement ? Color(hex: "FB923C") : AIscendTheme.Colors.accentGlow

        return HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            ZStack {
                Circle().stroke(tint.opacity(0.15), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: ringsRevealed ? max(metrics.opportunityAdherence, 0.02) : 0)
                    .stroke(tint, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int((metrics.opportunityAdherence * 100).rounded()))%")
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
            }
            .frame(width: 60, height: 60)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(plan.title)
                        .aiscendTextStyle(.cardTitle)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(plan.status.rawValue.capitalized)
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .foregroundStyle(tint)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(tint.opacity(0.14)))
                }
                HStack(spacing: 6) {
                    Text(plan.observableCue)
                        .lineLimit(1)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 9, weight: .black))
                    Text(plan.minimumResponse)
                        .lineLimit(1)
                }
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                Text("Done \(metrics.completionCount) of \(metrics.validOpportunityCount) chances")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.standard)
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(Int(metrics.opportunityAdherence * 100)) percent on track")
    }

    // MARK: Weekly

    @ViewBuilder
    private var weeklySection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            DashboardSectionHeading(
                eyebrow: "Every Sunday",
                title: "Weekly Ascend",
                subtitle: "Your week in one card — what went well and the one thing to focus on next."
            )
            if let record = journey.latestWeeklyReport {
                NavigationLink {
                    WeeklyAscendReportView(report: record.report, onShare: nil, onNextAction: onStartNextAction)
                } label: {
                    HStack(spacing: AIscendTheme.Spacing.medium) {
                        VStack(spacing: 2) {
                            Text("\(record.report.meaningfulDays)")
                                .font(.system(size: 30, weight: .black, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            Text("of \(record.report.eligibleDays) days")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                        }
                        .frame(width: 76)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Next focus")
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                            Text(record.report.nextPriority)
                                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                                .lineLimit(2)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }
                    .padding(AIscendTheme.Spacing.medium)
                    .aiscendPanel(.standard)
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: AIscendTheme.Spacing.medium) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    Text("Your first weekly report arrives Sunday evening.")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                }
                .padding(AIscendTheme.Spacing.medium)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aiscendPanel(.standard)
            }
        }
    }

    // MARK: Ascend Together

    private var ascendTogetherSection: some View {
        NavigationLink {
            AscendTogetherView(userID: userID)
        } label: {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                Image(systemName: "person.2.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Color(hex: "38BDF8"))
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(Color(hex: "38BDF8").opacity(0.16)))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Ascend Together")
                        .aiscendTextStyle(.cardTitle)
                    Text("Team up with 1–3 friends. Private, no leaderboards — just keeping each other honest.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: "38BDF8").opacity(0.16), AIscendTheme.Colors.surfaceMuted.opacity(0.9)], startPoint: .leading, endPoint: .trailing))
            )
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color(hex: "38BDF8").opacity(0.28), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .frame(minHeight: 44)
    }
}

extension GrowthHabitPlanKind: Identifiable {
    var id: String { rawValue }
}

private struct NewChapterSetupView: View {
    let userID: String
    @ObservedObject var journey: GrowthJourneyCoordinator
    let onStartAction: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var domain = GrowthDomain.facialAesthetics
    @State private var anchorTitle = "After my morning routine"
    @State private var difficulty = GrowthDifficulty.low
    @State private var isStarting = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Goal") {
                    Picker("Current priority", selection: $domain) {
                        ForEach(GrowthDomain.currentDomains) { value in
                            Text(value.rawValue.replacingOccurrences(of: "_", with: " ").capitalized).tag(value)
                        }
                    }
                }
                Section("Context") {
                    TextField("Observable cue", text: $anchorTitle)
                    Text("Stale backlog is discarded. Lifetime history stays intact.")
                        .font(.footnote)
                }
                Section("Starting difficulty") {
                    Picker("Difficulty", selection: $difficulty) {
                        Text("Very low").tag(GrowthDifficulty.veryLow)
                        Text("Low").tag(GrowthDifficulty.low)
                        Text("Adaptive").tag(GrowthDifficulty.adaptive)
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    Button("Start one minimum action") { start() }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .disabled(anchorTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isStarting)
                }
            }
            .navigationTitle("New Chapter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func start() {
        isStarting = true
        let goal = GrowthGoal(
            id: "new_chapter|\(domain.rawValue)",
            title: domain.rawValue.replacingOccurrences(of: "_", with: " ").capitalized,
            domain: domain,
            source: "new_chapter_reconfirmation"
        )
        let anchor = GrowthContextAnchor(
            id: "new_chapter_cue",
            title: anchorTitle,
            detail: anchorTitle,
            source: "new_chapter_reconfirmation"
        )
        Task {
            _ = try? await journey.startNewChapter(
                userID: userID,
                goals: [goal],
                reason: "user_confirmed_restart",
                contextAnchor: anchor,
                difficulty: difficulty
            )
            dismiss()
            onStartAction()
        }
    }
}

private struct HabitRiskBoundary {
    private static let terms = [
        "addiction", "withdrawal", "anorexia", "bulimia", "binge", "self harm",
        "alcohol dependence", "opioid", "purging", "eating disorder"
    ]

    static func requiresProfessionalSupport(_ text: String) -> Bool {
        let normalized = text.lowercased()
        return terms.contains { normalized.contains($0) }
    }
}

struct HabitBuilderFlowView: View {
    let userID: String
    let kind: GrowthHabitPlanKind
    let onSave: (GrowthHabitPlan) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var cue = ""
    @State private var target = ""
    @State private var minimum = ""
    @State private var light = ""
    @State private var full = ""
    @State private var environment = ""
    @State private var enjoyment = ""
    @State private var obstacle = ""
    @State private var fallback = ""
    @State private var portable = ""
    @State private var accountability = false
    @State private var oldFunction = ""
    @State private var intercept = ""
    @State private var strategy: GrowthReplacementStrategy = .substitution
    @State private var stressFallback = ""
    @State private var hour = 8
    @State private var domain = GrowthDomain.facialAesthetics
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var boundaryTriggered: Bool {
        kind == .replacement && HabitRiskBoundary.requiresProfessionalSupport(
            [title, target, oldFunction, stressFallback].joined(separator: " ")
        )
    }

    private var canSave: Bool {
        !boundaryTriggered && [title, cue, target, minimum, light, full, environment, obstacle, fallback, portable]
            .allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            && (kind == .formation || !intercept.isEmpty && !stressFallback.isEmpty)
    }

    var body: some View {
        NavigationStack {
            Form {
                if kind == .formation {
                    Section {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(HabitTemplate.all) { template in
                                    Button { apply(template) } label: {
                                        VStack(alignment: .leading, spacing: 6) {
                                            Image(systemName: template.symbol)
                                                .font(.system(size: 18, weight: .bold))
                                                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                            Text(template.title)
                                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                                .lineLimit(2)
                                        }
                                        .frame(width: 118, height: 88, alignment: .topLeading)
                                        .padding(10)
                                        .background(
                                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                .fill(title == template.title ? AIscendTheme.Colors.accentPrimary.opacity(0.35) : AIscendTheme.Colors.surfaceGlass)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    } header: {
                        Text("Quick start — tap a template")
                    } footer: {
                        Text("Templates fill everything in. Tweak anything below, then Save.")
                    }
                }

                Section("Cue and response") {
                    TextField(kind == .replacement ? "Competing response name" : "Habit name", text: $title)
                    TextField("Observable cue or opportunity", text: $cue, axis: .vertical)
                    TextField(kind == .replacement ? "Competing response to record" : "Target response", text: $target, axis: .vertical)
                    Picker("Growth area", selection: $domain) {
                        ForEach(GrowthDomain.currentDomains) { value in
                            Text(value.rawValue.replacingOccurrences(of: "_", with: " ").capitalized).tag(value)
                        }
                    }
                    Stepper("Preferred hour: \(hour):00", value: $hour, in: 0...23)
                }

                Section("Minimum, light, and full") {
                    TextField("60–120 second minimum", text: $minimum, axis: .vertical)
                    TextField("Light version", text: $light, axis: .vertical)
                    TextField("Full optional version", text: $full, axis: .vertical)
                    Text("The minimum never scales. AIscend only recommends expanding the optional target after 80% adherence for two consecutive weeks.")
                        .font(.footnote)
                }

                Section("Make starting easier") {
                    TextField("Environment preparation", text: $environment, axis: .vertical)
                    TextField("Optional enjoyment pairing", text: $enjoyment, axis: .vertical)
                    TextField("Predictable obstacle", text: $obstacle, axis: .vertical)
                    TextField("Coping fallback", text: $fallback, axis: .vertical)
                    TextField("Portable or travel version", text: $portable, axis: .vertical)
                    Toggle("Optional accountability", isOn: $accountability)
                }

                if kind == .replacement {
                    Section("Replacement strategy") {
                        TextField("What function did the old response serve?", text: $oldFunction, axis: .vertical)
                        TextField("Earliest interceptable step", text: $intercept, axis: .vertical)
                        Picker("Strategy", selection: $strategy) {
                            ForEach(GrowthReplacementStrategy.allCases) { Text($0.title).tag($0) }
                        }
                        TextField("Stress-specific fallback", text: $stressFallback, axis: .vertical)
                    }

                    Section("Health boundary") {
                        Text("Habit coaching is not treatment. Addiction, withdrawal, eating disorders, self-harm, and medical-risk behavior need qualified professional support.")
                            .font(.footnote)
                        if boundaryTriggered {
                            Label("This plan needs professional support and cannot be represented as ordinary habit coaching.", systemImage: "cross.case.fill")
                                .foregroundStyle(.orange)
                        }
                    }
                }

                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(.red) }
                }
            }
            .navigationTitle(kind == .replacement ? "Replace a habit" : "Build a habit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!canSave || isSaving)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func apply(_ template: HabitTemplate) {
        AIscendHaptics.selection()
        title = template.title
        cue = template.cue
        target = template.target
        minimum = template.minimum
        light = template.light
        full = template.full
        environment = template.environment
        obstacle = template.obstacle
        fallback = template.fallback
        portable = template.portable
        hour = template.hour
        domain = template.domain
    }

    private func save() {
        isSaving = true
        errorMessage = nil
        let id = "habit|\(userID)|\(UUID().uuidString.lowercased())"
        let anchor = GrowthContextAnchor(id: "cue|\(id)", title: cue, detail: cue, source: "habit_builder")
        let plan = GrowthHabitPlan(
            id: id,
            userID: userID,
            kind: kind,
            title: title,
            domain: domain,
            actionID: "action|\(id)",
            observableCue: cue,
            contextAnchor: anchor,
            scheduledWindow: GrowthScheduledWindow(
                start: GrowthClockTime(hour: hour, minute: 0),
                timeZoneIdentifier: TimeZone.current.identifier,
                weekdayNumbers: Array(1...7),
                anchorID: anchor.id
            ),
            targetResponse: target,
            minimumResponse: minimum,
            lightResponse: light,
            fullResponse: full,
            environmentPreparation: environment,
            enjoymentPairing: enjoyment.isEmpty ? nil : enjoyment,
            predictableObstacle: obstacle,
            copingFallback: fallback,
            portableVersion: portable,
            accountabilityEnabled: accountability,
            unwantedResponse: kind == .replacement ? title : nil,
            unwantedResponseFunction: kind == .replacement ? oldFunction : nil,
            earliestInterceptionPoint: kind == .replacement ? intercept : nil,
            replacementStrategy: kind == .replacement ? strategy : nil,
            stressFallback: kind == .replacement ? stressFallback : nil
        )
        Task {
            do {
                try await onSave(plan)
                dismiss()
            } catch {
                errorMessage = "The plan could not be saved. Try again."
                isSaving = false
            }
        }
    }
}

/// Ready-made habits so building one is a tap, not a ten-field form.
struct HabitTemplate: Identifiable {
    let title: String
    let symbol: String
    let cue: String
    let target: String
    let minimum: String
    let light: String
    let full: String
    let environment: String
    let obstacle: String
    let fallback: String
    let portable: String
    let hour: Int
    let domain: GrowthDomain

    var id: String { title }

    static let all: [HabitTemplate] = [
        HabitTemplate(
            title: "Morning SPF", symbol: "sun.max.fill",
            cue: "After I brush my teeth in the morning",
            target: "apply SPF 30+ to face and neck",
            minimum: "apply a pea-sized amount of SPF",
            light: "SPF on face, neck and ears",
            full: "SPF plus reapply at lunch",
            environment: "Keep SPF next to my toothbrush",
            obstacle: "Running late",
            fallback: "Use an SPF moisturiser in one step",
            portable: "Travel-size SPF in my bag",
            hour: 8, domain: .skin
        ),
        HabitTemplate(
            title: "Tongue posture check", symbol: "mouth.fill",
            cue: "When I sit down at my desk",
            target: "rest my whole tongue on the roof of my mouth",
            minimum: "one 30-second tongue-posture reset",
            light: "three resets during the day",
            full: "resets every hour with nasal breathing",
            environment: "Sticky note on my screen",
            obstacle: "Forgetting while focused",
            fallback: "Reset at every meal instead",
            portable: "Reset when I get on transport",
            hour: 10, domain: .facialAesthetics
        ),
        HabitTemplate(
            title: "Water on waking", symbol: "drop.fill",
            cue: "When I get out of bed",
            target: "drink a full glass of water",
            minimum: "a few sips of water",
            light: "one full glass",
            full: "a glass plus electrolytes",
            environment: "Fill a bottle and leave it by my bed",
            obstacle: "Not thirsty in the morning",
            fallback: "Drink it with breakfast",
            portable: "Carry a bottle",
            hour: 7, domain: .nutrition
        ),
        HabitTemplate(
            title: "Night skincare", symbol: "moon.stars.fill",
            cue: "After I brush my teeth at night",
            target: "cleanse and moisturise",
            minimum: "rinse face and moisturise",
            light: "cleanse and moisturise",
            full: "cleanse, treatment serum and moisturise",
            environment: "Products lined up by the sink",
            obstacle: "Too tired",
            fallback: "Micellar wipe and moisturiser",
            portable: "Travel minis in a wash bag",
            hour: 22, domain: .skin
        ),
        HabitTemplate(
            title: "Posture reset", symbol: "figure.stand",
            cue: "Every time I stand up from my chair",
            target: "roll shoulders back and tuck my chin",
            minimum: "one chin tuck",
            light: "five chin tucks and a shoulder roll",
            full: "a two-minute wall posture drill",
            environment: "Phone reminder on the hour",
            obstacle: "Long meetings",
            fallback: "Do it after each meeting",
            portable: "Works anywhere",
            hour: 11, domain: .fitnessBody
        )
    ]
}

struct HabitAutomaticityCheckInView: View {
    let plan: GrowthHabitPlan
    let onSave: (HabitAutomaticityCheckIn) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var responses = [4, 4, 4, 4]
    @State private var isSaving = false

    private let statements = [
        "I do this automatically.",
        "I do this without having to consciously remember.",
        "I do this without thinking.",
        "I start doing this before I realise I’m doing it."
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Rate each statement from 1 (strongly disagree) to 7 (strongly agree). This is self-reported automaticity, not a diagnosis.")
                        .font(.subheadline)
                }
                ForEach(statements.indices, id: \.self) { index in
                    Section(statements[index]) {
                        Stepper("Response: \(responses[index]) of 7", value: $responses[index], in: 1...7)
                            .accessibilityValue("\(responses[index]) out of 7")
                    }
                }
            }
            .navigationTitle("Automaticity")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(isSaving)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func save() {
        isSaving = true
        let zone = TimeZone.current.identifier
        let now = Date.now
        let checkIn = HabitAutomaticityCheckIn(
            id: "srbai|\(plan.id)|\(Int(now.timeIntervalSince1970))",
            userID: plan.userID,
            habitPlanID: plan.id,
            actionID: plan.actionID,
            responses: responses,
            dateKey: GrowthCalendar(timeZoneIdentifier: zone).dateKey(for: now),
            timeZoneIdentifier: zone,
            recordedAt: now
        )
        Task {
            do { try await onSave(checkIn); dismiss() }
            catch { isSaving = false }
        }
    }
}
