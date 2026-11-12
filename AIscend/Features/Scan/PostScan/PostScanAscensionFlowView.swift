//
//  PostScanAscensionFlowView.swift
//  AIscend
//
//  "Build your plan": Cendi walks the user from their score to their biggest
//  opportunity to their first habits, one idea per page.
//

import SwiftUI

struct PostScanAscensionFlowView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @StateObject private var viewModel: PostScanAscensionViewModel
  @State private var revealAppeared = false
  /// Free-tier steps layered over the shared plan stages: a second question, the
  /// "missing out" page and the premium carousel before the plan is built.
  @State private var freeStep: FreeUpsellStep?
  @State private var didShowFreeUpsell = false
  @State private var paceChoice: PaceChoice?
  /// Everyone finishes on the Skin Labs hand-off before entering the routine.
  @State private var showsSkinLabsPush = false
  /// Missing-out page: which column of the light Free/Premium toggle is showing.
  @State private var showsPremiumPlan = true
  /// Plan page: the baseline row ticks itself off a beat after the page lands.
  @State private var planChecked = false
  @State private var planCheer: CendiEvent?

  let isPremium: Bool
  let potentialScore: Double?
  let onViewReport: () -> Void
  /// Opens the paywall; the closure passed in runs once it closes.
  let onRequestPremium: (@escaping () -> Void) -> Void
  let onOpenSkinLabs: (() -> Void)?
  let onEnterRoutine: () -> Void

  private enum FreeUpsellStep {
    case pace
    case missingOut
    case carousel
  }

  private enum PaceChoice: String, CaseIterable, Identifiable {
    case fast, steady, relaxed

    var id: String { rawValue }

    var title: String {
      switch self {
      case .fast: "As fast as possible"
      case .steady: "Over the next few months"
      case .relaxed: "No rush, slow and steady"
      }
    }

    var detail: String {
      switch self {
      case .fast: "Daily actions across every weak area"
      case .steady: "A consistent routine you can keep"
      case .relaxed: "One or two habits at a time"
      }
    }

    var symbol: String {
      switch self {
      case .fast: "bolt.fill"
      case .steady: "chart.line.uptrend.xyaxis"
      case .relaxed: "leaf.fill"
      }
    }
  }

  init(
    result: PersistedScanRecord,
    userID: String,
    isPremium: Bool = false,
    repository: any AscensionPlanPersisting = AscensionPlanRepository(),
    onViewReport: @escaping () -> Void,
    onRequestPremium: @escaping (@escaping () -> Void) -> Void = { $0() },
    onOpenSkinLabs: (() -> Void)? = nil,
    onEnterRoutine: @escaping () -> Void
  ) {
    self.isPremium = isPremium
    self.potentialScore = result.potentialScoreValue
    self.onRequestPremium = onRequestPremium
    self.onOpenSkinLabs = onOpenSkinLabs
    _viewModel = StateObject(
      wrappedValue: PostScanAscensionViewModel(
        result: result,
        userID: userID,
        repository: repository
      )
    )
    self.onViewReport = onViewReport
    self.onEnterRoutine = onEnterRoutine
  }

  var body: some View {
    ZStack {
      AIscendBackdrop()
      ResultsAmbientLayer()

      if viewModel.isLoading || viewModel.snapshot == nil {
        loadingState
      } else if showsSkinLabsPush {
        ScanSkinLabsPushView(
          onScanSkin: onOpenSkinLabs,
          onContinue: onEnterRoutine
        )
        .transition(.opacity.combined(with: .move(edge: .trailing)))
      } else if freeStep == .carousel {
        AIscendPremiumCarousel(
          slides: PremiumCarouselSlide.routine,
          finalButtonTitle: "Unlock my full routine",
          onFinish: finishFreeUpsell
        )
        .transition(.opacity.combined(with: .move(edge: .trailing)))
      } else {
        mainContent
          .transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : 0.985)))
      }
    }
    .background(AIscendTheme.Colors.appBackground.ignoresSafeArea())
    .task { await viewModel.load() }
    .animation(reduceMotion ? nil : AIscendTheme.Motion.soft, value: viewModel.stage)
    .animation(reduceMotion ? nil : AIscendTheme.Motion.soft, value: freeStep)
    .animation(reduceMotion ? nil : AIscendTheme.Motion.soft, value: showsSkinLabsPush)
    .preferredColorScheme(.dark)
  }

  private var mainContent: some View {
    VStack(spacing: 0) {
      topBar

      ScrollView(showsIndicators: false) {
        page
          .frame(maxWidth: 620)
          .frame(maxWidth: .infinity)
          .padding(.horizontal, AIscendTheme.Spacing.screenInset)
          .padding(.top, AIscendTheme.Spacing.large)
          .padding(.bottom, 132)
      }
      // A deep fade under the progress bar, so scrolled text dissolves instead of being sliced.
      .mask(
        VStack(spacing: 0) {
          LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 36)
          Color.black
        }
      )

      bottomAction
    }
  }

  private var topBar: some View {
    VStack(spacing: AIscendTheme.Spacing.small) {
      HStack {
        Text("BUILD YOUR PLAN")
          .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textSecondary)
        Spacer()
        Button(action: onViewReport) {
          Image(systemName: "xmark")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(AIscendTheme.Colors.textSecondary)
            .frame(width: 38, height: 38)
            .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
            .overlay(Circle().stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("View full scan report")
      }

      GeometryReader { geometry in
        ZStack(alignment: .leading) {
          Capsule().fill(AIscendTheme.Colors.surfaceHighlight).frame(height: 3)
          Capsule()
            .fill(AIscendTheme.Colors.accentGlow)
            .frame(width: geometry.size.width * viewModel.stage.progress, height: 3)
        }
      }
      .frame(height: 3)
      .accessibilityLabel("Ascension Plan progress")
      .accessibilityValue("\(Int(viewModel.stage.progress * 100)) percent")
    }
    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
    .padding(.top, AIscendTheme.Spacing.small)
    .padding(.bottom, AIscendTheme.Spacing.xSmall)
  }

  @ViewBuilder
  private var page: some View {
    if freeStep == .pace {
      pacePage
    } else if freeStep == .missingOut {
      missingOutPage
    } else {
      stagePage
    }
  }

  @ViewBuilder
  private var stagePage: some View {
    switch viewModel.stage {
    case .reveal:
      revealPage
    case .priorities:
      prioritiesPage
    case .goalSelection:
      goalPage
    case .buildingPlan:
      buildingPage
    case .planReady:
      planPage
    // The old time-window and Day 1 pages are gone; saved stages land on their replacements.
    case .firstAction, .firstActionSetup:
      firstActionPage
    case .firstActionComplete, .dayOne, .completed:
      firstActionCompletePage
    }
  }

  // MARK: - 1. Your score

  private var revealPage: some View {
    let score = viewModel.snapshot?.baselineScore ?? 0
    return VStack(spacing: AIscendTheme.Spacing.large) {
      cendiLead(
        viewModel.scanUpdateProposal == nil
          ? "This is your starting line. Every scan from here gets measured against it."
          : "You’ve moved since last time. Here’s your new starting line.",
        mood: .proud,
        wavesOnAppear: true
      )

      if let comparison = viewModel.scanUpdateProposal?.comparison {
        progressComparisonSummary(comparison)
      }

      ZStack {
        Circle()
          .fill(
            RadialGradient(
              colors: [AIscendTheme.Colors.accentPrimary.opacity(0.30), .clear],
              center: .center, startRadius: 10, endRadius: 130))
          .frame(width: 250, height: 250)
        Circle()
          .stroke(AIscendTheme.Colors.surfaceHighlight, lineWidth: 12)
          .frame(width: 190, height: 190)
        Circle()
          .trim(from: 0, to: revealAppeared ? min(max(score / 100, 0), 1) : 0)
          .stroke(
            AngularGradient(
              colors: [AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentGlow],
              center: .center),
            style: StrokeStyle(lineWidth: 12, lineCap: .round))
          .rotationEffect(.degrees(-90))
          .frame(width: 190, height: 190)
          .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.55), radius: 12)
        VStack(spacing: 0) {
          Text(scoreText(score))
            .font(.system(size: 64, weight: .heavy, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
          Text("Your score today")
            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
        }
      }
      .scaleEffect(revealAppeared || reduceMotion ? 1 : 0.92)
      .opacity(revealAppeared ? 1 : 0)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("Your score today: \(scoreText(score))")

      if let strongest = viewModel.snapshot?.strongestAreaTitle {
        HStack(spacing: AIscendTheme.Spacing.small) {
          Image(systemName: "checkmark.seal.fill")
            .foregroundStyle(AIscendTheme.Colors.success)
          Text("Already strong: ")
            .foregroundStyle(AIscendTheme.Colors.textSecondary)
            + Text(strongest)
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
        }
        .font(.system(size: 15, weight: .semibold, design: .rounded))
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, 10)
        .background(Capsule().fill(AIscendTheme.Colors.success.opacity(0.10)))
        .overlay(Capsule().stroke(AIscendTheme.Colors.success.opacity(0.28), lineWidth: 1))
      }
    }
    .onAppear {
      guard !revealAppeared else { return }
      if reduceMotion {
        revealAppeared = true
      } else {
        withAnimation(.spring(response: 0.9, dampingFraction: 0.86).delay(0.2)) {
          revealAppeared = true
        }
      }
    }
    .accessibilityIdentifier("post-scan-reveal")
  }

  private func progressComparisonSummary(_ comparison: GlowUpComparison) -> some View {
    DashboardGlassCard(tone: .standard) {
      VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
        HStack(alignment: .firstTextBaseline) {
          VStack(alignment: .leading, spacing: 3) {
            Text("OVERALL").aiscendTextStyle(.eyebrow)
            Text("\(scoreText(comparison.baseline.score ?? 0)) → \(scoreText(comparison.latest.score ?? 0))")
              .aiscendTextStyle(.sectionTitle)
              .monospacedDigit()
              .lineLimit(1)
              .fixedSize()
          }
          Spacer()
          if let delta = comparison.overallDelta {
            Text(deltaText(delta))
              .aiscendTextStyle(
                .metricCompact,
                color: delta >= 0 ? AIscendTheme.Colors.success : AIscendTheme.Colors.warning
              )
              .lineLimit(1)
              .fixedSize()
          }
        }

        ForEach(comparison.metricDeltas.filter { $0.delta != nil }.prefix(3)) { metric in
          HStack {
            Text(metric.title).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            Spacer()
            Text(deltaText(metric.delta ?? 0))
              .aiscendTextStyle(
                .caption,
                color: (metric.delta ?? 0) >= 0 ? AIscendTheme.Colors.success : AIscendTheme.Colors.warning
              )
              .monospacedDigit()
          }
        }
      }
    }
  }

  // MARK: - 2. Your biggest opportunity

  private var prioritiesPage: some View {
    let priorities = viewModel.snapshot?.priorities ?? []
    let top = priorities.first
    return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
      cendiLead(
        top.map { "\($0.category.shortName) has the most room to grow. That’s where we start." }
          ?? "Your baseline is ready. Let’s pick where to start.",
        mood: .curious
      )

      pageTitle("Your biggest opportunity")

      if let top {
        DashboardGlassCard(tone: .hero) {
          VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(spacing: AIscendTheme.Spacing.medium) {
              ZStack {
                Circle().fill(AIscendTheme.Colors.accentPrimary.opacity(0.22)).frame(width: 48, height: 48)
                Image(systemName: top.category.symbol)
                  .font(.system(size: 19, weight: .semibold))
                  .foregroundStyle(AIscendTheme.Colors.accentGlow)
              }
              Text(top.title)
                .aiscendTextStyle(.cardTitle)
                .fixedSize(horizontal: false, vertical: true)
              Spacer(minLength: 0)
            }

            VStack(alignment: .leading, spacing: 4) {
              Text("WHAT YOU’LL SEE CHANGE")
                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
              Text(top.category.gainLine)
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            }

            gainTrack(now: top.currentScore, target: max(top.targetScore, top.currentScore), nowLabel: "Now", targetLabel: "Target")

            Text("Estimate: \(top.estimatedTimeframe) of daily habits")
              .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
          }
        }
      }

      if priorities.count > 1 {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
          Text("ALSO IN YOUR PLAN").aiscendTextStyle(.eyebrow)
          ForEach(priorities.dropFirst().prefix(2)) { priority in
            HStack(spacing: AIscendTheme.Spacing.small) {
              Image(systemName: priority.category.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 22)
              Text(priority.title)
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
              Spacer(minLength: AIscendTheme.Spacing.small)
              Text(scoreText(priority.currentScore))
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
            }
          }
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.standard)
      }
    }
    .accessibilityIdentifier("post-scan-priorities")
  }

  // MARK: - 3. Goal

  private var goalPage: some View {
    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
      cendiLead("What do you want people to notice first? I’ll build around it.", mood: .curious)

      VStack(alignment: .leading, spacing: 4) {
        if !isPremium {
          Text("QUESTION 1 OF 2").aiscendTextStyle(.eyebrow)
        }
        pageTitle("Pick your goal")
      }

      ForEach(AscensionGoalKind.allCases) { goal in
        goalCard(goal)
      }
    }
    .accessibilityIdentifier("post-scan-goal-selection")
  }

  // MARK: - Building

  private var buildingPage: some View {
    VStack(spacing: AIscendTheme.Spacing.large) {
      Spacer(minLength: 70)
      ZStack {
        Circle()
          .fill(RadialGradient(colors: [AIscendTheme.Colors.accentGlow.opacity(0.32), .clear], center: .center, startRadius: 4, endRadius: 90))
          .frame(width: 180, height: 180)
        CendiView(mood: .thinking, size: 120, state: .thinking)
      }
      .accessibilityLabel("Cendi is building your plan")

      Text("Picking your first habits")
        .aiscendTextStyle(.sectionTitle)
      Text("Two small things, matched to your lowest scan areas.")
        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
        .multilineTextAlignment(.center)

      VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
        buildLine("Baseline saved", complete: true)
        buildLine("Weakest areas found", complete: true)
        buildLine("Matching a habit to each", complete: false)
      }
      .padding(AIscendTheme.Spacing.large)
      .aiscendPanel(.standard)
    }
    .accessibilityIdentifier("post-scan-building-plan")
  }

  // MARK: - 4. One done, N to go

  private var planPage: some View {
    let tasks = viewModel.snapshot?.tasks ?? []
    let done = tasks.filter(\.isCompleted).count
    let left = tasks.count - done
    let minutes = tasks.filter { !$0.isCompleted }.reduce(0) { $0 + $1.estimatedDuration }
    // Until the tick lands, the last completed task still shows as open.
    let shownDone = planChecked ? done : max(done - 1, 0)

    return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
      cendiLead(
        left > 0
          ? "Your scan counts as one. The next \(countWord(left)) target your weakest spots\(minutes > 0 ? ", about \(minutes) min" : "")."
          : "Everything’s ticked. That’s a real start.",
        mood: .proud,
        event: planCheer
      )

      VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
        pageTitle(left > 0 ? "\(countWord(done).capitalized) done. \(countWord(left).capitalized) to go." : "All done.")
        HStack(spacing: 6) {
          ForEach(0..<max(tasks.count, 1), id: \.self) { index in
            Capsule()
              .fill(index < shownDone ? AIscendTheme.Colors.success : AIscendTheme.Colors.surfaceHighlight)
              .frame(height: 6)
          }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(done) of \(tasks.count) done")
      }

      DashboardGlassCard(tone: .hero) {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
          ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
            taskRow(task, index: index + 1, showsCheck: task.isCompleted && (planChecked || index < shownDone))
            if index < tasks.count - 1 {
              Divider().overlay(AIscendTheme.Colors.divider)
            }
          }
        }
      }

      Text("These go into your Routine tab. Anything you already do stays in place.")
        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        .fixedSize(horizontal: false, vertical: true)
    }
    .task {
      guard !planChecked else { return }
      if !reduceMotion {
        try? await Task.sleep(nanoseconds: 450_000_000)
        guard !Task.isCancelled else { return }
      }
      withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.62)) {
        planChecked = true
      }
      AIscendHaptics.success()
      planCheer = CendiEvent(.smallSuccess, id: "post-scan-plan-cheer")
    }
    .accessibilityIdentifier("post-scan-plan-ready")
  }

  /// The first win: one real habit from the scan, done before leaving the flow.
  private var firstActionPage: some View {
    let task = viewModel.firstPendingTask
    return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
      cendiLead(
        "Let’s get your first win before you leave. \(task.map { "\($0.estimatedDuration) min" } ?? "Two minutes"), right now.",
        mood: .happy
      )

      DashboardGlassCard(tone: .hero) {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
          HStack {
            AIscendBadge(title: "FIRST WIN", symbol: "bolt.fill", style: .accent)
            Spacer(minLength: 0)
            if let task, task.estimatedDuration > 0 {
              AIscendBadge(title: "\(task.estimatedDuration) min", symbol: "clock.fill", style: .neutral)
            }
          }
          Text(task?.title ?? "Two-minute grooming pass")
            .aiscendTextStyle(.sectionTitle)
            .fixedSize(horizontal: false, vertical: true)
          Label {
            Text(task?.shortDescription ?? "")
              .aiscendTextStyle(.body)
              .fixedSize(horizontal: false, vertical: true)
          } icon: {
            Image(systemName: "hand.point.right.fill").foregroundStyle(AIscendTheme.Colors.accentGlow)
          }
          if let reason = task?.reason {
            Text(reason)
              .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
      }

      Text("Tap the button once you’ve done it. Can’t right now? It’ll be first in your routine.")
        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityIdentifier("post-scan-first-action")
  }

  private var firstActionCompletePage: some View {
    let done = viewModel.snapshot?.tasks.last { $0.isCompleted && $0.category != .baseline }
    let next = viewModel.snapshot?.pendingTasks.first
    return VStack(spacing: AIscendTheme.Spacing.large) {
      CendiView(mood: .celebrating, size: 120, event: CendiEvent(.routineComplete, id: "post-scan-first-win"))
        .frame(height: 136)
      Text("FIRST WIN")
        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.success)
      Text(done.map { "\($0.title): done" } ?? "Day 1 started")
        .font(.system(size: 30, weight: .heavy, design: .rounded))
        .foregroundStyle(AIscendTheme.Colors.textPrimary)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
      Text("The scan shows where you are. This is the part that changes it.")
        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
        .multilineTextAlignment(.center)

      VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
        if let next {
          winNextRow(symbol: "sun.max.fill", title: "Next: \(next.title)", detail: "Waiting in your Routine tab.")
        }
        winNextRow(symbol: "repeat", title: "Tomorrow: same again", detail: "Small and daily beats big and rare.")
        winNextRow(symbol: "camera.viewfinder", title: "Day 7: re-scan", detail: "Same light, same angle, so you can see what moved.")
      }
      .padding(AIscendTheme.Spacing.medium)
      .aiscendPanel(.standard)
    }
    .accessibilityIdentifier("post-scan-first-action-complete")
  }

  private func winNextRow(symbol: String, title: String, detail: String) -> some View {
    HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
      Image(systemName: symbol)
        .foregroundStyle(AIscendTheme.Colors.accentGlow)
        .frame(width: 24)
      VStack(alignment: .leading, spacing: 2) {
        Text(title).aiscendTextStyle(.cardTitle).fixedSize(horizontal: false, vertical: true)
        Text(detail).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
      }
      Spacer(minLength: 0)
    }
  }

  @ViewBuilder
  private var bottomAction: some View {
    if viewModel.stage != .buildingPlan {
      VStack(spacing: AIscendTheme.Spacing.xSmall) {
        if let syncMessage = viewModel.syncMessage {
          Text(syncMessage)
            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            .multilineTextAlignment(.center)
        }
        Button(action: primaryAction) {
          AIscendButtonLabel(
            title: primaryTitle, leadingSymbol: primarySymbol, trailingSymbol: "arrow.right")
        }
        .buttonStyle(AIscendButtonStyle(variant: .primary))
        .disabled(viewModel.isSaving)
        .accessibilityIdentifier(primaryAccessibilityIdentifier)

        if viewModel.stage == .firstAction || viewModel.stage == .firstActionSetup {
          Button("I’ll do it later") { Task { await finishIntoRoutine() } }
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.textSecondary)
            .frame(minHeight: 40)
            .buttonStyle(.plain)
            .disabled(viewModel.isSaving)
            .accessibilityIdentifier("post-scan-first-action-later")
        }
      }
      .padding(.horizontal, AIscendTheme.Spacing.screenInset)
      .padding(.top, AIscendTheme.Spacing.small)
      .padding(.bottom, AIscendTheme.Spacing.small)
      .background(AIscendTheme.Colors.appBackground.opacity(0.96).ignoresSafeArea(edges: .bottom))
    }
  }

  private var primaryTitle: String {
    switch freeStep {
    case .pace: return paceChoice == nil ? "Choose one to continue" : "Continue"
    case .missingOut: return "See what I’m missing"
    case .carousel, nil: break
    }
    return stageTitle
  }

  private var stageTitle: String {
    switch viewModel.stage {
    case .reveal: "Show me where to start"
    case .priorities: "Choose my goal"
    case .goalSelection: "Build my plan"
    case .planReady: "Add to my routine"
    case .firstAction, .firstActionSetup: "I did it"
    case .firstActionComplete, .dayOne, .completed: "Continue"
    case .buildingPlan: "Building plan"
    }
  }

  private var primarySymbol: String {
    switch viewModel.stage {
    case .firstAction, .firstActionSetup: "checkmark"
    default: "sparkles"
    }
  }

  private var primaryAccessibilityIdentifier: String {
    switch viewModel.stage {
    case .reveal: "post-scan-build-plan"
    case .priorities: "post-scan-choose-goal"
    case .goalSelection: "post-scan-generate-plan"
    case .planReady: "post-scan-start-first-action"
    case .firstAction, .firstActionSetup: "post-scan-first-action-complete"
    case .firstActionComplete, .dayOne, .completed: "post-scan-enter-routine"
    case .buildingPlan: "post-scan-building"
    }
  }

  private func primaryAction() {
    if let freeStep {
      advanceFreeStep(from: freeStep)
      return
    }

    Task {
      switch viewModel.stage {
      case .reveal: await viewModel.showPriorities()
      case .priorities: await viewModel.showGoalSelection()
      case .goalSelection:
        if !isPremium, !didShowFreeUpsell {
          AIscendHaptics.mediumImpact()
          freeStep = .pace
          return
        }
        await viewModel.buildPlan()
      case .planReady:
        await viewModel.approvePlan()
        await viewModel.showFirstAction()
      case .firstAction, .firstActionSetup: await viewModel.completeFirstAction()
      case .firstActionComplete, .dayOne, .completed: await finishIntoRoutine()
      case .buildingPlan: break
      }
    }
  }

  /// Everyone ends on the Skin Labs hand-off, then the routine.
  private func finishIntoRoutine() async {
    if await viewModel.completeOnboarding() == .routine {
      AIscendHaptics.success()
      showsSkinLabsPush = true
    }
  }

  // MARK: - Free upsell steps

  private func advanceFreeStep(from step: FreeUpsellStep) {
    switch step {
    case .pace:
      guard let paceChoice else {
        AIscendHaptics.warning()
        return
      }
      AnalyticsManager.logRaw("routine_builder_pace_selected", parameters: ["pace": paceChoice.rawValue])
      AIscendHaptics.mediumImpact()
      freeStep = .missingOut
    case .missingOut:
      AIscendHaptics.mediumImpact()
      AIScendPaywallAnalytics.track("routine_builder_missing_out_continue", params: [:])
      freeStep = .carousel
    case .carousel:
      break
    }
  }

  /// The paywall opens at the end of the carousel; the plan builds once it closes,
  /// whether or not they upgraded.
  private func finishFreeUpsell() {
    onRequestPremium {
      didShowFreeUpsell = true
      freeStep = nil
      Task { await viewModel.buildPlan() }
    }
  }

  private var pacePage: some View {
    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
      cendiLead("Last one. How fast do you want to see change?", mood: .curious)

      VStack(alignment: .leading, spacing: 4) {
        Text("QUESTION 2 OF 2").aiscendTextStyle(.eyebrow)
        pageTitle("Set your pace")
      }

      ForEach(PaceChoice.allCases) { choice in
        let isSelected = paceChoice == choice
        Button {
          AIscendHaptics.selection()
          paceChoice = choice
        } label: {
          choiceRow(symbol: choice.symbol, title: choice.title, detail: choice.detail, isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("post-scan-pace-\(choice.rawValue)")
      }
    }
    .accessibilityIdentifier("post-scan-pace")
  }

  // MARK: - Missing out (free)

  private var missingOutPage: some View {
    let baseline = viewModel.snapshot?.baselineScore ?? 0
    let potential = max(potentialScore ?? baseline, baseline)
    let gap = Int(potential.rounded()) - Int(baseline.rounded())
    let areaCount = viewModel.snapshot?.priorities.count ?? 0

    return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
      cendiLead(
        gap > 0
          ? "I found \(gap) points of room in your scan. Let’s go get them."
          : "Your scan found more I can help with than free covers.",
        mood: .proud
      )

      pageTitle(gap > 0 ? "Here’s what’s within reach" : "There’s more in your scan")

      DashboardGlassCard(tone: .hero) {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
          gainTrack(now: baseline, target: potential, nowLabel: "You today", targetLabel: "Your potential")
          Text("Estimate from your scan, not a guarantee.")
            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }
      }

      planToggle(areaCount: areaCount)
    }
    .accessibilityIdentifier("post-scan-missing-out")
  }

  /// One honest line per plan, flipped with a two-way toggle instead of a feature table.
  private func planToggle(areaCount: Int) -> some View {
    let freeLine = "Starts you on 1 area, up to \(AIScendPremiumAccessPolicy.freeRoutineTaskLimit) daily habits, overall progress."
    let premiumLine = "Works all \(areaCount > 1 ? "\(areaCount) areas" : "your areas"), a full daily plan, guided jaw training and every score tracked."
    return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
      HStack(spacing: 4) {
        planToggleButton("Free", selected: !showsPremiumPlan) { showsPremiumPlan = false }
        planToggleButton("Premium", selected: showsPremiumPlan) { showsPremiumPlan = true }
      }
      .padding(4)
      .background(Capsule().fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.7)))

      HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
        Image(systemName: showsPremiumPlan ? "crown.fill" : "circle.dashed")
          .font(.system(size: 15, weight: .bold))
          .foregroundStyle(showsPremiumPlan ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)
          .frame(width: 22)
        Text(showsPremiumPlan ? premiumLine : freeLine)
          .font(.system(size: 16, weight: .semibold, design: .rounded))
          .foregroundStyle(showsPremiumPlan ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
          .contentTransition(.opacity)
      }
    }
    .padding(AIscendTheme.Spacing.medium)
    .aiscendPanel(.standard)
    .animation(reduceMotion ? nil : AIscendTheme.Motion.soft, value: showsPremiumPlan)
  }

  private func planToggleButton(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
    Button {
      AIscendHaptics.selection()
      action()
    } label: {
      Text(title)
        .font(.system(size: 14, weight: .heavy, design: .rounded))
        .foregroundStyle(selected ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)
        .frame(maxWidth: .infinity, minHeight: 36)
        .background(Capsule().fill(selected ? AIscendTheme.Colors.accentPrimary : .clear))
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  // MARK: - Shared pieces

  /// Cendi speaks first on every page: one short line, first person.
  private func cendiLead(
    _ line: String,
    mood: AIscendMascot.Mood,
    wavesOnAppear: Bool = false,
    event: CendiEvent? = nil
  ) -> some View {
    HStack(alignment: .center, spacing: 4) {
      CendiView(mood: mood, size: 84, wavesOnAppear: wavesOnAppear, event: event)
        .frame(width: 92, height: 96)
      CendiBubble(text: line, fontSize: 16)
    }
  }

  private func pageTitle(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 30, weight: .heavy, design: .rounded))
      .foregroundStyle(AIscendTheme.Colors.textPrimary)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityAddTraits(.isHeader)
  }

  /// Now → target as two whole numbers with a filled track and the gain in between.
  private func gainTrack(now: Double, target: Double, nowLabel: String, targetLabel: String) -> some View {
    let gain = Int(target.rounded()) - Int(now.rounded())
    return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
      HStack(alignment: .lastTextBaseline) {
        trackValue(nowLabel, now, tint: AIscendTheme.Colors.textPrimary, alignment: .leading)
        Spacer(minLength: AIscendTheme.Spacing.small)
        if gain > 0 {
          Text("+\(gain)")
            .font(.system(size: 17, weight: .black, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.success)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(AIscendTheme.Colors.success.opacity(0.14), in: Capsule())
        }
        Spacer(minLength: AIscendTheme.Spacing.small)
        trackValue(targetLabel, target, tint: AIscendTheme.Colors.success, alignment: .trailing)
      }

      GeometryReader { geometry in
        let width = geometry.size.width
        let nowX = width * min(max(now / 100, 0), 1)
        let targetX = width * min(max(target / 100, 0), 1)
        ZStack(alignment: .leading) {
          Capsule().fill(AIscendTheme.Colors.surfaceHighlight)
          Capsule()
            .fill(AIscendTheme.Colors.success.opacity(0.45))
            .frame(width: targetX)
          Capsule()
            .fill(LinearGradient(
              colors: [AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentGlow],
              startPoint: .leading, endPoint: .trailing))
            .frame(width: nowX)
        }
      }
      .frame(height: 10)
      .accessibilityHidden(true)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(nowLabel) \(scoreText(now)), \(targetLabel) \(scoreText(target))")
  }

  private func trackValue(_ label: String, _ value: Double, tint: Color, alignment: HorizontalAlignment) -> some View {
    VStack(alignment: alignment, spacing: 2) {
      Text(label.uppercased())
        .aiscendTextStyle(.eyebrow)
        .lineLimit(1)
        .fixedSize()
      Text(scoreText(value))
        .font(.system(size: 34, weight: .black, design: .rounded))
        .foregroundStyle(tint)
        .monospacedDigit()
        .lineLimit(1)
        .fixedSize()
    }
  }

  /// Whole numbers everywhere: "60", never "60.0".
  private func scoreText(_ score: Double) -> String {
    "\(Int(score.rounded()))"
  }

  /// Signed change; keeps one decimal only when the whole number would read as zero.
  private func deltaText(_ delta: Double) -> String {
    let sign = delta >= 0 ? "+" : "−"
    let magnitude = abs(delta)
    return magnitude > 0 && magnitude < 0.5
      ? "\(sign)\(String(format: "%.1f", magnitude))"
      : "\(sign)\(Int(magnitude.rounded()))"
  }

  private func countWord(_ count: Int) -> String {
    let words = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]
    return words.indices.contains(count) ? words[count] : "\(count)"
  }

  private func choiceRow(symbol: String, title: String, detail: String, isSelected: Bool, badge: String? = nil) -> some View {
    HStack(spacing: AIscendTheme.Spacing.medium) {
      Image(systemName: symbol)
        .font(.system(size: 19, weight: .semibold))
        .foregroundStyle(isSelected ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textSecondary)
        .frame(width: 30)
      VStack(alignment: .leading, spacing: 4) {
        if let badge {
          Text(badge)
            .font(.system(size: 10, weight: .heavy, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.success)
        }
        Text(title)
          .aiscendTextStyle(.cardTitle)
          .fixedSize(horizontal: false, vertical: true)
        Text(detail)
          .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 0)
      Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
        .foregroundStyle(isSelected ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted)
    }
    .padding(AIscendTheme.Spacing.medium)
    .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large).fill(AIscendTheme.Colors.surfaceGlass))
    .overlay(
      RoundedRectangle(cornerRadius: AIscendTheme.Radius.large).stroke(
        isSelected ? AIscendTheme.Colors.accentGlow.opacity(0.72) : AIscendTheme.Colors.borderSubtle,
        lineWidth: 1))
  }

  private func goalCard(_ goal: AscensionGoalKind) -> some View {
    let isSelected = viewModel.selectedGoalID == goal.rawValue
    let isRecommended = viewModel.snapshot?.recommendedGoalID == goal.rawValue
    return Button {
      viewModel.chooseGoal(goal)
    } label: {
      choiceRow(
        symbol: goal.symbol,
        title: goal.title,
        detail: goal.detail,
        isSelected: isSelected,
        badge: isRecommended ? "CENDI’S PICK FOR YOU" : nil
      )
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("post-scan-goal-\(goal.rawValue)")
  }

  private func taskRow(_ task: AscensionRoutineTask, index: Int, showsCheck: Bool) -> some View {
    HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
      ZStack {
        Circle()
          .fill(showsCheck ? AIscendTheme.Colors.success.opacity(0.22) : AIscendTheme.Colors.surfaceHighlight)
          .frame(width: 36, height: 36)
        if showsCheck {
          Image(systemName: "checkmark")
            .font(.system(size: 14, weight: .heavy))
            .foregroundStyle(AIscendTheme.Colors.success)
            .transition(.scale(scale: 0.2).combined(with: .opacity))
        } else {
          Text("\(index)")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(AIscendTheme.Colors.textSecondary)
        }
      }
      VStack(alignment: .leading, spacing: 4) {
        Text(task.title)
          .aiscendTextStyle(.cardTitle)
          .strikethrough(showsCheck, color: AIscendTheme.Colors.textMuted)
          .fixedSize(horizontal: false, vertical: true)
        Text(task.shortDescription)
          .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
        if task.estimatedDuration > 0, !task.isCompleted {
          Label("\(task.estimatedDuration) min", systemImage: "clock")
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.accentGlow)
            .lineLimit(1)
            .fixedSize()
            .padding(.top, 2)
        }
      }
      Spacer(minLength: 0)
    }
    .accessibilityElement(children: .combine)
  }

  private func buildLine(_ title: String, complete: Bool) -> some View {
    HStack(spacing: AIscendTheme.Spacing.small) {
      Image(systemName: complete ? "checkmark.circle.fill" : "ellipsis.circle")
        .foregroundStyle(complete ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentGlow)
      Text(title).aiscendTextStyle(.body)
    }
  }

  private var loadingState: some View {
    VStack(spacing: AIscendTheme.Spacing.large) {
      AIscendSkeletonLine(width: 144, height: 12)
      AIscendSkeletonBlock(cornerRadius: 79).frame(width: 158, height: 158)
      AIscendSkeletonCard {
        VStack(spacing: AIscendTheme.Spacing.medium) {
          AIscendSkeletonLine(width: 210, height: 22)
          AIscendSkeletonLine(height: 13)
          AIscendSkeletonLine(width: 180, height: 13)
        }
      }
    }
    .padding(AIscendTheme.Spacing.screenInset)
    .accessibilityLabel("Loading your Ascension Plan")
  }
}

