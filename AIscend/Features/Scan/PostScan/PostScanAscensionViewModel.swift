//
//  PostScanAscensionViewModel.swift
//  AIscend
//

import Foundation
import SwiftUI

@MainActor
final class PostScanAscensionViewModel: ObservableObject {
  @Published private(set) var snapshot: AscensionPlanSnapshot?
  @Published private(set) var isLoading = true
  @Published private(set) var isSaving = false
  @Published private(set) var syncMessage: String?
  @Published private(set) var scanUpdateProposal: ScanPlanUpdateProposal?
  @Published var selectedGoalID: String
  private var hasApprovedPlan = false

  func approvePlan() async {
    hasApprovedPlan = true
    if !PremiumAccessManager.shared.isPremium, var plan = snapshot {
      plan.tasks = Array(plan.tasks.prefix(3))
      snapshot = plan
    }
    await persist()
  }

  private let result: PersistedScanRecord
  private let userID: String
  private let repository: any AscensionPlanPersisting
  private let scanRepository: any ScanResultsRepositoryProtocol
  private let now: @Sendable () -> Date

  init(
    result: PersistedScanRecord,
    userID: String,
    repository: any AscensionPlanPersisting,
    scanRepository: any ScanResultsRepositoryProtocol = ScanResultsRepository(),
    now: @escaping @Sendable () -> Date = { Date() }
  ) {
    self.result = result
    self.userID = userID
    self.repository = repository
    self.scanRepository = scanRepository
    self.now = now
    let initial = AscensionScanAdapter.makeSnapshot(from: result, userID: userID, now: now())
    selectedGoalID = initial.recommendedGoalID
  }

  var stage: AscensionPlanStage { snapshot?.onboardingStage ?? .reveal }
  var selectedGoal: AscensionGoalKind? { AscensionGoalKind(rawValue: selectedGoalID) }
  var firstPendingTask: AscensionRoutineTask? { snapshot?.tasks.first { !$0.isCompleted } }

  func load() async {
    isLoading = true
    if let existing = await repository.load(userID: userID) {
      hasApprovedPlan = [.firstAction, .firstActionSetup, .firstActionComplete, .dayOne].contains(existing.onboardingStage)
      if existing.onboardingStage != .completed {
        snapshot = existing
        selectedGoalID = existing.selectedGoalID ?? existing.recommendedGoalID
      } else {
        let archive = await scanRepository.loadCachedPersistedArchive()
        let records = archive.filter { $0.archiveFingerprint != result.archiveFingerprint } + [result]
        if let proposal = ScanToAscensionPlanService().proposal(
          records: records,
          currentPlan: existing,
          userID: userID,
          now: now()
        ) {
          scanUpdateProposal = proposal
          var candidate = proposal.proposedPlan
          candidate.onboardingStage = .reveal
          candidate.completedAt = nil
          snapshot = candidate
          selectedGoalID = candidate.selectedGoalID ?? candidate.recommendedGoalID
          AnalyticsManager.log(.progressBaselineRefreshed, parameters: ["source": "post_scan"])
          AnalyticsManager.log(.routineAdaptationProposed, parameters: [
            "source": "post_scan",
            "proposal_count": proposal.adaptationProposals.count,
            "source_scan_id": proposal.proposedPlan.sourceScanID
          ])
        } else {
          snapshot = AscensionScanAdapter.makeSnapshot(from: result, userID: userID, now: now())
        }
      }
    } else {
      snapshot = AscensionScanAdapter.makeSnapshot(from: result, userID: userID, now: now())
    }

    if !hasApprovedPlan,
       let data = UserDefaults.standard.data(forKey: draftKey),
       let draft = try? JSONDecoder().decode(AscensionPlanSnapshot.self, from: data),
       draft.sourceScanID == snapshot?.sourceScanID {
      snapshot = draft
      selectedGoalID = draft.selectedGoalID ?? draft.recommendedGoalID
    }

    trackOnce("post_scan_started")
    trackOnce("scan_reveal_viewed")
    isLoading = false
    await persist()

    if stage == .buildingPlan {
      await finishPlanBuild(afterDelay: true)
    }
  }

  func showPriorities() async {
    transition(to: .priorities)
    trackOnce("priority_viewed")
    await persist()
  }

  func showGoalSelection() async {
    transition(to: .goalSelection)
    await persist()
  }

  func chooseGoal(_ goal: AscensionGoalKind) {
    selectedGoalID = goal.rawValue
    AIscendHaptics.selection()
  }

