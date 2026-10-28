//
//  ShareModels.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import Foundation

enum AIScendShareContentType: String, CaseIterable, Identifiable, Hashable, Sendable {
    case scanResult
    case placement
    case traitHighlight
    case streakMilestone
    case badgeUnlock
    case routineProgress

    var id: String { rawValue }
}

enum AIScendShareTemplate: String, CaseIterable, Identifiable, Hashable, Sendable {
    case obsidian
    case precision
    case signal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .obsidian:
            "Obsidian"
        case .precision:
            "Precision"
        case .signal:
            "Signal"
        }
    }

    var subtitle: String {
        switch self {
        case .obsidian:
            "Cinematic score-first flex"
        case .precision:
            "Sharper status-card layout"
        case .signal:
            "Minimal premium story card"
        }
    }
}

enum AIScendShareAspectRatio: String, CaseIterable, Identifiable, Hashable, Sendable {
    case feed
    case story

    var id: String { rawValue }

    /// Width divided by height.
    var ratio: CGFloat {
        switch self {
        case .feed:
            3.0 / 4.0
        case .story:
            9.0 / 16.0
        }
    }

    var canvasSize: CGSize {
        switch self {
        case .feed:
            CGSize(width: 1080, height: 1440)
        case .story:
            CGSize(width: 1080, height: 1920)
        }
    }

    var title: String {
        switch self {
        case .feed:
            "Feed"
        case .story:
            "Story"
        }
    }

    var subtitle: String {
        switch self {
        case .feed:
            "3:4 for feed posts"
        case .story:
            "9:16 for Stories & Reels"
        }
    }
}

struct AIScendShareDistribution: Hashable, Sendable {
    let percentile: Double
    let mean: Double
    let standardDeviation: Double
    let tierLabel: String
    let topPercentLabel: String
}

enum AIScendSharePrivacyMode: String, CaseIterable, Identifiable, Hashable, Sendable {
    case privateMode
    case minimal
    case named

    var id: String { rawValue }

    var title: String {
        switch self {
        case .privateMode:
            "Private"
        case .minimal:
            "Minimal"
        case .named:
            "Named"
        }
    }

    var subtitle: String {
        switch self {
        case .privateMode:
            "Hide identity, keep the flex"
        case .minimal:
            "Hide identity and soften details"
        case .named:
            "Include your account signature"
        }
    }

    var showsIdentity: Bool {
        self == .named
    }

    var redactsSecondaryMetrics: Bool {
        self == .minimal
    }
}

struct AIScendShareMetric: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let value: String
    let detail: String

    init(
        id: String,
        title: String,
        value: String,
        detail: String
    ) {
        self.id = id
        self.title = title
        self.value = value
        self.detail = detail
    }
}

struct AIScendSharePayload: Identifiable, Hashable, Sendable {
    let id: String
    let contentType: AIScendShareContentType
    let eyebrow: String
    let title: String
    let subtitle: String
    let heroValue: String
    let heroSuffix: String?
    let heroRedaction: String?
    let supportingLine: String
    let callout: String?
    let footer: String
    let symbol: String
    let accent: RoutineAccent
    let identityLine: String?
    var frontImageRawValue: String? = nil
    var sideImageRawValue: String? = nil
    let metrics: [AIScendShareMetric]
    let recommendedTemplate: AIScendShareTemplate
    let availableTemplates: [AIScendShareTemplate]
    let shareCaption: String
    let distribution: AIScendShareDistribution?

    func displayedHeroValue(for privacy: AIScendSharePrivacyMode) -> String {
        if privacy == .minimal, let heroRedaction, !heroRedaction.isEmpty {
            return heroRedaction
        }

        return heroValue
    }

    func displayedHeroSuffix(for privacy: AIScendSharePrivacyMode) -> String? {
        if privacy == .minimal, heroRedaction != nil {
            return nil
        }

        return heroSuffix
    }

    func displayedIdentity(for privacy: AIScendSharePrivacyMode) -> String? {
        guard privacy.showsIdentity else {
            return nil
        }

        return identityLine
    }

