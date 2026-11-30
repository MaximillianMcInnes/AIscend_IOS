//
//  PostScanAscensionFlowView.swift
//  AIscend
//
//  "Build your plan": Cendi walks the user from their starting line to what's within
//  reach to their first steps, then hands over to the skin bridge. Three calm pages.
//

import SwiftUI

struct PostScanAscensionFlowView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @StateObject private var viewModel: PostScanAscensionViewModel
  @State private var revealAppeared = false
  /// Everyone finishes on the Skin Labs hand-off before entering the routine.
  @State private var showsSkinLabsPush = false
  /// Within-reach page (free): which column of the light Free/Premium toggle is showing.
  @State private var showsPremiumPlan = true
  /// Plan page: steps appear one at a time in place of the old loader page.
  @State private var shownStepCount = 0
  @State private var planCheer: CendiEvent?

  let isPremium: Bool
  let potentialScore: Double?
  let onViewReport: () -> Void
  /// Opens the paywall; the closure passed in runs once it closes.
  let onRequestPremium: (@escaping () -> Void) -> Void
  let onOpenSkinLabs: (() -> Void)?
  let onEnterRoutine: () -> Void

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
      } else {
        mainContent
          .transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : 0.985)))
      }
    }
    .background(AIscendTheme.Colors.appBackground.ignoresSafeArea())
    .task { await viewModel.load() }
    .animation(reduceMotion ? nil : AIscendTheme.Motion.soft, value: viewModel.stage)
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
    switch viewModel.stage {
    case .reveal:
      revealPage
    // Older saved stages (goal, loader, first win, day one) land on their replacements.
    case .priorities, .goalSelection:
      withinReachPage
    case .buildingPlan, .planReady, .firstAction, .firstActionSetup, .firstActionComplete, .dayOne, .completed:
      planPage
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

  // MARK: - 2. What's within reach

  private var withinReachPage: some View {
    let baseline = viewModel.snapshot?.baselineScore ?? 0
    let potential = max(potentialScore ?? baseline, baseline)
    let gap = Int(potential.rounded()) - Int(baseline.rounded())
    let top = viewModel.snapshot?.priorities.first
    let startLine = top.map { " \($0.category.shortName) is where we start." } ?? ""

    return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
      cendiLead(
        gap > 0
          ? "I found \(gap) points of room in your scan.\(startLine)"
          : "Your scan shows where to start.\(startLine)",
        mood: .proud
      )

      pageTitle(gap > 0 ? "Here’s what’s within reach" : "Here’s where you start")

      DashboardGlassCard(tone: .hero) {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
          if gap > 0 {
            gainTrack(now: baseline, target: potential, nowLabel: "You today", targetLabel: "Your potential")
          } else if let top {
            gainTrack(now: top.currentScore, target: max(top.targetScore, top.currentScore), nowLabel: "Now", targetLabel: "Target")
          }
          if let top {
            Label(top.category.gainLine, systemImage: top.category.symbol)
              .font(.system(size: 16, weight: .bold, design: .rounded))
              .foregroundStyle(AIscendTheme.Colors.textPrimary)
              .fixedSize(horizontal: false, vertical: true)
          }
          Text("Estimate from your scan, not a guarantee.")
            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }
      }

      if !isPremium {
        planToggle(areaCount: viewModel.snapshot?.priorities.count ?? 0)
      }
    }
    .accessibilityIdentifier("post-scan-within-reach")
  }

  // MARK: - 3. Your first steps

  /// The habits only: the baseline scan isn't a step, so no "one done" counting.
  private var planSteps: [AscensionRoutineTask] {
    (viewModel.snapshot?.tasks ?? []).filter { $0.category != .baseline }
  }

  private var planPage: some View {
    let steps = planSteps
    let minutes = steps.filter { $0.frequency == .daily }.reduce(0) { $0 + $1.estimatedDuration }
    let isReady = !steps.isEmpty && shownStepCount >= steps.count

    return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
      cendiLead(
        isReady
          ? "Small and daily beats big and rare\(minutes > 0 ? ". About \(minutes) min a day" : ""). I’ll remind you."
          : "Picking steps that match your scan…",
        mood: isReady ? .proud : .thinking,
        event: planCheer
      )

      pageTitle("Your first steps")

      DashboardGlassCard(tone: .hero) {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
          ForEach(Array(steps.enumerated()), id: \.element.id) { index, task in
            taskRow(task, index: index + 1, showsCheck: false)
              .opacity(index < shownStepCount ? 1 : 0)
              .offset(y: index < shownStepCount || reduceMotion ? 0 : 10)
            if index < steps.count - 1 {
              Divider().overlay(AIscendTheme.Colors.divider)
                .opacity(index < shownStepCount ? 1 : 0)
            }
          }
        }
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
      }

      Text("They go into your Routine tab. Anything you already do stays in place.")
        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        .fixedSize(horizontal: false, vertical: true)
        .opacity(isReady ? 1 : 0)
    }
    .task(id: steps.count) {
      guard !steps.isEmpty, shownStepCount < steps.count else { return }
      for next in (shownStepCount + 1)...steps.count {
        if !reduceMotion {
          try? await Task.sleep(nanoseconds: 420_000_000)
          guard !Task.isCancelled else { return }
        }
        withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.82)) {
          shownStepCount = next
        }
        AIscendHaptics.selection()
      }
      AIscendHaptics.success()
      planCheer = CendiEvent(.smallSuccess, id: "post-scan-plan-cheer")
    }
    .accessibilityIdentifier("post-scan-plan-ready")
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
        .disabled(viewModel.isSaving || isPlanRevealing)
        .opacity(isPlanRevealing ? 0.45 : 1)
        .accessibilityIdentifier(primaryAccessibilityIdentifier)

        if !isPremium, viewModel.stage == .priorities || viewModel.stage == .goalSelection {
          Button("See the full plan with Premium") {
            AIScendPaywallAnalytics.track("routine_builder_full_plan_tapped", params: [:])
            onRequestPremium {}
          }
          .font(.system(size: 14, weight: .semibold, design: .rounded))
          .foregroundStyle(AIscendTheme.Colors.textSecondary)
          .frame(minHeight: 40)
          .buttonStyle(.plain)
          .accessibilityIdentifier("post-scan-see-premium")
        }
      }
      .padding(.horizontal, AIscendTheme.Spacing.screenInset)
      .padding(.top, AIscendTheme.Spacing.small)
      .padding(.bottom, AIscendTheme.Spacing.small)
      .background(AIscendTheme.Colors.appBackground.opacity(0.96).ignoresSafeArea(edges: .bottom))
    }
  }

  /// The plan page holds its button until every step has landed.
  private var isPlanRevealing: Bool {
    viewModel.stage == .planReady && shownStepCount < planSteps.count
  }

  private var primaryTitle: String {
    switch viewModel.stage {
    case .reveal: "Show me what’s within reach"
    case .priorities, .goalSelection: "Build my plan"
    case .buildingPlan: "Building plan"
    case .planReady: "Add to my routine"
    case .firstAction, .firstActionSetup, .firstActionComplete, .dayOne, .completed: "Continue"
    }
  }

  private var primarySymbol: String {
    viewModel.stage == .planReady ? "checkmark" : "sparkles"
  }

  private var primaryAccessibilityIdentifier: String {
    switch viewModel.stage {
    case .reveal: "post-scan-build-plan"
    case .priorities, .goalSelection: "post-scan-generate-plan"
    case .buildingPlan: "post-scan-building"
    case .planReady: "post-scan-add-to-routine"
    case .firstAction, .firstActionSetup, .firstActionComplete, .dayOne, .completed: "post-scan-enter-routine"
    }
  }

  private func primaryAction() {
    Task {
      switch viewModel.stage {
      case .reveal: await viewModel.showPriorities()
      case .priorities, .goalSelection: await viewModel.buildPlan()
      case .planReady:
        await viewModel.approvePlan()
        await finishIntoRoutine()
      case .firstAction, .firstActionSetup, .firstActionComplete, .dayOne, .completed: await finishIntoRoutine()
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
