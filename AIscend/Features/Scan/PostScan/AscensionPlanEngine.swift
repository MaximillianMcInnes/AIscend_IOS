//
//  AscensionPlanEngine.swift
//  AIscend
//

import Foundation

enum AscensionScanAdapter {
  private struct Candidate {
    let category: AscensionPriorityCategory
    let title: String
    let score: Double
    let impactWeight: Double
    let difficulty: AscensionEstimatedDifficulty
    let timeframe: String
    let reason: String
    let actions: [String]
    let sourceMetric: String
  }

  static func makeSnapshot(
    from record: PersistedScanRecord,
    userID: String,
    now: Date = .now
  ) -> AscensionPlanSnapshot {
    let sourceScanID =
      nonEmpty(record.meta.scanId)
      ?? "scan-\(Int((record.savedAt ?? now).timeIntervalSince1970))"
    let candidates = priorityCandidates(from: record)
    let priorities =
      candidates
      .map(makePriority)
      .sorted { lhs, rhs in
        if lhs.priorityScore != rhs.priorityScore {
          return lhs.priorityScore > rhs.priorityScore
        }
        return lhs.id < rhs.id
      }
      .prefix(3)
    let resolvedPriorities = Array(priorities)
    let strongest = candidates.max { lhs, rhs in lhs.score < rhs.score }
    let recommendedGoal = recommendedGoal(for: resolvedPriorities)

    return AscensionPlanSnapshot(
      id: "ascension-\(safeIdentifier(sourceScanID))",
      userID: userID,
      sourceScanID: sourceScanID,
      sourceScanType: nonEmpty(record.meta.type) ?? "face",
      baselineScore: clamp(record.overallScoreValue ?? candidates.map(\.score).average ?? 0),
      strongestAreaTitle: strongest?.title ?? "Your baseline consistency",
      selectedGoalID: nil,
      recommendedGoalID: recommendedGoal.rawValue,
      priorities: resolvedPriorities,
      tasks: [],
      onboardingStage: .reveal,
      firstActionCompleted: false,
      journeyDay: 1,
      journeyDefinitionID: AscensionJourneyDefinition.introductory.id,
      createdAt: now,
      updatedAt: now,
      completedAt: nil,
      recordedAnalyticsEvents: [],
      schemaVersion: AscensionPlanSnapshot.schemaVersion
    )
  }

  private static func priorityCandidates(from record: PersistedScanRecord) -> [Candidate] {
    let result = record.payload.result
    var candidates: [Candidate] = []

    if let score = result.scores.skin {
      candidates.append(
        Candidate(
          category: .skin,
          title: "Skin quality",
          score: clamp(score),
          impactWeight: 1.18,
          difficulty: .easy,
          timeframe: "2–6 weeks",
          reason: "Skin is highly visible and responds well to a consistent, low-friction routine.",
          actions: [
            "Build a simple morning routine", "Protect with daily SPF",
            "Review skin progress weekly",
          ],
          sourceMetric: "scores.skin"
        )
      )
    }

    if let score = result.landmarkScores.harmony
      ?? result.landmarkAnalysis.category("harmony")?.displayScore
    {
      candidates.append(
        Candidate(
          category: .facialHarmony,
          title: "Facial harmony",
          score: clamp(score),
          impactWeight: 1.06,
          difficulty: .moderate,
          timeframe: "4–8 weeks",
          reason:
            "Presentation, grooming, posture, and framing can improve how overall balance reads.",
          actions: [
            "Refine facial framing", "Use consistent progress photos",
            "Prioritise the highest-payoff presentation cue",
          ],
          sourceMetric: "landmark_analysis.categories.harmony"
        )
      )
    }

    if let score = result.scores.eyes {
      candidates.append(
        Candidate(
          category: .eyePresentation,
          title: "Eye-area presentation",
          score: clamp(score),
          impactWeight: 1.02,
          difficulty: .easy,
          timeframe: "1–4 weeks",
          reason:
            "Small changes to recovery, brows, and eye-area presentation can change the total facial read quickly.",
          actions: [
            "Set an eye-area recovery cue", "Refine brow framing",
            "Track consistency before adding complexity",
          ],
          sourceMetric: "scores.eyes"
        )
      )
    }

    if let score = result.scores.jaw {
      candidates.append(
        Candidate(
          category: .lowerThird,
          title: "Lower-third presentation",
          score: clamp(score),
          impactWeight: 0.96,
          difficulty: .committed,
          timeframe: "6–12 weeks",
          reason:
            "Posture, body composition, grooming, and photo consistency influence how the lower third presents.",
          actions: [
            "Set a posture cue", "Keep grooming lines consistent",
            "Measure change with matched-angle scans",
          ],
          sourceMetric: "scores.jaw"
        )
      )
    }

    if let score = result.scores.sideProfile {
      candidates.append(
        Candidate(
          category: .sideProfile,
          title: "Side-profile presentation",
          score: clamp(score),
          impactWeight: 0.92,
          difficulty: .moderate,
          timeframe: "4–10 weeks",
          reason:
            "Consistent posture, hair, and grooming choices can improve profile presentation without overcomplicating the plan.",
          actions: [
            "Use a posture reminder", "Choose profile-aware hair framing",
            "Repeat scans at the same angle",
          ],
          sourceMetric: "scores.side_profile"
        )
      )
    }

    if candidates.isEmpty {
      let score = clamp(record.overallScoreValue ?? 60)
      candidates.append(
        Candidate(
          category: .overallAppearance,
          title: "Overall presentation",
          score: score,
          impactWeight: 1,
          difficulty: .easy,
          timeframe: "2–6 weeks",
          reason:
            "Your baseline is ready to become a focused routine built around repeatable daily actions.",
          actions: [
            "Start one morning routine", "Complete a weekly review", "Rescan in seven days",
          ],
          sourceMetric: "scores.overall"
        )
      )
    }

    return candidates
  }