    func displayedMetrics(for privacy: AIScendSharePrivacyMode) -> [AIScendShareMetric] {
        if privacy.redactsSecondaryMetrics {
            return Array(metrics.prefix(2))
        }

        return metrics
    }
}

extension AIScendSharePayload {
    static func identityLine(displayName: String? = nil, email: String? = nil) -> String? {
        let cleanedName = displayName?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if let cleanedName, !cleanedName.isEmpty {
            return cleanedName
        }

        let cleanedEmail = email?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        if let cleanedEmail, !cleanedEmail.isEmpty {
            return cleanedEmail
        }

        return nil
    }

    static func distribution(forScore score: Double?) -> AIScendShareDistribution? {
        guard let score, score.isFinite else {
            return nil
        }

        let clamped = min(max(score, 0), 100)
        let percentile = ScanPlacementDistribution.percentile(forScore: clamped)
        let tier = ScanPlacementTier.tier(for: clamped)
        let topPercent = max(0.0001, 100 - percentile)
        let topPercentLabel: String
        switch topPercent {
        case ..<0.001:
            topPercentLabel = String(format: "%.4f", topPercent)
        case ..<0.01:
            topPercentLabel = String(format: "%.3f", topPercent)
        case ..<0.1:
            topPercentLabel = String(format: "%.2f", topPercent)
        case ..<1:
            topPercentLabel = String(format: "%.1f", topPercent)
        default:
            topPercentLabel = String(Int(topPercent.rounded()))
        }

        return AIScendShareDistribution(
            percentile: percentile,
            mean: ScanPlacementDistribution.mean,
            standardDeviation: ScanPlacementDistribution.standardDeviation,
            tierLabel: tier.rawValue,
            topPercentLabel: topPercentLabel
        )
    }

    static func scanResult(
        from record: PersistedScanRecord,
        identityLine: String? = nil
    ) -> AIScendSharePayload {
        let overall = ScanJSONValue.formatted(number: record.overallScore.rounded())
        let potential = ScanJSONValue.formatted(number: record.potentialScore.rounded())

        return AIScendSharePayload(
            id: "scan-result-\(record.saveFingerprint)",
            contentType: .scanResult,
            eyebrow: "Scan Result",
            title: "\(record.tierTitle) read",
            subtitle: record.headline,
            heroValue: overall,
            heroSuffix: "/100",
            heroRedaction: record.tierTitle,
            supportingLine: "Top \(record.percentile)% placement",
            callout: record.accessLevel == .premium ? "Full report active" : "Preview report active",
            footer: "AIscend // Private analysis",
            symbol: "sparkles.rectangle.stack.fill",
            accent: .sky,
            identityLine: identityLine,
            frontImageRawValue: record.meta.frontUrl,
            sideImageRawValue: record.meta.sideUrl,
            metrics: [
                AIScendShareMetric(
                    id: "placement",
                    title: "Placement",
                    value: "Top \(record.percentile)%",
                    detail: "Current standing"
                ),
                AIScendShareMetric(
                    id: "potential",
                    title: "Potential",
                    value: potential,
                    detail: "Visible upside"
                ),
                AIScendShareMetric(
                    id: "tier",
                    title: "Class",
                    value: record.tierTitle,
                    detail: "AIscend band"
                ),
                AIScendShareMetric(
                    id: "access",
                    title: "Layer",
                    value: record.accessLevel == .premium ? "Premium" : "Preview",
                    detail: "Report depth"
                )
            ],
            recommendedTemplate: .obsidian,
            availableTemplates: [.obsidian, .precision, .signal],
            shareCaption: "Just scored \(overall)/100 on AIscend — top \(record.percentile)%, \(record.tierTitle) tier. Think you can beat it? 👀",
            distribution: distribution(forScore: record.overallScoreValue)
        )
    }