  func buildPlan() async {
    guard var snapshot else { return }
    snapshot.selectedGoalID = selectedGoalID
    snapshot.onboardingStage = .buildingPlan
    snapshot.updatedAt = now()
    self.snapshot = snapshot
    trackOnce("goal_selected", extra: ["goal_id": selectedGoalID])
    await persist()
    await finishPlanBuild(afterDelay: true)
  }

  func showFirstAction() async {
    transition(to: .firstAction)
    await persist()
  }

  func startFirstAction() async {
    transition(to: .firstActionSetup)
    trackOnce(
      "first_task_started",
      extra: ["task_category": firstPendingTask?.category.rawValue ?? "unknown"])
    await persist()
  }

  func chooseTimeWindow(_ window: AscensionPreferredTimeWindow) async {
    guard var snapshot,
      let index = snapshot.tasks.firstIndex(where: { !$0.isCompleted })
    else { return }
    snapshot.tasks[index].preferredTimeWindow = window
    snapshot.updatedAt = now()
    self.snapshot = snapshot
    AIscendHaptics.selection()
    await persist()
  }

  func completeFirstAction() async {
    guard var snapshot,
      let index = snapshot.tasks.firstIndex(where: { !$0.isCompleted })
    else { return }
    snapshot.tasks[index].completionState = .completed
    snapshot.tasks[index].completedAt = now()
    snapshot.firstActionCompleted = true
    snapshot.onboardingStage = .firstActionComplete
    snapshot.updatedAt = now()
    self.snapshot = snapshot
    trackOnce(
      "first_task_completed", extra: ["task_category": snapshot.tasks[index].category.rawValue])
    AIscendHaptics.success()
    await persist()
  }

  func showDayOne() async {
    transition(to: .dayOne)
    await persist()
  }

  @discardableResult
  func completeOnboarding() async -> AscensionPlanDestination {
    guard var snapshot else { return .report }
    snapshot.onboardingStage = .completed
    snapshot.journeyDay = 1
    snapshot.completedAt = now()
    snapshot.updatedAt = now()
    self.snapshot = snapshot
    trackOnce("post_scan_completed")
    trackOnce("routine_entered", extra: ["journey_day": snapshot.journeyDay])
    await persist()
    return AscensionPlanNavigationPolicy.destination(after: .completed)
  }

  private func finishPlanBuild(afterDelay: Bool) async {
    if afterDelay {
      try? await Task.sleep(nanoseconds: 1_350_000_000)
    }
    guard !Task.isCancelled, var snapshot else { return }
    if snapshot.tasks.isEmpty {
      snapshot.tasks = AscensionPlanGenerator.tasks(for: snapshot, now: now())
    }
    if !PremiumAccessManager.shared.isPremium {
      snapshot.tasks = Array(snapshot.tasks.prefix(3))
    }
    snapshot.onboardingStage = .planReady
    snapshot.updatedAt = now()
    self.snapshot = snapshot
    trackOnce("ascension_plan_generated", extra: ["task_count": snapshot.tasks.count])
    AIscendHaptics.softImpact()
    await persist()
  }

  private func transition(to stage: AscensionPlanStage) {
    guard var snapshot else { return }
    snapshot.onboardingStage = stage
    snapshot.updatedAt = now()
    self.snapshot = snapshot
    AIscendHaptics.softImpact()
  }

  private func trackOnce(_ name: String, extra: [String: Any] = [:]) {
    guard var snapshot, !snapshot.recordedAnalyticsEvents.contains(name) else { return }
    snapshot.recordedAnalyticsEvents.append(name)
    self.snapshot = snapshot
    var parameters: [String: Any] = [
      "source": "post_scan",
      "source_scan_type": snapshot.sourceScanType,
      "onboarding_stage": snapshot.onboardingStage.rawValue,
      "priority_count": snapshot.priorities.count,
      "journey_day": snapshot.journeyDay,
    ]
    parameters.merge(extra) { _, new in new }
    AnalyticsManager.logRaw(name, parameters: parameters)
  }

  private var draftKey: String { "aiscend.ascension.reviewDraft.\(userID)" }

  private func persist() async {
    guard var snapshot else { return }
    snapshot.updatedAt = now()
    self.snapshot = snapshot
    guard hasApprovedPlan else {
      if let data = try? JSONEncoder().encode(snapshot) {
        UserDefaults.standard.set(data, forKey: draftKey)
      }
      return
    }
    isSaving = true
    do {
      try await repository.save(snapshot)
      UserDefaults.standard.removeObject(forKey: draftKey)
      syncMessage = nil
    } catch {
      syncMessage = "Saved on this device. Cloud sync will retry on your next step."
    }
    isSaving = false
  }
}
