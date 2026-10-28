//
//  PostScanAscensionFlowView.swift
//  AIscend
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
      case .relaxed: "No rush — slow and steady"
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
          .padding(.top, AIscendTheme.Spacing.medium)
          .padding(.bottom, 132)
      }
      .mask(
        VStack(spacing: 0) {
          LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 18)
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
    case .firstAction:
      firstActionPage
    case .firstActionSetup:
      firstActionSetupPage
    case .firstActionComplete:
      firstActionCompletePage
    case .dayOne, .completed:
      dayOnePage
    }
  }

  private var revealPage: some View {
    VStack(spacing: AIscendTheme.Spacing.large) {
      Spacer(minLength: AIscendTheme.Spacing.medium)
      AIscendBadge(
        title: viewModel.scanUpdateProposal == nil ? "YOUR ASCENSION BASELINE" : "YOUR PROGRESS",
        symbol: viewModel.scanUpdateProposal == nil ? "scope" : "chart.line.uptrend.xyaxis",
        style: .accent
      )

      if let comparison = viewModel.scanUpdateProposal?.comparison {
        progressComparisonSummary(comparison)
      }

      DashboardGlassCard(tone: .hero) {
        VStack(spacing: AIscendTheme.Spacing.large) {
          ZStack {
            Circle()
              .fill(AIscendTheme.Colors.accentPrimary.opacity(0.16))
              .frame(width: 158, height: 158)
            Circle()
              .stroke(AIscendTheme.Colors.accentGlow.opacity(0.30), lineWidth: 1)
              .frame(width: 140, height: 140)
            VStack(spacing: 2) {
              Text(scoreText(viewModel.snapshot?.baselineScore ?? 0))
                .font(.system(size: 52, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .monospacedDigit()
              Text("AIscend Score")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            }
          }
          .scaleEffect(revealAppeared || reduceMotion ? 1 : 0.92)
          .opacity(revealAppeared ? 1 : 0)

          baselineHighlight(
            label: "Top opportunity",
            value: viewModel.snapshot?.priorities.first?.title ?? "Focused consistency",
            symbol: viewModel.snapshot?.priorities.first?.category.symbol ?? "arrow.up.right"
          )
          baselineHighlight(
            label: "Strongest area",
            value: viewModel.snapshot?.strongestAreaTitle ?? "Baseline complete",
            symbol: "checkmark.seal.fill"
          )

          Text("\(viewModel.snapshot?.priorities.count ?? 0) priority areas identified")
            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
        }
      }
    }
    .onAppear {
      guard !revealAppeared else { return }
      if reduceMotion {
        revealAppeared = true
      } else {
        withAnimation(.spring(response: 0.62, dampingFraction: 0.86).delay(0.12)) {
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
          }
          Spacer()
          if let delta = comparison.overallDelta {
            Text("\(delta >= 0 ? "+" : "")\(scoreText(delta))")
              .aiscendTextStyle(
                .metricCompact,
                color: delta >= 0 ? AIscendTheme.Colors.success : AIscendTheme.Colors.warning
              )
              .monospacedDigit()
          }
        }

        ForEach(comparison.metricDeltas.filter { $0.delta != nil }.prefix(3)) { metric in
          HStack {
            Text(metric.title).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            Spacer()
            Text("\((metric.delta ?? 0) >= 0 ? "+" : "")\(scoreText(metric.delta ?? 0))")
              .aiscendTextStyle(
                .caption,
                color: (metric.delta ?? 0) >= 0 ? AIscendTheme.Colors.success : AIscendTheme.Colors.warning
              )
              .monospacedDigit()
          }
        }

        Text("Your updated priorities and routine will be reviewed next—this scan does not end at the report.")
          .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
      }
    }
  }

  private var prioritiesPage: some View {
    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
      pageHeader(
        eyebrow: "WHAT TO IMPROVE",
        title: "Your highest-value priorities",
        subtitle: "Ranked from your scan by visible opportunity, actionability, and effort."
      )

      let priorities = viewModel.snapshot?.priorities ?? []
      ForEach(Array(priorities.prefix(3).enumerated()), id: \.element.id) {
        index, priority in
        priorityCard(priority, rank: index + 1)
      }

      if priorities.count > 3 {
        Text("+\(priorities.count - 3) more areas are added to your plan over time.")
          .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
          .frame(maxWidth: .infinity, alignment: .center)
      }
    }
    .accessibilityIdentifier("post-scan-priorities")
  }

  private var goalPage: some View {
    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
      pageHeader(
        eyebrow: isPremium ? "CHOOSE YOUR GOAL" : "QUESTION 1 OF 2",
        title: "What matters most right now?",
        subtitle: "One choice is enough. AIscend will introduce the rest progressively."
      )

      ForEach(AscensionGoalKind.allCases) { goal in
        goalCard(goal)
      }
    }
    .accessibilityIdentifier("post-scan-goal-selection")
  }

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

      Text("Building your first plan")
        .aiscendTextStyle(.sectionTitle)
      Text("Ranking the scan, matching your goal, and keeping Day 1 manageable.")
        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
        .multilineTextAlignment(.center)

      VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
        buildLine("Baseline connected", complete: true)
        buildLine("Priorities ranked", complete: true)
        buildLine("Creating three core actions", complete: false)
      }
      .padding(AIscendTheme.Spacing.large)
      .aiscendPanel(.standard)
    }
    .accessibilityIdentifier("post-scan-building-plan")
  }

  private var planPage: some View {
    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
      pageHeader(
        eyebrow: "TODAY",
        title: "Your first plan is ready",
        subtitle: "Three core actions. No overloaded checklist."
      )

      DashboardGlassCard(tone: .hero) {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
          ForEach(Array((viewModel.snapshot?.tasks ?? []).enumerated()), id: \.element.id) {
            index, task in
            taskRow(task, index: index + 1)
            if index < (viewModel.snapshot?.tasks.count ?? 0) - 1 {
              Divider().overlay(AIscendTheme.Colors.divider)
            }
          }
        }
      }

      Text("Applying adds these to your routine. Anything you already do stays in place.")
        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
    }
    .accessibilityIdentifier("post-scan-plan-ready")
  }

  private var firstActionPage: some View {
    VStack(spacing: AIscendTheme.Spacing.large) {
      Spacer(minLength: AIscendTheme.Spacing.xLarge)
      AIscendBadge(title: "FIRST ASCENSION ACTION", symbol: "bolt.fill", style: .accent)
      DashboardGlassCard(tone: .hero) {
        VStack(spacing: AIscendTheme.Spacing.medium) {
          AIscendIconOrb(symbol: "sun.max.fill", accent: .dawn, size: 68)
          Text(viewModel.firstPendingTask?.title ?? "Set your morning routine")
            .aiscendTextStyle(.sectionTitle)
            .multilineTextAlignment(.center)
          Text(
            viewModel.firstPendingTask?.shortDescription ?? "Choose a repeatable morning window."
          )
          .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
          .multilineTextAlignment(.center)
          AIscendBadge(title: "~30 seconds", symbol: "clock.fill", style: .neutral)
        }
        .frame(maxWidth: .infinity)
      }
    }
    .accessibilityIdentifier("post-scan-first-action")
  }

  private var firstActionSetupPage: some View {
    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
      pageHeader(
        eyebrow: "SET YOUR ROUTINE",
        title: "When should morning feel automatic?",
        subtitle: "Pick one broad window. You can refine it later."
      )

      VStack(spacing: AIscendTheme.Spacing.small) {
        ForEach([AscensionPreferredTimeWindow.earlyMorning, .morning, .lateMorning]) { window in
          Button {
            Task { await viewModel.chooseTimeWindow(window) }
          } label: {
            HStack(spacing: AIscendTheme.Spacing.medium) {
              Image(systemName: "sunrise.fill")
                .foregroundStyle(AIscendTheme.Colors.accentAmber)
              VStack(alignment: .leading, spacing: 3) {
                Text(window.title).aiscendTextStyle(.cardTitle)
                Text(window.detail).aiscendTextStyle(
                  .caption, color: AIscendTheme.Colors.textSecondary)
              }
              Spacer()
              Image(systemName: selectedTimeWindow == window ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(
                  selectedTimeWindow == window
                    ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted)
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(
              RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).fill(
                AIscendTheme.Colors.surfaceGlass)
            )
            .overlay(
              RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).stroke(
                selectedTimeWindow == window
                  ? AIscendTheme.Colors.accentGlow.opacity(0.7) : AIscendTheme.Colors.borderSubtle,
                lineWidth: 1))
          }
          .buttonStyle(.plain)
        }
      }
    }
    .accessibilityIdentifier("post-scan-first-action-setup")
  }

  private var firstActionCompletePage: some View {
    VStack(spacing: AIscendTheme.Spacing.large) {
      Spacer(minLength: 70)
      ZStack {
        Circle().fill(AIscendTheme.Colors.success.opacity(0.16)).frame(width: 124, height: 124)
        Circle().stroke(AIscendTheme.Colors.success.opacity(0.44), lineWidth: 1).frame(
          width: 104, height: 104)
        Image(systemName: "checkmark")
          .font(.system(size: 42, weight: .bold))
          .foregroundStyle(AIscendTheme.Colors.success)
      }
      Text("FIRST ACTION COMPLETE")
        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.success)
      Text("Your Ascension has started")
        .aiscendTextStyle(.screenTitle)
        .multilineTextAlignment(.center)
      Text(
        "Day 1 is active. Tomorrow, AIscend will introduce your scan priorities without overwhelming the routine."
      )
      .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
      .multilineTextAlignment(.center)
    }
    .accessibilityIdentifier("post-scan-first-action-complete")
  }

  private var dayOnePage: some View {
    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
      pageHeader(
        eyebrow: "DAY 1",
        title: "Your Ascension Plan is active",
        subtitle: "Here’s today. Your Day 7 check-in measures the change."
      )

      DashboardGlassCard(tone: .hero) {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
          HStack {
            Text("Today's progress").aiscendTextStyle(.cardTitle)
            Spacer()
            Text(
              "\(viewModel.snapshot?.completedTaskCount ?? 0) / \(viewModel.snapshot?.tasks.count ?? 0)"
            )
            .aiscendTextStyle(.metricCompact, color: AIscendTheme.Colors.success)
            .monospacedDigit()
          }
          SwiftUI.ProgressView(value: todayProgress)
            .tint(AIscendTheme.Colors.success)
        }
      }

      if let next = viewModel.snapshot?.pendingTasks.first {
        DashboardGlassCard(tone: .standard) {
          VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("NEXT TASK").aiscendTextStyle(.eyebrow)
            Text(next.title).aiscendTextStyle(.sectionTitle)
            Text(next.shortDescription).aiscendTextStyle(
              .body, color: AIscendTheme.Colors.textSecondary)
          }
        }
      }
    }
    .accessibilityIdentifier("post-scan-day-one")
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
    case .reveal: "Build My Plan"
    case .priorities: "Choose My Goal"
    case .goalSelection: "Build My Plan"
    case .planReady: "Apply my routine"
    case .firstAction: "Start"
    case .firstActionSetup: "Set Routine"
    case .firstActionComplete: "Continue"
    case .dayOne, .completed: "Start Next Task"
    case .buildingPlan: "Building Plan"
    }
  }

  private var primarySymbol: String {
    switch viewModel.stage {
    case .firstActionSetup: "checkmark"
    case .dayOne, .completed: "play.fill"
    default: "sparkles"
    }
  }

  private var primaryAccessibilityIdentifier: String {
    switch viewModel.stage {
    case .reveal: "post-scan-build-plan"
    case .priorities: "post-scan-choose-goal"
    case .goalSelection: "post-scan-generate-plan"
    case .planReady: "post-scan-start-first-action"
    case .firstAction: "post-scan-first-action-start"
    case .firstActionSetup: "post-scan-first-action-complete"
    case .firstActionComplete: "post-scan-show-day-one"
    case .dayOne, .completed: "post-scan-enter-routine"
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
      case .firstAction: await viewModel.startFirstAction()
      case .firstActionSetup: await viewModel.completeFirstAction()
      case .firstActionComplete: await viewModel.showDayOne()
      case .dayOne, .completed:
        if await viewModel.completeOnboarding() == .routine {
          AIscendHaptics.success()
          showsSkinLabsPush = true
        }
      case .buildingPlan: break
      }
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
      pageHeader(
        eyebrow: "QUESTION 2 OF 2",
        title: "How fast do you want to see change?",
        subtitle: "This sets how hard your routine pushes."
      )

      ForEach(PaceChoice.allCases) { choice in
        let isSelected = paceChoice == choice
        Button {
          AIscendHaptics.selection()
          paceChoice = choice
        } label: {
          HStack(spacing: AIscendTheme.Spacing.medium) {
            Image(systemName: choice.symbol)
              .font(.system(size: 19, weight: .semibold))
              .foregroundStyle(isSelected ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textSecondary)
              .frame(width: 30)
            VStack(alignment: .leading, spacing: 4) {
              Text(choice.title).aiscendTextStyle(.cardTitle)
              Text(choice.detail).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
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
        .buttonStyle(.plain)
        .accessibilityIdentifier("post-scan-pace-\(choice.rawValue)")
      }
    }
    .accessibilityIdentifier("post-scan-pace")
  }

  private var missingOutPage: some View {
    let baseline = viewModel.snapshot?.baselineScore ?? 0
    let potential = max(potentialScore ?? baseline, baseline)
    let gap = max(potential - baseline, 0)
    let priorityCount = viewModel.snapshot?.priorities.count ?? 0

    return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
      HStack(alignment: .center, spacing: 4) {
        CendiView(mood: .curious, size: 92)
          .frame(width: 100, height: 104)
        CendiBubble(
          text: priorityCount > 1
            ? "Your scan found \(priorityCount) areas I can help with. Free only covers one."
            : "Your scan found more I can help with than the free plan covers.",
          fontSize: 15
        )
      }

      pageHeader(
        eyebrow: "BEFORE WE BUILD",
        title: "You’re missing out on improvement",
        subtitle: "The free plan only covers a few basics."
      )

      DashboardGlassCard(tone: .hero) {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
          scoreColumn(label: "Now", value: baseline, tint: AIscendTheme.Colors.textPrimary)
          Image(systemName: "arrow.right")
            .font(.system(size: 16, weight: .black))
            .foregroundStyle(AIscendTheme.Colors.accentGlow)
          scoreColumn(label: "Potential", value: potential, tint: AIscendTheme.Colors.accentGlow)
            .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.6), radius: 14)
          Spacer(minLength: 0)
          if gap > 0 {
            Text("+\(scoreText(gap))")
              .font(.system(size: 17, weight: .black, design: .rounded))
              .foregroundStyle(AIscendTheme.Colors.success)
              .lineLimit(1)
              .fixedSize()
              .padding(.horizontal, 10)
              .padding(.vertical, 6)
              .background(AIscendTheme.Colors.success.opacity(0.14), in: Capsule())
          }
        }
      }

      VStack(spacing: 0) {
        HStack(spacing: AIscendTheme.Spacing.small) {
          Text("What you get")
            .frame(maxWidth: .infinity, alignment: .leading)
          Text("Free")
            .frame(width: 74, alignment: .trailing)
          Text("Premium")
            .foregroundStyle(AIscendTheme.Colors.accentGlow)
            .frame(width: 86, alignment: .trailing)
        }
        .font(.system(size: 11, weight: .black, design: .rounded))
        .textCase(.uppercase)
        .tracking(0.9)
        .foregroundStyle(AIscendTheme.Colors.textMuted)
        .padding(.bottom, AIscendTheme.Spacing.small)

        comparisonRow(title: "Routine tasks", free: "Up to \(AIScendPremiumAccessPolicy.freeRoutineTaskLimit)", premium: "Full plan")
        comparisonRow(title: "Weak areas targeted", free: "1", premium: priorityCount > 0 ? "All \(priorityCount)" : "All")
        comparisonRow(title: "Jaw & mewing training", free: "—", premium: "Guided")
        comparisonRow(title: "Skin Labs routine", free: "Starter", premium: "Matched")
        comparisonRow(title: "Progress tracking", free: "Overall", premium: "Every feature")
      }
      .padding(AIscendTheme.Spacing.medium)
      .aiscendPanel(.standard)
    }
    .accessibilityIdentifier("post-scan-missing-out")
  }

  private func scoreColumn(label: String, value: Double, tint: Color) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(label.uppercased())
        .aiscendTextStyle(.eyebrow)
        .lineLimit(1)
        .fixedSize()
      Text(scoreText(value))
        .font(.system(size: 32, weight: .black, design: .rounded))
        .foregroundStyle(tint)
        .monospacedDigit()
        .lineLimit(1)
        .fixedSize()
    }
  }

  private func comparisonRow(title: String, free: String, premium: String) -> some View {
    HStack(spacing: AIscendTheme.Spacing.small) {
      Text(title)
        .aiscendTextStyle(.body)
        .lineLimit(2)
        .frame(maxWidth: .infinity, alignment: .leading)
      Text(free)
        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(width: 74, alignment: .trailing)
      HStack(spacing: 4) {
        Image(systemName: "checkmark.circle.fill")
          .font(.system(size: 11, weight: .bold))
        Text(premium)
          .lineLimit(1)
          .minimumScaleFactor(0.75)
      }
      .font(.system(size: 13, weight: .heavy, design: .rounded))
      .foregroundStyle(AIscendTheme.Colors.accentGlow)
      .frame(width: 86, alignment: .trailing)
    }
    .padding(.vertical, 10)
    .overlay(alignment: .top) {
      Rectangle().fill(AIscendTheme.Colors.divider).frame(height: 1)
    }
  }

  private var selectedTimeWindow: AscensionPreferredTimeWindow {
    viewModel.firstPendingTask?.preferredTimeWindow ?? .morning
  }

  private var todayProgress: Double {
    let total = max(viewModel.snapshot?.tasks.count ?? 0, 1)
    return Double(viewModel.snapshot?.completedTaskCount ?? 0) / Double(total)
  }

  private func scoreText(_ score: Double) -> String {
    String(format: "%.1f", score)
  }

  private func pageHeader(eyebrow: String, title: String, subtitle: String) -> some View {
    AIscendSectionHeader(eyebrow: eyebrow, title: title, subtitle: subtitle, prominence: .hero)
  }

  private func baselineHighlight(label: String, value: String, symbol: String) -> some View {
    HStack(spacing: AIscendTheme.Spacing.medium) {
      Image(systemName: symbol)
        .foregroundStyle(AIscendTheme.Colors.accentGlow)
        .frame(width: 28)
      VStack(alignment: .leading, spacing: 2) {
        Text(label).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        Text(value).aiscendTextStyle(.cardTitle)
      }
      Spacer(minLength: 0)
    }
    .padding(AIscendTheme.Spacing.medium)
    .background(
      RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).fill(
        AIscendTheme.Colors.surfaceHighlight.opacity(0.65)))
  }

  private func priorityCard(_ priority: ImprovementPriority, rank: Int) -> some View {
    DashboardGlassCard(tone: rank == 1 ? .hero : .subtle) {
      VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
        HStack(spacing: AIscendTheme.Spacing.medium) {
          ZStack {
            Circle().fill(AIscendTheme.Colors.accentPrimary.opacity(0.18)).frame(
              width: 48, height: 48)
            Image(systemName: priority.category.symbol).foregroundStyle(
              AIscendTheme.Colors.accentGlow)
          }
          VStack(alignment: .leading, spacing: 2) {
            Text("PRIORITY \(rank)").aiscendTextStyle(.eyebrow)
            Text(priority.title).aiscendTextStyle(.cardTitle)
          }
          Spacer()
          Text("\(Int(priority.currentScore.rounded()))")
            .aiscendTextStyle(.metricCompact)
            .monospacedDigit()
        }
        if rank == 1 {
          Text(priority.reason)
            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
          HStack(spacing: AIscendTheme.Spacing.xSmall) {
            AIscendBadge(
              title: priority.estimatedDifficulty.title, symbol: "gauge.with.dots.needle.33percent",
              style: .neutral)
            AIscendBadge(title: priority.estimatedTimeframe, symbol: "calendar", style: .subtle)
          }
        }
      }
    }
  }

  private func goalCard(_ goal: AscensionGoalKind) -> some View {
    let isSelected = viewModel.selectedGoalID == goal.rawValue
    let isRecommended = viewModel.snapshot?.recommendedGoalID == goal.rawValue
    return Button {
      viewModel.chooseGoal(goal)
    } label: {
      HStack(spacing: AIscendTheme.Spacing.medium) {
        Image(systemName: goal.symbol)
          .font(.system(size: 19, weight: .semibold))
          .foregroundStyle(
            isSelected ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textSecondary
          )
          .frame(width: 30)
        VStack(alignment: .leading, spacing: 4) {
          HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Text(goal.title).aiscendTextStyle(.cardTitle)
            if isRecommended {
              Text("RECOMMENDED")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.success)
            }
          }
          Text(goal.detail).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
        }
        Spacer(minLength: 0)
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
          .foregroundStyle(isSelected ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted)
      }
      .padding(AIscendTheme.Spacing.medium)
      .background(
        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large).fill(
          AIscendTheme.Colors.surfaceGlass)
      )
      .overlay(
        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large).stroke(
          isSelected
            ? AIscendTheme.Colors.accentGlow.opacity(0.72) : AIscendTheme.Colors.borderSubtle,
          lineWidth: 1))
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("post-scan-goal-\(goal.rawValue)")
  }

  private func taskRow(_ task: AscensionRoutineTask, index: Int) -> some View {
    HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
      ZStack {
        Circle().fill(
          task.isCompleted
            ? AIscendTheme.Colors.success.opacity(0.18) : AIscendTheme.Colors.surfaceHighlight
        ).frame(width: 36, height: 36)
        if task.isCompleted {
          Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(
            AIscendTheme.Colors.success)
        } else {
          Text("\(index)").font(.system(size: 13, weight: .bold)).foregroundStyle(
            AIscendTheme.Colors.textSecondary)
        }
      }
      VStack(alignment: .leading, spacing: 4) {
        Text(task.title).aiscendTextStyle(.cardTitle)
        Text(task.shortDescription).aiscendTextStyle(
          .caption, color: AIscendTheme.Colors.textSecondary)
      }
      Spacer(minLength: 0)
      if task.estimatedDuration > 0 {
        Text("\(task.estimatedDuration)m").aiscendTextStyle(
          .caption, color: AIscendTheme.Colors.textMuted)
      }
    }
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