    static func placement(
        from record: PersistedScanRecord,
        identityLine: String? = nil
    ) -> AIScendSharePayload {
        AIScendSharePayload(
            id: "placement-\(record.saveFingerprint)",
            contentType: .placement,
            eyebrow: "Placement",
            title: "Current position",
            subtitle: record.placementNarrative,
            heroValue: "\(record.percentile)",
            heroSuffix: "% top",
            heroRedaction: record.tierTitle,
            supportingLine: "\(record.tierTitle) tier with visible upside still open",
            callout: "AIscend contextualises the read, not just the score",
            footer: "AIscend // Quiet leverage compounds",
            symbol: "scope",
            accent: .dawn,
            identityLine: identityLine,
            frontImageRawValue: record.meta.frontUrl,
            sideImageRawValue: record.meta.sideUrl,
            metrics: [
                AIScendShareMetric(
                    id: "tier",
                    title: "Class",
                    value: record.tierTitle,
                    detail: "Current band"
                ),
                AIScendShareMetric(
                    id: "overall",
                    title: "Overall",
                    value: ScanJSONValue.formatted(number: record.overallScore.rounded()),
                    detail: "Global read"
                ),
                AIScendShareMetric(
                    id: "upside",
                    title: "Upside",
                    value: ScanJSONValue.formatted(number: (record.potentialScore - record.overallScore).rounded()),
                    detail: "Still available"
                )
            ],
            recommendedTemplate: .precision,
            availableTemplates: [.precision, .obsidian, .signal],
            shareCaption: "AIscend put me in the top \(record.percentile)% (\(record.tierTitle) tier). Where do you land?",
            distribution: distribution(forScore: record.overallScoreValue)
        )
    }

    static func traitHighlight(
        sectionTitle: String,
        trait: ScanTraitRowModel,
        record: PersistedScanRecord?,
        identityLine: String? = nil
    ) -> AIScendSharePayload {
        AIScendSharePayload(
            id: "trait-\(sectionTitle.lowercased())-\(trait.id)",
            contentType: .traitHighlight,
            eyebrow: sectionTitle,
            title: trait.label,
            subtitle: trait.explanation,
            heroValue: trait.value,
            heroSuffix: nil,
            heroRedaction: sectionTitle,
            supportingLine: trait.locked ? "Premium insight preview" : "Highlighted from the current AIscend read",
            callout: record.map { "\($0.tierTitle) tier // top \($0.percentile)%" },
            footer: "AIscend // Feature highlight",
            symbol: "eye.fill",
            accent: trait.locked ? .dawn : .mint,
            identityLine: identityLine,
            metrics: [
                AIScendShareMetric(
                    id: "section",
                    title: "Section",
                    value: sectionTitle,
                    detail: "Current focus"
                ),
                AIScendShareMetric(
                    id: "access",
                    title: "Access",
                    value: trait.locked ? "Premium" : "Visible",
                    detail: "Insight state"
                ),
                AIScendShareMetric(
                    id: "overall",
                    title: "Result",
                    value: record.map { ScanJSONValue.formatted(number: $0.overallScore.rounded()) } ?? "--",
                    detail: "Overall read"
                )
            ],
            recommendedTemplate: .signal,
            availableTemplates: [.signal, .precision, .obsidian],
            shareCaption: "AIscend highlight: \(trait.label) is reading \(trait.value.lowercased()).",
            distribution: nil
        )
    }

    static func streakMilestone(
        snapshot: StreakSnapshot,
        identityLine: String? = nil
    ) -> AIScendSharePayload {
        AIScendSharePayload(
            id: "streak-\(snapshot.currentStreak)-\(snapshot.totalCheckIns)",
            contentType: .streakMilestone,
            eyebrow: "Consistency",
            title: "Chain protected",
            subtitle: snapshot.motivationalLine,
            heroValue: "\(max(snapshot.currentStreak, 0))",
            heroSuffix: "days",
            heroRedaction: snapshot.currentStreak >= 7 ? "Locked In" : "Consistent",
            supportingLine: "\(snapshot.totalCheckIns) check-ins logged so far",
            callout: snapshot.checkedInToday ? "Today's accountability is closed" : "Today's check-in is still open",
            footer: "AIscend // Discipline compounds",
            symbol: "flame.fill",
            accent: .mint,
            identityLine: identityLine,
            metrics: [
                AIScendShareMetric(
                    id: "best",
                    title: "Best",
                    value: "\(snapshot.bestStreak)d",
                    detail: "Record run"
                ),
                AIScendShareMetric(
                    id: "next",
                    title: "Next",
                    value: "\(snapshot.nextMilestone)d",
                    detail: "Milestone"
                ),
                AIScendShareMetric(
                    id: "today",
                    title: "Today",
                    value: snapshot.checkedInToday ? "Locked" : "Open",
                    detail: "Status"
                )
            ],
            recommendedTemplate: .signal,
            availableTemplates: [.signal, .obsidian, .precision],
            shareCaption: "\(snapshot.currentStreak)-day glow-up streak on AIscend and still climbing 🔥",
            distribution: nil
        )
    }

