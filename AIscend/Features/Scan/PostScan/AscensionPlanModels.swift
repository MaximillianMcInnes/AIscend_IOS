//
//  AscensionPlanModels.swift
//  AIscend
//

import Foundation

enum AscensionPlanStage: String, Codable, CaseIterable, Sendable {
  case reveal
  case priorities
  case goalSelection
  case buildingPlan
  case planReady
  case firstAction
  case firstActionSetup
  case firstActionComplete
  case dayOne
  case completed

  var progress: Double {
    switch self {
    case .reveal: 0.08
    case .priorities: 0.22
    case .goalSelection: 0.36
    case .buildingPlan: 0.50
    case .planReady: 0.62
    case .firstAction: 0.72
    case .firstActionSetup: 0.80
    case .firstActionComplete: 0.90
    case .dayOne: 0.96
    case .completed: 1
    }
  }
}

enum AscensionPriorityCategory: String, Codable, CaseIterable, Sendable {
  case skin
  case overallAppearance
  case facialHarmony
  case eyePresentation
  case lowerThird
  case sideProfile
  case healthPresentation

  var symbol: String {
    switch self {
    case .skin: "drop.fill"
    case .overallAppearance: "sparkles"
    case .facialHarmony: "face.smiling.inverse"
    case .eyePresentation: "eye.fill"
    case .lowerThird: "triangle.bottomhalf.filled"
    case .sideProfile: "person.crop.rectangle.stack.fill"
    case .healthPresentation: "heart.text.square.fill"
    }
  }
}

enum AscensionEstimatedDifficulty: String, Codable, CaseIterable, Sendable {
  case easy
  case moderate
  case committed

  var title: String { rawValue.capitalized }
}

struct ImprovementPriority: Identifiable, Codable, Hashable, Sendable {
  let id: String
  let category: AscensionPriorityCategory
  let title: String
  let reason: String
  let currentScore: Double
  let targetScore: Double
  let priorityScore: Double
  let estimatedDifficulty: AscensionEstimatedDifficulty
  let estimatedTimeframe: String
  let recommendedActions: [String]
  let sourceScanMetric: String
}

enum AscensionGoalKind: String, Codable, CaseIterable, Identifiable, Sendable {
  case improveSkin
  case improveOverallAppearance
  case improvePhysique
  case lookHealthier
  case improveFacialPresentation
  case fullTransformation

  var id: String { rawValue }

  var title: String {
    switch self {
    case .improveSkin: "Improve my skin"
    case .improveOverallAppearance: "Improve overall appearance"
    case .improvePhysique: "Improve physique"
    case .lookHealthier: "Look healthier"
    case .improveFacialPresentation: "Improve facial presentation"
    case .fullTransformation: "Full transformation"
    }
  }

  var detail: String {
    switch self {
    case .improveSkin: "Build a consistent, scan-led skin routine."
    case .improveOverallAppearance: "Prioritise the changes with the highest visible payoff."
    case .improvePhysique: "Introduce body and fitness foundations progressively."
    case .lookHealthier: "Focus on recovery, hydration, and daily presentation."
    case .improveFacialPresentation: "Work on grooming, framing, and facial presentation."
    case .fullTransformation: "Build across appearance, health, and physique over time."
    }
  }

  var symbol: String {
    switch self {
    case .improveSkin: "drop.fill"
    case .improveOverallAppearance: "sparkles"
    case .improvePhysique: "figure.strengthtraining.traditional"
    case .lookHealthier: "heart.fill"
    case .improveFacialPresentation: "face.smiling"
    case .fullTransformation: "arrow.up.right.circle.fill"
    }
  }
}

enum AscensionTaskCategory: String, Codable, CaseIterable, Sendable {
  case baseline
  case skincare
  case grooming
  case health
  case fitness
  case progress
  case style
  case recovery
}

enum AscensionTaskFrequency: String, Codable, CaseIterable, Sendable {
  case once
  case daily
  case weekly
}

enum AscensionPreferredTimeWindow: String, Codable, CaseIterable, Identifiable, Sendable {
  case earlyMorning
  case morning
  case lateMorning
  case evening
  case flexible

  var id: String { rawValue }

  var title: String {
    switch self {
    case .earlyMorning: "Early"
    case .morning: "Morning"
    case .lateMorning: "Later"
    case .evening: "Evening"
    case .flexible: "Flexible"
    }
  }

  var detail: String {
    switch self {
    case .earlyMorning: "6–8"
    case .morning: "8–10"
    case .lateMorning: "10–12"
    case .evening: "18–21"
    case .flexible: "Any time"
    }
  }
}