  private static func makePriority(_ candidate: Candidate) -> ImprovementPriority {
    let difficultyPenalty: Double
    switch candidate.difficulty {
    case .easy: difficultyPenalty = 0
    case .moderate: difficultyPenalty = 4
    case .committed: difficultyPenalty = 8
    }
    let opportunity = 100 - candidate.score
    let priorityScore = min(
      max(opportunity * candidate.impactWeight + 12 - difficultyPenalty, 0), 100)

    return ImprovementPriority(
      id: candidate.category.rawValue,
      category: candidate.category,
      title: candidate.title,
      reason: candidate.reason,
      currentScore: candidate.score,
      targetScore: min(candidate.score + (candidate.difficulty == .easy ? 12 : 9), 92),
      priorityScore: priorityScore,
      estimatedDifficulty: candidate.difficulty,
      estimatedTimeframe: candidate.timeframe,
      recommendedActions: candidate.actions,
      sourceScanMetric: candidate.sourceMetric
    )
  }

  private static func recommendedGoal(for priorities: [ImprovementPriority]) -> AscensionGoalKind {
    guard let first = priorities.first else { return .improveOverallAppearance }
    switch first.category {
    case .skin: return .improveSkin
    case .healthPresentation: return .lookHealthier
    case .facialHarmony, .eyePresentation, .lowerThird, .sideProfile:
      return .improveFacialPresentation
    case .overallAppearance: return .improveOverallAppearance
    }
  }

  private static func safeIdentifier(_ value: String) -> String {
    let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
    let mapped = value.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
    return String(mapped).prefix(80).lowercased()
  }

  private static func nonEmpty(_ value: String?) -> String? {
    let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return trimmed.isEmpty ? nil : trimmed
  }

  private static func clamp(_ score: Double) -> Double {
    min(max(score, 0), 100)
  }
}

enum AscensionPlanGenerator {
  /// A real habit for one scan area: something the user can do today, not a settings step.
  struct Habit: Equatable {
    let title: String
    let how: String
    let why: String
    let minutes: Int
    let category: AscensionTaskCategory
    let window: AscensionPreferredTimeWindow
  }

  static func habit(for category: AscensionPriorityCategory) -> Habit {
    switch category {
    case .skin:
      Habit(
        title: "Cleanse, moisturise, SPF 30+",
        how: "Lukewarm rinse, a pea of moisturiser, then two finger-lengths of SPF over face and neck.",
        why: "Daily sunscreen and a gentle routine are the first steps dermatologists recommend for visible skin quality.",
        minutes: 3, category: .skincare, window: .morning)
    case .eyePresentation:
      Habit(
        title: "Cold rinse around the eyes",
        how: "Splash cold water or hold a cold spoon under each eye for 30 seconds.",
        why: "Cold briefly reduces morning puffiness. Sleep does the long-term work, so your plan tracks that too.",
        minutes: 1, category: .recovery, window: .morning)
    case .lowerThird:
      Habit(
        title: "10 chin tucks",
        how: "Sit tall, glide your chin straight back, hold 3 seconds, release. Ten times.",
        why: "Forward head posture softens how the jaw and neck line read in photos. Chin tucks train the opposite position.",
        minutes: 2, category: .fitness, window: .morning)
    case .sideProfile:
      Habit(
        title: "Wall posture check",
        how: "Heels, back and head against a wall for 60 seconds. Notice where your head wants to sit.",
        why: "Side profile shots pick up head and neck position more than anything else you can change day to day.",
        minutes: 1, category: .fitness, window: .morning)
    case .facialHarmony:
      // Balance is mostly bone; leaner shows the structure you have (was a grooming pass Max found pointless).
      Habit(
        title: "20-minute brisk walk",
        how: "Walk fast enough that talking takes a little effort. After a meal works well.",
        why: "Your proportions are set, but lower body fat lets the structure you have show, so your face reads more balanced.",
        minutes: 20, category: .fitness, window: .flexible)
    case .healthPresentation, .overallAppearance:
      Habit(
        title: "Water + 10 minutes of daylight",
        how: "A full glass of water when you wake, then get outside or by a bright window for 10 minutes.",
        why: "Hydration and morning light support sleep, and sleep shows in your skin and eyes.",
        minutes: 10, category: .health, window: .morning)
    }
  }

