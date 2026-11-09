import Foundation
import Testing

@testable import AIscend

struct AscensionPlanTests {
  @Test @MainActor func reviewingDoesNotApplyRoutineUntilApproved() async {
    let userID = "review-test-\(UUID().uuidString)"
    let repository = InMemoryAscensionPlanRepository()
    let viewModel = PostScanAscensionViewModel(result: .previewPremium, userID: userID, repository: repository)
    await viewModel.load()
    await viewModel.showPriorities()
    #expect(await repository.load(userID: userID) == nil)

    let resumed = PostScanAscensionViewModel(result: .previewPremium, userID: userID, repository: repository)
    await resumed.load()
    #expect(resumed.stage == viewModel.stage)
    await resumed.approvePlan()
    #expect(await repository.load(userID: userID) != nil)
  }

  @Test func priorityRankingIsDeterministicAndScanDerived() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let first = AscensionScanAdapter.makeSnapshot(
      from: .previewPremium,
      userID: "user-a",
      now: now
    )
    let second = AscensionScanAdapter.makeSnapshot(
      from: .previewPremium,
      userID: "user-a",
      now: now
    )

    #expect(first.priorities == second.priorities)
    #expect(first.priorities.count == 3)
    #expect(
      first.priorities.map(\.priorityScore) == first.priorities.map(\.priorityScore).sorted(by: >))
    #expect(
      first.priorities.allSatisfy { !$0.sourceScanMetric.isEmpty && !$0.recommendedActions.isEmpty }
    )
  }

  @Test func planGeneratorCreatesThreeManageableFullySpecifiedTasks() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    var snapshot = AscensionScanAdapter.makeSnapshot(
      from: .previewPremium, userID: "user-a", now: now)
    snapshot.selectedGoalID = AscensionGoalKind.improveOverallAppearance.rawValue

    let tasks = AscensionPlanGenerator.tasks(for: snapshot, now: now)

    #expect(tasks.count == 3)
    #expect(tasks.first?.completionState == .completed)
    #expect(tasks.dropFirst().allSatisfy { $0.completionState == .pending })
    #expect(
      tasks.allSatisfy { task in
        !task.id.isEmpty
          && task.userID == "user-a"
          && !task.title.isEmpty
          && !task.shortDescription.isEmpty
          && !task.reason.isEmpty
          && !task.source.isEmpty
          && !task.goalID.isEmpty
      })
  }

  @Test func firstPendingTaskIsARealHabitForTheTopPriority() throws {
    let snapshot = AscensionScanAdapter.makeSnapshot(from: .previewPremium, userID: "user-a")
    let top = try #require(snapshot.priorities.first)

    let tasks = AscensionPlanGenerator.tasks(for: snapshot)
    let first = try #require(tasks.first { !$0.isCompleted })

    #expect(first.title == AscensionPlanGenerator.habit(for: top.category).title)
    #expect(first.estimatedDuration > 0)
    #expect(first.reason.contains("\(Int(top.currentScore.rounded()))"))
  }

  @Test func taskPersistenceRoundTripsPlanSnapshot() async throws {
    let repository = InMemoryAscensionPlanRepository()
    var snapshot = AscensionScanAdapter.makeSnapshot(from: .previewPremium, userID: "user-a")
    snapshot.selectedGoalID = AscensionGoalKind.improveSkin.rawValue
    snapshot.tasks = AscensionPlanGenerator.tasks(for: snapshot)
    snapshot.onboardingStage = .planReady

    try await repository.save(snapshot)
    let restored = await repository.load(userID: "user-a")

    #expect(restored == snapshot)
    #expect(restored?.tasks.count == 3)
  }

  @Test @MainActor func partialOnboardingRecoversAtSavedStage() async throws {
    let repository = InMemoryAscensionPlanRepository()
    var snapshot = AscensionScanAdapter.makeSnapshot(from: .previewPremium, userID: "user-a")
    snapshot.selectedGoalID = snapshot.recommendedGoalID
    snapshot.tasks = AscensionPlanGenerator.tasks(for: snapshot)
    snapshot.onboardingStage = .firstActionSetup
    try await repository.save(snapshot)

    let viewModel = PostScanAscensionViewModel(
      result: .previewPremium,
      userID: "user-a",
      repository: repository
    )
    await viewModel.load()

    #expect(viewModel.stage == .firstActionSetup)
    #expect(viewModel.snapshot?.tasks == snapshot.tasks)
  }

  @Test @MainActor func firstTaskCompletionPersistsFeedbackLoopState() async throws {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let repository = InMemoryAscensionPlanRepository()
    var snapshot = AscensionScanAdapter.makeSnapshot(
      from: .previewPremium, userID: "user-a", now: now)
    snapshot.selectedGoalID = snapshot.recommendedGoalID
    snapshot.tasks = AscensionPlanGenerator.tasks(for: snapshot, now: now)
    snapshot.onboardingStage = .firstActionSetup
    try await repository.save(snapshot)

    let viewModel = PostScanAscensionViewModel(
      result: .previewPremium,
      userID: "user-a",
      repository: repository,
      now: { now }
    )
    await viewModel.load()
    await viewModel.completeFirstAction()
    let restored = await repository.load(userID: "user-a")

    #expect(restored?.firstActionCompleted == true)
    #expect(restored?.onboardingStage == .firstActionComplete)
    #expect(restored?.tasks.filter(\.isCompleted).count == 2)
    #expect(restored?.tasks.first { $0.category != .baseline }?.completedAt == now)
  }

  @Test func completedPostScanFlowNavigatesIntoRoutine() {
    #expect(AscensionPlanNavigationPolicy.destination(after: .completed) == .routine)
    #expect(AscensionPlanNavigationPolicy.destination(after: .dayOne) == .report)
  }
}

private actor InMemoryAscensionPlanRepository: AscensionPlanPersisting {
  private var snapshots: [String: AscensionPlanSnapshot] = [:]

  func load(userID: String) async -> AscensionPlanSnapshot? {
    snapshots[userID]
  }

  func save(_ snapshot: AscensionPlanSnapshot) async throws {
    snapshots[snapshot.userID] = snapshot
  }
}