enum AscensionTaskPriority: String, Codable, CaseIterable, Sendable {
  case low
  case medium
  case high
}

enum AscensionTaskCompletionState: String, Codable, CaseIterable, Sendable {
  case pending
  case inProgress
  case completed
  case skipped
}

struct AscensionRoutineTask: Identifiable, Codable, Hashable, Sendable {
  let id: String
  let userID: String
  let category: AscensionTaskCategory
  let title: String
  let shortDescription: String
  let reason: String
  let estimatedDuration: Int
  let frequency: AscensionTaskFrequency
  var preferredTimeWindow: AscensionPreferredTimeWindow
  let priority: AscensionTaskPriority
  var completionState: AscensionTaskCompletionState
  let createdAt: Date
  var completedAt: Date?
  let source: String
  let goalID: String

  var isCompleted: Bool { completionState == .completed }
}

struct AscensionJourneyDay: Identifiable, Codable, Hashable, Sendable {
  let day: Int
  let title: String
  let focus: String
  let category: String
  let taskPrompt: String
  let measuresProgress: Bool

  var id: Int { day }
}

struct AscensionJourneyDefinition: Identifiable, Codable, Hashable, Sendable {
  let id: String
  let version: Int
  let days: [AscensionJourneyDay]

  static let introductory = AscensionJourneyDefinition(
    id: "introductory-seven-day-v1",
    version: 1,
    days: [
      AscensionJourneyDay(
        day: 1, title: "Baseline + routine", focus: "Start with one repeatable action.",
        category: "foundation", taskPrompt: "Activate your first morning routine.",
        measuresProgress: false),
      AscensionJourneyDay(
        day: 2, title: "Your priorities",
        focus: "Understand the highest-payoff scan opportunities.", category: "scan_priorities",
        taskPrompt: "Review your top improvement priority.", measuresProgress: false),
      AscensionJourneyDay(
        day: 3, title: "Body baseline", focus: "Introduce physique and movement without overload.",
        category: "fitness", taskPrompt: "Set a simple body or movement baseline.",
        measuresProgress: false),
      AscensionJourneyDay(
        day: 4, title: "Appearance + style",
        focus: "Connect presentation choices to your features.", category: "style",
        taskPrompt: "Choose one presentation upgrade.", measuresProgress: false),
      AscensionJourneyDay(
        day: 5, title: "Personal optimisation", focus: "Add one health or recovery lever.",
        category: "optimisation", taskPrompt: "Select your next compounding habit.",
        measuresProgress: false),
      AscensionJourneyDay(
        day: 6, title: "Prepare progress", focus: "Make tomorrow's comparison consistent.",
        category: "progress_preparation", taskPrompt: "Review the progress-scan checklist.",
        measuresProgress: false),
      AscensionJourneyDay(
        day: 7, title: "First progress check", focus: "Measure what changed and tune the plan.",
        category: "rescan", taskPrompt: "Complete your first progress check or rescan.",
        measuresProgress: true),
    ]
  )
}

struct AscensionPlanSnapshot: Identifiable, Codable, Hashable, Sendable {
  static let schemaVersion = 1

  let id: String
  let userID: String
  let sourceScanID: String
  let sourceScanType: String
  let baselineScore: Double
  let strongestAreaTitle: String
  var selectedGoalID: String?
  let recommendedGoalID: String
  let priorities: [ImprovementPriority]
  var tasks: [AscensionRoutineTask]
  var onboardingStage: AscensionPlanStage
  var firstActionCompleted: Bool
  var journeyDay: Int
  let journeyDefinitionID: String
  let createdAt: Date
  var updatedAt: Date
  var completedAt: Date?
  var recordedAnalyticsEvents: [String]
  let schemaVersion: Int

  var completedTaskCount: Int { tasks.filter(\.isCompleted).count }
  var pendingTasks: [AscensionRoutineTask] { tasks.filter { !$0.isCompleted } }
  var selectedGoal: AscensionGoalKind? { selectedGoalID.flatMap(AscensionGoalKind.init(rawValue:)) }
  var recommendedGoal: AscensionGoalKind {
    AscensionGoalKind(rawValue: recommendedGoalID) ?? .improveOverallAppearance
  }
}

enum AscensionPlanDestination: Equatable, Sendable {
  case report
  case routine
}

enum AscensionPlanNavigationPolicy {
  static func destination(after stage: AscensionPlanStage) -> AscensionPlanDestination {
    stage == .completed ? .routine : .report
  }
}