  /// Baseline (already done, so day 1 starts with a tick) plus one real habit for each of the
  /// two biggest scan priorities. Only one priority: the second slot is the day-7 re-scan.
  static func tasks(for snapshot: AscensionPlanSnapshot, now: Date = .now) -> [AscensionRoutineTask]
  {
    let goal = snapshot.selectedGoal ?? snapshot.recommendedGoal
    let goalID = goal.rawValue
    let priorities: [ImprovementPriority?] = snapshot.priorities.isEmpty
      ? [ImprovementPriority?.none] : snapshot.priorities.prefix(2).map(Optional.some)

    func habitTask(_ priority: ImprovementPriority?, rank: Int) -> AscensionRoutineTask {
      let habit = Self.habit(for: priority?.category ?? .overallAppearance)
      let scoreLine = priority.map {
        "Your \($0.title.lowercased()) scored \(Int($0.currentScore.rounded())). "
      } ?? ""
      return AscensionRoutineTask(
        id: "\(snapshot.id)-habit-\(rank)",
        userID: snapshot.userID,
        category: habit.category,
        title: habit.title,
        shortDescription: habit.how,
        reason: scoreLine + habit.why,
        estimatedDuration: habit.minutes,
        frequency: .daily,
        preferredTimeWindow: habit.window,
        priority: rank == 1 ? .high : .medium,
        completionState: .pending,
        createdAt: now,
        completedAt: nil,
        source: "post_scan",
        goalID: goalID
      )
    }

    var tasks = [
      AscensionRoutineTask(
        id: "\(snapshot.id)-baseline",
        userID: snapshot.userID,
        category: .baseline,
        title: "Baseline scan",
        shortDescription: "Done. Every future scan is measured against this one.",
        reason: "A consistent baseline makes future progress measurable.",
        estimatedDuration: 0,
        frequency: .once,
        preferredTimeWindow: .flexible,
        priority: .high,
        completionState: .completed,
        createdAt: now,
        completedAt: now,
        source: "post_scan",
        goalID: goalID
      )
    ]
    tasks += priorities.enumerated().map { habitTask($1, rank: $0 + 1) }

    if tasks.count < 3 {
      tasks.append(
        AscensionRoutineTask(
          id: "\(snapshot.id)-weekly-progress",
          userID: snapshot.userID,
          category: .progress,
          title: "Day 7 re-scan",
          shortDescription: "Same light, same angle. AIscend compares it with today's baseline.",
          reason: "A fixed review point answers when AIscend will measure progress again.",
          estimatedDuration: 3,
          frequency: .weekly,
          preferredTimeWindow: .evening,
          priority: .medium,
          completionState: .pending,
          createdAt: now,
          completedAt: nil,
          source: "post_scan",
          goalID: goalID
        ))
    }
    return tasks
  }
}

enum AscensionRoutineTaskAdapter {
  static func routineTasks(from snapshot: AscensionPlanSnapshot) -> [ScanGeneratedRoutineTask] {
    snapshot.tasks.map { task in
      let category: ScanRoutineTaskCategory
      switch task.category {
      case .skincare: category = .skincareAM
      case .grooming: category = .facialHarmony
      case .baseline, .progress, .health, .fitness, .style, .recovery: category = .maintenance
      }

      let frequency: ScanRoutineTaskFrequency
      switch task.frequency {
      case .once, .daily: frequency = task.preferredTimeWindow == .evening ? .pm : .daily
      case .weekly: frequency = .weekly
      }

      let priority: ScanRoutineTaskPriority
      switch task.priority {
      case .low: priority = .low
      case .medium: priority = .medium
      case .high: priority = .high
      }

      let completedDates =
        task.isCompleted
        ? [ScanGeneratedRoutineTask.dateKey(for: task.completedAt ?? snapshot.updatedAt)] : []
      return ScanGeneratedRoutineTask(
        id: task.id,
        scanId: snapshot.sourceScanID,
        userId: snapshot.userID,
        title: task.title,
        description: task.shortDescription,
        category: category,
        frequency: frequency,
        priority: priority,
        linkedFeature: "ascension_plan.\(task.goalID)",
        triggerValue: snapshot.priorities.first?.id ?? "baseline",
        estimatedMinutes: task.estimatedDuration,
        xpReward: task.isCompleted ? 10 : (task.priority == .high ? 16 : 12),
        isActive: task.category != .baseline,
        isGeneratedFromScan: true,
        completedDates: completedDates,
        currentStreak: task.isCompleted ? 1 : 0,
        longestStreak: task.isCompleted ? 1 : 0,
        lastCompletedDate: completedDates.last,
        createdAt: task.createdAt,
        updatedAt: snapshot.updatedAt
      )
    }
  }
}

extension Array where Element == Double {
  fileprivate var average: Double? {
    isEmpty ? nil : reduce(0, +) / Double(count)
  }
}
