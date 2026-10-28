//
//  SkinLabsAnalysisActionCard.swift
//  AIscend
//

import SwiftUI

struct SkinLabsAnalysisActionCard: View {
    private enum LoadState {
        case loading
        case ready(AnalysisToActionResult)
        case failed(String)
    }

    let scan: SavedSkinScan
    let previousScan: SavedSkinScan?
    let userID: String?

    @State private var loadState: LoadState = .loading
    @State private var addedIntervention: InterventionTracking?
    @State private var isSaving = false
    @State private var saveMessage: String?

    var body: some View {
        Group {
            switch loadState {
            case .loading:
                AIscendSkeletonCard(cornerRadius: 28) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                        AIscendSkeletonLine(width: 150, height: 10)
                        AIscendSkeletonLine(width: 240, height: 28)
                        AIscendSkeletonLine(height: 14)
                        AIscendSkeletonLine(width: 210, height: 14)
                        AIscendSkeletonBlock(cornerRadius: 18)
                            .frame(height: 58)
                    }
                    .frame(height: 260, alignment: .top)
                }
                    .accessibilityLabel("Preparing your next skin action")
            case .failed(let message):
                AIscendLabStatusCard(
                    title: "Next action unavailable",
                    detail: message,
                    symbol: "exclamationmark.triangle.fill",
                    accent: .sky
                )
            case .ready(let result):
                if let recommendation = result.recommendation {
                    actionContent(result: result, recommendation: recommendation)
                } else {
                    AIscendLabStatusCard(
                        title: "No reliable action generated",
                        detail: "This result remains available, but there was not enough reliable metric data to recommend an intervention.",
                        symbol: "waveform.path.ecg",
                        accent: .sky
                    )
                }
            }
        }
        .task(id: scan.scanID) { await load() }
    }

    private func actionContent(
        result: AnalysisToActionResult,
        recommendation: AnalysisActionRecommendation
    ) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("FROM ANALYSIS TO ACTION")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    Text("Your next skin move")
                        .font(.system(size: 25, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                }
                Spacer(minLength: 8)
                if let score = result.analysis.overallScore {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(Int(score.rounded()))")
                            .font(.system(size: 34, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        Text(scoreChangeText(result.scoreChange))
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(scoreChangeColor(result.scoreChange))
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(scoreAccessibility(score: score, change: result.scoreChange))
                }
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                fact(
                    label: "Biggest opportunity",
                    value: recommendation.biggestOpportunity.name,
                    symbol: "scope"
                )
                fact(
                    label: "Recommended intervention",
                    value: recommendation.action.title,
                    symbol: "arrow.up.right.circle.fill"
                )
                fact(
                    label: "Next measurement",
                    value: "\(recommendation.nextMeasurementDays) days",
                    symbol: "calendar.badge.clock"
                )
            }

            Text(recommendation.action.description)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if let saveMessage {
                Label(saveMessage, systemImage: addedIntervention == nil ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(addedIntervention == nil ? AIscendTheme.Colors.accentAmber : AIscendTheme.Colors.success)
                    .accessibilityLabel(saveMessage)
            }

            Button {
                Task { await addToPlan(recommendation) }
            } label: {
                AIscendButtonLabel(
                    title: addedIntervention == nil ? "Add to My Plan" : "Added to My Plan",
                    leadingSymbol: addedIntervention == nil ? "plus.circle.fill" : "checkmark.circle.fill",
                    trailingSymbol: addedIntervention == nil ? "arrow.right" : nil
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .disabled(isSaving || addedIntervention != nil || resolvedUserID == nil)

            Button {
                Task { await scheduleRecheck(recommendation) }
            } label: {
                AIscendButtonLabel(
                    title: addedIntervention?.status == .awaitingRecheck ? "Recheck Scheduled" : "Schedule 14-Day Recheck",
                    leadingSymbol: "calendar.badge.clock"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))
            .disabled(isSaving || addedIntervention == nil || addedIntervention?.status == .awaitingRecheck)

            if resolvedUserID == nil {
                Text("Sign in to add this intervention to a private, account-scoped plan.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
        .accessibilityElement(children: .contain)
    }

    private func fact(label: String, value: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(label.uppercased())
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                Text(value)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var resolvedUserID: String? {
        guard let userID = userID?.trimmingCharacters(in: .whitespacesAndNewlines),
              !userID.isEmpty,
              userID == scan.userUID
        else { return nil }
        return userID
    }

    @MainActor
    private func load() async {
        do {
            let catalog = try BundledSkinCareCatalog().load()
            let result = AnalysisToActionPipeline().skinLabsResult(
                scan: scan,
                previousScan: previousScan,
                catalog: catalog
            )
            if let userID = resolvedUserID {
                let interventions = try await AnalysisActionLocalStore.shared.interventions(userID: userID)
                addedIntervention = interventions.first { $0.originatingAnalysisID == scan.scanID }
                for intervention in interventions where intervention.originatingAnalysisID != scan.scanID
                    && intervention.analysisKind == .skinLabs
                    && [.active, .awaitingRecheck].contains(intervention.status)
                    && scan.createdAt >= intervention.intendedReassessmentAt {
                    let event = try await AnalysisActionLocalStore.shared.recordReassessment(
                        interventionID: intervention.id,
                        userID: userID,
                        metrics: result.analysis.metrics,
                        measuredAt: scan.createdAt
                    )
                    AnalysisToActionAnalytics.log(
                        "recheck_completed",
                        recommendation: result.recommendation,
                        extra: [
                            "intervention_id": intervention.id,
                            "analysis_id": intervention.originatingAnalysisID
                        ]
                    )
                    if let event {
                        try? await GrowthSystemService().appendProgressEvent(event)
                        AnalysisToActionAnalytics.log(
                            "metric_change_after_intervention",
                            recommendation: result.recommendation,
                            extra: [
                                "intervention_id": intervention.id,
                                "analysis_id": intervention.originatingAnalysisID,
                                "metric_id": event.metadata["metricID"] ?? event.title,
                                "absolute_change": (event.currentValue ?? 0) - (event.previousValue ?? 0)
                            ]
                        )
                    }
                }
            }
            loadState = .ready(result)
            AnalysisToActionAnalytics.log("analysis_action_recommended", recommendation: result.recommendation)
        } catch {
            loadState = .failed("Your analysis is safe, but the recommendation catalog could not be loaded.")
        }
    }

    @MainActor
    private func addToPlan(_ recommendation: AnalysisActionRecommendation) async {
        guard let userID = resolvedUserID else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            addedIntervention = try await AnalysisActionLocalStore.shared.add(recommendation, userID: userID)
            saveMessage = "Intervention started. It can now appear in Today's Next Move."
            AIscendHaptics.success()
            AnalysisToActionAnalytics.log("analysis_action_added", recommendation: recommendation)
            AnalysisToActionAnalytics.log("intervention_started", recommendation: recommendation)
        } catch {
            saveMessage = error.localizedDescription
            AIscendHaptics.error()
        }
    }

    @MainActor
    private func scheduleRecheck(_ recommendation: AnalysisActionRecommendation) async {
        guard let userID = resolvedUserID, var intervention = addedIntervention else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await AnalysisActionLocalStore.shared.scheduleReassessment(
                interventionID: intervention.id,
                userID: userID,
                date: intervention.intendedReassessmentAt
            )
            intervention.status = .awaitingRecheck
            addedIntervention = intervention
            saveMessage = "Recheck scheduled for \(intervention.intendedReassessmentAt.formatted(date: .abbreviated, time: .omitted))."
            AIscendHaptics.success()
            AnalysisToActionAnalytics.log(
                "recheck_due",
                recommendation: recommendation,
                extra: ["recheck_at": ISO8601DateFormatter().string(from: intervention.intendedReassessmentAt)]
            )
        } catch {
            saveMessage = error.localizedDescription
            AIscendHaptics.error()
        }
    }

    private func scoreChangeText(_ change: Double?) -> String {
        guard let change else { return "First reliable baseline" }
        if abs(change) < 0.05 { return "No material score change" }
        return "\(change > 0 ? "+" : "")\(Int(change.rounded())) since prior scan"
    }

    private func scoreChangeColor(_ change: Double?) -> Color {
        guard let change else { return AIscendTheme.Colors.textMuted }
        if change > 0.05 { return AIscendTheme.Colors.success }
        if change < -0.05 { return AIscendTheme.Colors.accentAmber }
        return AIscendTheme.Colors.textMuted
    }

    private func scoreAccessibility(score: Double, change: Double?) -> String {
        "Skin score \(Int(score.rounded())) out of 100. \(scoreChangeText(change))."
    }
}
