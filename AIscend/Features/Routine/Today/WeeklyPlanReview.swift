//
//  WeeklyPlanReview.swift
//  AIscend
//
//  A short weekly look back built only from what was recorded: steps done and
//  skipped, what the user reported, one question and at most one suggested
//  change, which only happens if the user accepts it. Also the progress
//  overview that keeps consistency, reported changes, photos and scan
//  estimates apart.
//

import SwiftUI

// MARK: - Reported changes

/// Answers the user gave Cendi's daily question this week, grouped by topic.
struct WeeklyReportedTopic: Identifiable, Equatable {
    struct Answer: Equatable {
        let label: String
        let count: Int
    }

    let id: String
    let topic: String
    let answers: [Answer]
}

enum WeeklyReportedChanges {
    static func topics(from records: [CendiCheckInRecord]) -> [WeeklyReportedTopic] {
        var byQuestion: [String: [String: Int]] = [:]
        for record in records {
            guard let question = CendiCheckInBank.question(id: record.questionID),
                  let answer = question.answer(id: record.answerID) else { continue }
            byQuestion[question.id, default: [:]][answer.label, default: 0] += 1
        }
        let order = CendiCheckInBank.questions.map(\.id)
        return order.compactMap { id in
            guard let counts = byQuestion[id], !counts.isEmpty else { return nil }
            let answers = counts
                .map { WeeklyReportedTopic.Answer(label: $0.key, count: $0.value) }
                .sorted { $0.count != $1.count ? $0.count > $1.count : $0.label < $1.label }
            return WeeklyReportedTopic(id: id, topic: topicTitle(id), answers: answers)
        }
    }

    static func topicTitle(_ questionID: String) -> String {
        switch questionID {
        case "sleep": "Sleep"
        case "skin": "Skin"
        case "energy": "Energy"
        case "day": "How busy"
        case "mood": "Mood"
        default: questionID.capitalized
        }
    }
}

// MARK: - Proposal

enum WeeklyPlanProposalKind: Equatable {
    case easierOption(actionID: String)
    case lowerDailyMinutes(to: Int)
    case enableReminders
    case freeStepsOnly

    var analyticsName: String {
        switch self {
        case .easierOption: "easier_option"
        case .lowerDailyMinutes: "lower_daily_minutes"
        case .enableReminders: "enable_reminders"
        case .freeStepsOnly: "free_steps_only"
        }
    }
}

struct WeeklyPlanProposal: Equatable {
    let kind: WeeklyPlanProposalKind
    let title: String
    let detail: String
}

/// At most one change, and only one the app can actually make. Discomfort never
/// produces a swap: a different product or treatment is not the app's call.
enum WeeklyPlanProposalEngine {
    struct Input: Equatable {
        var skipped: [WeeklyPlanActivity.Skipped]
        /// Glow-up action ids that have an easier catalogue alternative.
        var easierActionIDs: Set<String>
        var difficulty: TodayWeeklyDifficulty?
        var feedbackReasons: [TodayStepFeedbackReason]
        var hasGlowPlan: Bool
        var dailyMinutes: Int
        var budget: GlowPlanBudget?
        var remindersOn: Bool
    }

    static let glowActionPrefix = "glowAction:"

    static func proposal(for input: Input) -> WeeklyPlanProposal? {
        if let easier = input.skipped.first(where: { skipped in
            skipped.count >= 3
                && skipped.id.hasPrefix(glowActionPrefix)
                && input.easierActionIDs.contains(String(skipped.id.dropFirst(glowActionPrefix.count)))
        }) {
            return WeeklyPlanProposal(
                kind: .easierOption(actionID: String(easier.id.dropFirst(glowActionPrefix.count))),
                title: "Swap “\(easier.title)” for its easier version",
                detail: "You skipped it \(easier.count) times this week. The easier version keeps the same aim with less effort. You can switch back from Projects."
            )
        }

        let timeIsHard = input.difficulty == .time
            || input.feedbackReasons.filter { $0 == .tooLong }.count >= 2
        if timeIsHard, input.hasGlowPlan, input.dailyMinutes > 5 {
            return WeeklyPlanProposal(
                kind: .lowerDailyMinutes(to: 5),
                title: "Plan for 5 minutes a day",
                detail: "Your glow-up plan currently fits about \(input.dailyMinutes) minutes a day. Five minutes keeps the quickest actions and moves the rest to later."
            )
        }

        if input.difficulty == .remembering, !input.remindersOn {
            return WeeklyPlanProposal(
                kind: .enableReminders,
                title: "Turn on morning and evening reminders",
                detail: "One nudge for each skin care session, timed from your wake and bed times. You can change or turn them off any time."
            )
        }

        let costIsHard = input.difficulty == .cost
            || input.feedbackReasons.contains(.tooExpensive)
        // An unset budget already keeps paid steps out, so there's nothing to change.
        if costIsHard, input.hasGlowPlan, input.budget == .low || input.budget == .moderate {
            return WeeklyPlanProposal(
                kind: .freeStepsOnly,
                title: "Keep your plan to free steps",
                detail: "Paid steps and appointments come out of your glow-up plan until you change your budget."
            )
        }

        return nil
    }