private extension AscensionPriorityCategory {
  /// How Cendi names the area in a sentence.
  var shortName: String {
    switch self {
    case .skin: "Your skin"
    case .overallAppearance: "Your overall look"
    case .facialHarmony: "Your facial balance"
    case .eyePresentation: "Your eye area"
    case .lowerThird: "Your jaw and lower face"
    case .sideProfile: "Your side profile"
    case .healthPresentation: "Your healthy glow"
    }
  }

  /// The visible change the habits aim for. Presentation, never medical outcomes.
  var gainLine: String {
    switch self {
    case .skin: "Clearer, more even-looking skin in photos"
    case .overallAppearance: "A sharper, more put-together first impression"
    case .facialHarmony: "A face that reads more balanced"
    case .eyePresentation: "Brighter, more awake-looking eyes"
    case .lowerThird: "A cleaner jaw and neck line in photos"
    case .sideProfile: "A cleaner, more confident side profile"
    case .healthPresentation: "A fresher, healthier-looking face"
    }
  }
}

#if DEBUG
/// `--post-scan-plan-preview`: this flow on the free preview scan with a throwaway local user, for screenshots.
struct PostScanAscensionPreviewRoot: View {
  @State private var userID = "post-scan-preview-\(UUID().uuidString)"

  var body: some View {
    PostScanAscensionFlowView(
      result: .previewFree,
      userID: userID,
      repository: AscensionPlanRepository(defaults: UserDefaults(suiteName: "post-scan-preview") ?? .standard),
      onViewReport: {},
      onEnterRoutine: {}
    )
  }
}
#endif