    static func badgeUnlock(
        badge: AIScendBadge,
        totalBadges: Int,
        currentStreak: Int,
        identityLine: String? = nil
    ) -> AIScendSharePayload {
        AIScendSharePayload(
            id: "badge-\(badge.id.rawValue)-\(totalBadges)-\(currentStreak)",
            contentType: .badgeUnlock,
            eyebrow: "Badge Unlock",
            title: badge.title,
            subtitle: badge.detail,
            heroValue: "Unlocked",
            heroSuffix: nil,
            heroRedaction: "Status",
            supportingLine: "\(totalBadges) AIscend markers earned",
            callout: currentStreak > 0 ? "\(currentStreak)-day streak currently active" : nil,
            footer: "AIscend // Quiet status markers",
            symbol: badge.symbol,
            accent: badge.accent,
            identityLine: identityLine,
            metrics: [
                AIScendShareMetric(
                    id: "badge",
                    title: "Marker",
                    value: badge.title,
                    detail: "Unlocked now"
                ),
                AIScendShareMetric(
                    id: "vault",
                    title: "Vault",
                    value: "\(totalBadges)",
                    detail: "Earned total"
                ),
                AIScendShareMetric(
                    id: "streak",
                    title: "Streak",
                    value: currentStreak > 0 ? "\(currentStreak)d" : "--",
                    detail: "Current run"
                )
            ],
            recommendedTemplate: .precision,
            availableTemplates: [.precision, .signal, .obsidian],
            shareCaption: "AIscend badge unlocked: \(badge.title).",
            distribution: nil
        )
    }

    static func routineProgress(
        progress: Double,
        streakDays: Int,
        nextStep: RoutineStep?,
        identityLine: String? = nil
    ) -> AIScendSharePayload {
        let progressPercent = max(0, min(Int((progress * 100).rounded()), 100))

        return AIScendSharePayload(
            id: "routine-\(progressPercent)-\(streakDays)-\(nextStep?.id ?? "none")",
            contentType: .routineProgress,
            eyebrow: "Routine Progress",
            title: "Execution stays visible",
            subtitle: nextStep?.detail ?? "Today's operating layer is moving cleanly enough to keep compounding.",
            heroValue: "\(progressPercent)",
            heroSuffix: "%",
            heroRedaction: streakDays >= 7 ? "Locked In" : "In Motion",
            supportingLine: nextStep.map { "Next move: \($0.title)" } ?? "Today's routine is fully closed",
            callout: streakDays > 0 ? "\(streakDays)-day control streak active" : "Resetting today's cadence",
            footer: "AIscend // Routine before noise",
            symbol: "checkmark.seal.fill",
            accent: .sky,
            identityLine: identityLine,
            metrics: [
                AIScendShareMetric(
                    id: "streak",
                    title: "Streak",
                    value: "\(max(streakDays, 0))d",
                    detail: "Current run"
                ),
                AIScendShareMetric(
                    id: "next-step",
                    title: "Next",
                    value: nextStep?.title ?? "Closed",
                    detail: "Highest leverage move"
                ),
                AIScendShareMetric(
                    id: "system",
                    title: "System",
                    value: progressPercent >= 70 ? "Controlled" : "Building",
                    detail: "Execution state"
                )
            ],
            recommendedTemplate: .obsidian,
            availableTemplates: [.obsidian, .precision, .signal],
            shareCaption: "AIscend routine progress: \(progressPercent)% complete with a \(streakDays)-day streak.",
            distribution: nil
        )
    }
}