    /// Shown instead of a swap whenever discomfort came up this week.
    static func mentionsDiscomfort(_ input: Input) -> Bool {
        input.difficulty == .discomfort || input.feedbackReasons.contains(.discomfort)
    }
}

// MARK: - Review view

struct WeeklyPlanReviewView: View {
    let activity: WeeklyPlanActivity
    let reported: [WeeklyReportedTopic]
    let flagged: [TodayStepFeedbackRecord]
    let difficulty: TodayWeeklyDifficulty?
    let proposal: WeeklyPlanProposal?
    let proposalResolved: Bool
    let mentionsDiscomfort: Bool
    let onAnswer: (TodayWeeklyDifficulty) -> Void
    let onAccept: (WeeklyPlanProposal) -> Void
    let onKeepPlan: (WeeklyPlanProposal) -> Void
    let onAskCoach: () -> Void
    let onOpenCharts: () -> Void
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            ZStack {
                AIscendBackdrop()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Your week")
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            Text("Built from what you recorded in the last 7 days. It counts what you did, not how you look.")
                                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        completedCard
                        skippedCard
                        reportedCard
                        questionCard
                        proposalCard

                        HStack(spacing: AIscendTheme.Spacing.small) {
                            Button(action: onAskCoach) {
                                Label("Talk it through", systemImage: "bubble.left.and.text.bubble.right")
                            }
                            .buttonStyle(GlowPlanChipButtonStyle())
                            Button(action: onOpenCharts) {
                                Label("Detailed charts", systemImage: "chart.xyaxis.line")
                            }
                            .buttonStyle(GlowPlanChipButtonStyle())
                        }
                    }
                    .padding(AIscendTheme.Spacing.screenInset)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", action: onClose)
                }
            }
        }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("weekly-plan-review")
    }

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text(title)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .routineHomeCard(padding: AIscendTheme.Spacing.medium, radius: 22)
    }

    private var completedCard: some View {
        card("What you completed") {
            if activity.totalDone == 0 {
                Text("No steps recorded yet this week. Today's plan is a fine place to start. Nothing carries over from missed days.")
                    .font(.system(size: 13.5))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("\(activity.totalDone) step\(activity.totalDone == 1 ? "" : "s") on \(activity.activeDays) of 7 days")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                HStack(alignment: .bottom, spacing: 6) {
                    let maxDone = max(activity.doneByDay.values.max() ?? 1, 1)
                    ForEach(activity.dateKeys.reversed(), id: \.self) { key in
                        let done = activity.doneByDay[key] ?? 0
                        VStack(spacing: 4) {
                            Capsule()
                                .fill(done > 0 ? AIscendTheme.Colors.accentGlow : Color.white.opacity(0.08))
                                .frame(width: 12, height: max(6, 44 * CGFloat(done) / CGFloat(maxDone)))
                            Text(Self.weekdayInitial(key))
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(Self.weekdayName(key)): \(done) steps")
                    }
                }
                .frame(height: 64, alignment: .bottom)
            }
        }
    }

    private var skippedCard: some View {
        card("Skipped most often") {
            let frequent = activity.skipped.filter { $0.count >= 2 }.prefix(3)
            if frequent.isEmpty {
                Text("Nothing was skipped more than once.")
                    .font(.system(size: 13.5))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            } else {
                ForEach(Array(frequent)) { skipped in
                    HStack {
                        Text(skipped.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        Spacer()
                        Text("\(skipped.count)×")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var reportedCard: some View {
        card("What you reported") {
            if reported.isEmpty && flagged.isEmpty {
                Text("Nothing reported yet. Answer Cendi's daily question on Home to note how your skin, sleep and energy feel. That's what shows up here, not guesses from your checklist.")
                    .font(.system(size: 13.5))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(reported) { topic in
                    HStack(alignment: .firstTextBaseline) {
                        Text(topic.topic)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .frame(width: 76, alignment: .leading)
                        Text(topic.answers.map { "\($0.label) ×\($0.count)" }.joined(separator: " · "))
                            .font(.system(size: 13))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
                ForEach(flagged, id: \.self) { record in
                    Text("You flagged “\(record.title)”: \(record.reason.title.lowercased()).")
                        .font(.system(size: 13))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var questionCard: some View {
        card("What felt hardest this week?") {
            GlowPlanFlowRow(spacing: 8) {
                ForEach(TodayWeeklyDifficulty.allCases) { option in
                    Button(option.title) { onAnswer(option) }
                        .buttonStyle(GlowPlanChipButtonStyle(prominent: difficulty == option))
                        .accessibilityAddTraits(difficulty == option ? .isSelected : [])
                }
            }
        }
    }

    @ViewBuilder
    private var proposalCard: some View {
        card("One suggested change") {
            if mentionsDiscomfort {
                Label {
                    Text("If a step felt uncomfortable, skip it and don't push through. If irritation is severe or keeps coming back, speak to a pharmacist or doctor. AIscend won't swap in a different product or treatment for you.")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.shield")
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(AIscendTheme.Colors.accentAmber)
            }

            if let proposal, !proposalResolved {
                Text(proposal.title)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(proposal.detail)
                    .font(.system(size: 13.5))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: AIscendTheme.Spacing.small) {
                    Button {
                        onAccept(proposal)
                    } label: {
                        AIscendButtonLabel(title: "Make this change").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                    Button {
                        onKeepPlan(proposal)
                    } label: {
                        AIscendButtonLabel(title: "Keep my plan").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                }
            } else if proposalResolved {
                Text("Answered for this week. Nothing else will change in your plan unless you change it.")
                    .font(.system(size: 13.5))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(difficulty == nil
                     ? "Answer the question above and we'll suggest one change if there's one the app can actually make."
                     : "No change needed from what you recorded. Your plan stays as it is.")
                    .font(.system(size: 13.5))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private static func weekdayInitial(_ key: String) -> String {
        String(weekdayName(key).prefix(1))
    }

    private static func weekdayName(_ key: String) -> String {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let date = Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) else {
            return key
        }
        return date.formatted(.dateTime.weekday(.wide))
    }
}

// MARK: - Progress overview

/// Four kinds of progress, kept apart so a ticked checklist is never read as a
/// change in how someone looks.
struct HonestProgressOverviewCard: View {
    let activity: WeeklyPlanActivity
    let reportedCount: Int
    let photoCount: Int?
    let scanCount: Int
    let scanDelta: Double?
    let onOpenWeeklyReview: () -> Void
    let onOpenPhotos: () -> Void
    let onCapturePhoto: () -> Void
    let onStartScan: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack {
                RoutineHomeSectionTitle(title: "Your progress")
                Button("This week's review", action: onOpenWeeklyReview)
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("progress-open-weekly-review")
            }

            lane(
                symbol: "checklist",
                title: "Routine consistency",
                value: activity.totalDone == 0 ? "Nothing yet" : "\(activity.activeDays)/7 days",
                detail: activity.totalDone == 0
                    ? "Tick off a step today and it shows up here."
                    : "\(activity.totalDone) \(activity.totalDone == 1 ? "step" : "steps") done in the last 7 days. This shows what you did, not how you look."
            )

            lane(
                symbol: "text.bubble",
                title: "What you reported",
                value: reportedCount == 0 ? "Nothing yet" : "\(reportedCount) check-in\(reportedCount == 1 ? "" : "s")",
                detail: reportedCount == 0
                    ? "Answer Cendi's daily question on Home to note how your skin, sleep and energy feel."
                    : "Your own answers this week. See them in the weekly review."
            )

            lane(
                symbol: "photo.on.rectangle",
                title: "Photo comparisons",
                value: photoValue,
                detail: photoDetail,
                actionTitle: (photoCount ?? 0) >= 2 ? "Compare photos" : "Take a progress photo",
                action: (photoCount ?? 0) >= 2 ? onOpenPhotos : onCapturePhoto
            )

            lane(
                symbol: "viewfinder",
                title: "Scan estimates",
                value: scanCount == 0 ? "No scans" : "\(scanCount) scan\(scanCount == 1 ? "" : "s")",
                detail: scanDetail,
                actionTitle: scanCount < 2 ? "Take a scan" : nil,
                action: scanCount < 2 ? onStartScan : nil
            )
        }
        .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
        .accessibilityIdentifier("honest-progress-overview")
    }

    private var photoValue: String {
        guard let photoCount else { return "—" }
        return photoCount == 0 ? "No photos" : "\(photoCount) photo\(photoCount == 1 ? "" : "s")"
    }

    private var photoDetail: String {
        switch photoCount ?? 0 {
        case 0: return "One photo a day in the same light and angle gives you something fair to compare."
        case 1: return "Take another on a later day, in the same spot and light, to compare side by side."
        default: return "Your photos are kept as taken, with no smoothing or filters, so side-by-side comparisons stay fair."
        }
    }

    private var scanDetail: String {
        let caveat = "Model estimates: lighting, angle and expression move them, and they aren't medical measurements."
        if scanCount < 2 {
            return scanCount == 0
                ? "Scans give model-generated estimates, not measurements. A first scan sets a starting point."
                : "One scan so far. Another in similar light lets you compare. \(caveat)"
        }
        guard let scanDelta else { return "No two scans in the last 90 days to compare yet. \(caveat)" }
        let rounded = Int(scanDelta.rounded())
        let change = rounded == 0 ? "about the same as" : (rounded > 0 ? "\(rounded) higher than" : "\(-rounded) lower than")
        return "Latest overall estimate is \(change) your earliest in the last 90 days. \(caveat)"
    }

    private func lane(
        symbol: String,
        title: String,
        value: String,
        detail: String,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) -> some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Spacer(minLength: 4)
                    Text(value)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                }
                Text(detail)
                    .font(.system(size: 12.5))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                if let actionTitle, let action {
                    Button(actionTitle, action: action)
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .buttonStyle(.plain)
                        .padding(.top, 2)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}
