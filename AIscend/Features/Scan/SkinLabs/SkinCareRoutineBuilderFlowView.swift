//
//  SkinCareRoutineBuilderFlowView.swift
//  AIscend
//

import SwiftUI

private enum SkinCareRoutineBuilderPhase: Equatable {
    case preferences
    case building
    case result
    case failed
}

private enum SkinCareRoutineSaveState: Equatable {
    case idle
    case saving
    case saved
    case unavailable
    case failed(String)
}

struct SkinCareRoutineBuilderFlowView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL

    let scan: SavedSkinScan?
    let userID: String?
    let onContinue: () -> Void
    let onDismiss: () -> Void

    private let persistence: any BuiltSkinCareRoutinePersisting

    @State private var depth: SkinCareRoutineDepth = .balanced
    @State private var priceFocus: SkinCarePriceFocus = .balanced
    @State private var ingredientFocus: SkinCareIngredientFocus = .standard
    @State private var tretinoin: SkinCareTretinoinStatus = .notUsing
    @State private var phase: SkinCareRoutineBuilderPhase = .preferences
    @State private var buildStageIndex = 0
    @State private var routine: BuiltSkinCareRoutine?
    @State private var saveState: SkinCareRoutineSaveState = .idle
    @State private var failureMessage = ""
    @State private var buildTask: Task<Void, Never>?
    @State private var wizardStep = 0
    @State private var wizardDirection: Edge = .trailing
    @State private var resultTab = "overview"
    @State private var tipIndex = 0

    private static let wizardTitles = ["Why skin", "Routine depth", "Budget", "Product style", "Prescriptions", "Review"]

    private let buildingTips = [
        "SPF every morning is the single biggest anti-ageing step.",
        "Introduce one new active at a time so you know what works.",
        "Retinoids and acids on the same night can over-irritate — we space them out.",
        "Moisturiser on damp skin locks in more hydration.",
        "Consistency beats intensity: small daily steps win."
    ]

    private let buildStages = [
        ("Reading your skin signals", "scope"),
        ("Matching products", "slider.horizontal.3"),
        ("Checking active overlap", "checkmark.shield.fill"),
        ("Sequencing AM and PM", "clock.fill")
    ]

    init(
        scan: SavedSkinScan?,
        userID: String? = nil,
        persistence: any BuiltSkinCareRoutinePersisting = ScanGeneratedRoutineTaskRepository(),
        onContinue: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.scan = scan
        self.userID = userID
        self.persistence = persistence
        self.onContinue = onContinue
        self.onDismiss = onDismiss
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            switch phase {
            case .preferences:
                preferencesScreen
                    .transition(.opacity.combined(with: .move(edge: .leading)))
            case .building:
                buildingScreen
                    .transition(.opacity)
            case .result:
                resultScreen
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
            case .failed:
                failureScreen
                    .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.32), value: phase)
        .onDisappear { buildTask?.cancel() }
    }

    private var preferencesScreen: some View {
        VStack(spacing: 0) {
            SkinCareWizardProgressHeader(
                step: wizardStep,
                total: Self.wizardTitles.count,
                title: Self.wizardTitles[wizardStep],
                onBack: wizardStep > 0 ? { goToStep(wizardStep - 1) } : nil,
                onClose: dismiss
            )
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, AIscendTheme.Spacing.medium)

            ScrollView(showsIndicators: false) {
                wizardPage
                    .id(wizardStep)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .asymmetric(
                                insertion: .move(edge: wizardDirection).combined(with: .opacity),
                                removal: .move(edge: wizardDirection == .trailing ? .leading : .trailing).combined(with: .opacity)
                            )
                    )
                    .frame(maxWidth: 620)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.top, AIscendTheme.Spacing.large)
                    .padding(.bottom, AIscendTheme.Spacing.large)
            }

            wizardFooter
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.bottom, AIscendTheme.Spacing.large)
        }
    }

    @ViewBuilder
    private var wizardPage: some View {
        switch wizardStep {
        case 0:
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                SkinGlowMotivationView()
                scanContextCard
            }
        case 1:
            wizardQuestion(
                title: "How many steps?",
                subtitle: "More steps target more concerns. Fewer steps are easier to keep every day."
            ) {
                ForEach(SkinCareRoutineDepth.allCases) { option in
                    SkinCareChoiceCard(
                        title: option.title,
                        detail: option.detail,
                        symbol: depthSymbol(for: option),
                        isSelected: depth == option,
                        badge: option == .balanced ? "Most popular" : nil,
                        action: { selectDepth(option); autoAdvance() }
                    )
                }
            }
        case 2:
            wizardQuestion(
                title: "What’s your budget?",
                subtitle: "We match products in your range — results come from consistency, not price."
            ) {
                ForEach(SkinCarePriceFocus.allCases) { option in
                    SkinCareChoiceCard(
                        title: option.title,
                        detail: option.detail,
                        symbol: priceSymbol(for: option),
                        isSelected: priceFocus == option,
                        action: { selectPrice(option); autoAdvance() }
                    )
                }
            }
        case 3:
            wizardQuestion(
                title: "Pick a product style",
                subtitle: "Sensitive skin? Gentle formulas keep irritation low while you build the habit."
            ) {
                ForEach(SkinCareIngredientFocus.allCases) { option in
                    SkinCareChoiceCard(
                        title: option.title,
                        detail: option.detail,
                        symbol: ingredientSymbol(for: option),
                        isSelected: ingredientFocus == option,
                        action: { selectIngredients(option); autoAdvance() }
                    )
                }
            }
        case 4:
            wizardQuestion(
                title: "Using prescription tretinoin?",
                subtitle: "Pick “Prescribed” only if a doctor or dermatologist has prescribed it for you."
            ) {
                ForEach(SkinCareTretinoinStatus.allCases) { option in
                    SkinCareChoiceCard(
                        title: option.title,
                        detail: option.detail,
                        symbol: option == .prescribed ? "cross.vial.fill" : "xmark.circle",
                        isSelected: tretinoin == option,
                        action: { selectTretinoin(option); autoAdvance() }
                    )
                }
                Label("Tretinoin is prescription-only.", systemImage: "stethoscope")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
        default:
            reviewPage
        }
    }

    private func wizardQuestion<Content: View>(
        title: String,
        subtitle: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Text(title)
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle)
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: AIscendTheme.Spacing.small) {
                content()
            }
        }
    }

    private var reviewPage: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Text("Ready to build")
                    .font(.system(size: 30, weight: .black, design: .rounded))
                Text("Tap any choice to change it. Your routine is matched to these plus your latest Skin Labs signals.")
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: AIscendTheme.Spacing.small) {
                reviewRow(label: "Routine depth", value: "\(depth.title) · \(depth.detail)", symbol: depthSymbol(for: depth), step: 1)
                reviewRow(label: "Budget", value: priceFocus.title, symbol: priceSymbol(for: priceFocus), step: 2)
                reviewRow(label: "Product style", value: ingredientFocus.title, symbol: ingredientSymbol(for: ingredientFocus), step: 3)
                reviewRow(label: "Tretinoin", value: tretinoin.title, symbol: tretinoin == .prescribed ? "cross.vial.fill" : "xmark.circle", step: 4)
            }

            scanContextCard
        }
    }

    private func reviewRow(label: String, value: String, symbol: String, step: Int) -> some View {
        Button { goToStep(step) } label: {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(AIscendTheme.Colors.accentPrimary.opacity(0.16)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    Text(value)
                        .aiscendTextStyle(.cardTitle)
                }
                Spacer()
                Image(systemName: "pencil")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(AIscendTheme.Colors.surfaceGlass.opacity(0.85)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PressableScaleButtonStyle())
    }

    private var wizardFooter: some View {
        let isLast = wizardStep == Self.wizardTitles.count - 1
        return Button {
            if isLast {
                startBuilding()
            } else {
                AIscendHaptics.softImpact()
                goToStep(wizardStep + 1)
            }
        } label: {
            AIscendButtonLabel(
                title: isLast ? "Build My Routine" : (wizardStep == 0 ? "Build my skin routine" : "Continue"),
                leadingSymbol: isLast ? "wand.and.stars" : nil,
                trailingSymbol: "arrow.right"
            )
        }
        .buttonStyle(AIscendButtonStyle(variant: .primary))
        .accessibilityIdentifier(isLast ? "skin-care-routine-build" : "skin-care-routine-next")
    }

    private func goToStep(_ step: Int) {
        let clamped = min(max(step, 0), Self.wizardTitles.count - 1)
        guard clamped != wizardStep else { return }
        wizardDirection = clamped > wizardStep ? .trailing : .leading
        withAnimation(reduceMotion ? .easeInOut(duration: 0.15) : .spring(response: 0.42, dampingFraction: 0.88)) {
            wizardStep = clamped
        }
    }

    /// Single-choice questions move on by themselves after a beat, so the
    /// flow feels like tapping through cards rather than filling a form.
    private func autoAdvance() {
        let current = wizardStep
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            guard wizardStep == current, phase == .preferences else { return }
            goToStep(current + 1)
        }
    }

    private var scanContextCard: some View {
        DashboardGlassCard(tone: .subtle) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(
                    symbol: scan == nil ? "face.smiling" : "checkmark.seal.fill",
                    accent: .mint,
                    size: 48
                )

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    Text(scan == nil ? "Smart baseline" : "Latest scan connected")
                        .aiscendTextStyle(.cardTitle)
                    Text(scanContextDetail)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if !scanLabels.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                                ForEach(scanLabels, id: \.self) { label in
                                    AIscendBadge(title: label, symbol: nil, style: .neutral)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var buildingScreen: some View {
        VStack(spacing: 0) {
            HStack {
                AIscendBadge(title: "Building", symbol: "wand.and.stars", style: .accent)
                Spacer()
                closeButton
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, AIscendTheme.Spacing.medium)

            // Scrolls only on small phones, so the header never gets pushed under the status bar.
            ScrollView(showsIndicators: false) {
                VStack(spacing: AIscendTheme.Spacing.large) {
                    SkinCareBuildingVisual(progress: buildProgress)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.5), value: buildProgress)
                        .padding(.top, AIscendTheme.Spacing.small)

                    VStack(spacing: AIscendTheme.Spacing.xSmall) {
                        Text("Cendi is building your routine")
                            .font(.system(size: 26, weight: .black, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .multilineTextAlignment(.center)
                        Text(buildStages[buildStageIndex].0)
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.accentGlow)
                            .multilineTextAlignment(.center)
                            .contentTransition(.opacity)
                            .animation(.easeInOut(duration: 0.25), value: buildStageIndex)
                    }

                    VStack(spacing: 6) {
                        ForEach(buildStages.indices, id: \.self) { index in
                            buildStageRow(index: index)
                        }
                    }

                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                        Image(systemName: "lightbulb.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.accentAmber)
                        Text(buildingTips[tipIndex % buildingTips.count])
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .contentTransition(.opacity)
                        Spacer(minLength: 0)
                    }
                    .padding(AIscendTheme.Spacing.medium)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(AIscendTheme.Colors.accentPrimary.opacity(0.12)))
                    .animation(.easeInOut(duration: 0.3), value: tipIndex)
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, AIscendTheme.Spacing.large)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private func buildStageRow(index: Int) -> some View {
        let isComplete = index < buildStageIndex
        let isActive = index == buildStageIndex
        let tint = isComplete ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentGlow
        return HStack(spacing: AIscendTheme.Spacing.small) {
            ZStack {
                Circle()
                    .fill(isComplete || isActive ? tint.opacity(0.18) : Color.white.opacity(0.06))
                Image(systemName: isComplete ? "checkmark" : buildStages[index].1)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(isComplete || isActive ? tint : AIscendTheme.Colors.textMuted)
            }
            .frame(width: 30, height: 30)

            Text(buildStages[index].0)
                .aiscendTextStyle(.secondaryBody, color: isActive || isComplete ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)
            Spacer()
            if isActive {
                SwiftUI.ProgressView()
                    .controlSize(.small)
                    .tint(AIscendTheme.Colors.accentGlow)
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isActive ? AIscendTheme.Colors.accentPrimary.opacity(0.16) : AIscendTheme.Colors.surfaceGlass.opacity(0.6))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isActive ? AIscendTheme.Colors.accentGlow.opacity(0.45) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
        .animation(.easeInOut(duration: 0.25), value: buildStageIndex)
        .accessibilityElement(children: .combine)
    }

    private var resultScreen: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                topBar(badgeTitle: "Routine ready", badgeSymbol: "checkmark.seal.fill")

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text("Your skin care routine")
                        .aiscendTextStyle(.screenTitle)
                    Text("Built around your choices and available scan signals. Switch between morning, evening and weekly.")
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let routine {
                    routineSummary(routine)

                    SkinCareResultTabBar(tabs: resultTabs(for: routine), selection: $resultTab)

                    Group {
                        switch resultTab {
                        case "overview":
                            resultOverview(routine)
                        default:
                            let schedules = SkinCareRoutineSchedule.allCases.filter { tabID(for: $0) == resultTab }
                            let items = schedules.flatMap { routine.recommendations(for: $0) }
                            if let schedule = schedules.first, !items.isEmpty {
                                recommendationSection(schedule: schedule, recommendations: items)
                            } else {
                                Text("Nothing extra here — your routine keeps this part simple.")
                                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                            }
                        }
                    }
                    .id(resultTab)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))

                    if let plan = routine.tretinoinPlan {
                        tretinoinSection(plan)
                    }

                    DisclosureGroup {
                        VStack(spacing: AIscendTheme.Spacing.medium) {
                            safetyNotes(routine.warnings)
                            consultProfessionalCard(usesTretinoin: routine.tretinoinPlan != nil)
                        }
                        .padding(.top, AIscendTheme.Spacing.small)
                    } label: {
                        Label("Safety & when to see a dermatologist", systemImage: "checkmark.shield.fill")
                            .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                    }
                    .tint(AIscendTheme.Colors.accentGlow)
                    .padding(AIscendTheme.Spacing.medium)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(AIscendTheme.Colors.surfaceGlass.opacity(0.8)))

                    routineSaveStatus

                    Button(action: onContinueTapped) {
                        AIscendButtonLabel(
                            title: continueButtonTitle,
                            leadingSymbol: continueButtonSymbol,
                            trailingSymbol: "arrow.right"
                        )
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                    .disabled(saveState == .saving)
                    .accessibilityIdentifier("skin-care-routine-continue")

                    Button(action: adjustRoutine) {
                        AIscendButtonLabel(title: "Adjust Preferences", leadingSymbol: "slider.horizontal.3")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                }
            }
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, AIscendTheme.Spacing.large)
            .padding(.bottom, AIscendTheme.Spacing.xxLarge)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .overlay(alignment: .top) { AIscendStatusBarScrim() }
    }

    private func tabID(for schedule: SkinCareRoutineSchedule) -> String {
        switch schedule {
        case .morning, .morningAndEvening: "am"
        case .evening: "pm"
        case .weekly: "weekly"
        }
    }

    private func resultTabs(for routine: BuiltSkinCareRoutine) -> [SkinCareResultTab] {
        let am = routine.recommendations(for: .morning).count + routine.recommendations(for: .morningAndEvening).count
        let pm = routine.recommendations(for: .evening).count + routine.recommendations(for: .morningAndEvening).count
        let weekly = routine.recommendations(for: .weekly).count
        return [
            SkinCareResultTab(id: "overview", title: "Overview", symbol: "square.grid.2x2.fill", count: 0),
            SkinCareResultTab(id: "am", title: "AM", symbol: "sun.max.fill", count: am),
            SkinCareResultTab(id: "pm", title: "PM", symbol: "moon.stars.fill", count: pm),
            SkinCareResultTab(id: "weekly", title: "Weekly", symbol: "calendar", count: weekly)
        ]
    }

    /// A day-at-a-glance timeline plus what to expect over the first weeks.
    private func resultOverview(_ routine: BuiltSkinCareRoutine) -> some View {
        let morning = routine.recommendations(for: .morning) + routine.recommendations(for: .morningAndEvening)
        let evening = routine.recommendations(for: .morningAndEvening) + routine.recommendations(for: .evening)

        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                overviewStat(value: "\(morning.count)", label: "AM steps", symbol: "sun.max.fill")
                overviewStat(value: "\(evening.count)", label: "PM steps", symbol: "moon.stars.fill")
                overviewStat(value: "~\(max(2, (morning.count + evening.count) * 1))m", label: "per day", symbol: "timer")
            }

            DashboardGlassCard(tone: .subtle) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text("YOUR DAY")
                        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                    timelineBlock(title: "Morning", symbol: "sun.max.fill", items: morning)
                    timelineBlock(title: "Evening", symbol: "moon.stars.fill", items: evening)
                }
            }

            DashboardGlassCard(tone: .subtle) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text("WHAT TO EXPECT")
                        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                    expectationRow(when: "Week 1–2", detail: "Skin feels calmer and more hydrated. Some tightness is normal as you adjust.")
                    expectationRow(when: "Week 4", detail: "Texture starts to even out. Take a Skin Labs scan to compare.")
                    expectationRow(when: "Week 8–12", detail: "Visible changes in tone and clarity with daily consistency.")
                }
            }
        }
    }

    private func overviewStat(value: String, label: String, symbol: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
            Text(value)
                .font(.system(size: 22, weight: .black, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text(label)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AIscendTheme.Spacing.medium)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(AIscendTheme.Colors.surfaceGlass.opacity(0.85)))
    }

    private func timelineBlock(title: String, symbol: String, items: [SkinCareRoutineRecommendation]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol)
                .aiscendTextStyle(.cardTitle)
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                    Text("\(index + 1)")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(AIscendTheme.Colors.accentPrimary.opacity(0.3)))
                    Text(item.item.product)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 1)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func expectationRow(when: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Text(when)
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 72, alignment: .leading)
            Text(detail)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var routineSaveStatus: some View {
        switch saveState {
        case .idle, .saving:
            AIscendSkeletonCard {
                HStack(spacing: AIscendTheme.Spacing.medium) {
                    AIscendSkeletonBlock(cornerRadius: 22)
                        .frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        AIscendSkeletonLine(width: 148, height: 14)
                        AIscendSkeletonLine(height: 10)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Saving your skin care routine")

        case .saved:
            routineSaveStatusCard(
                title: "Saved to your Routine",
                detail: "Your personalised AM, PM and weekly steps are ready to track.",
                symbol: "checkmark.icloud.fill",
                accent: AIscendTheme.Colors.success
            )

        case .unavailable:
            routineSaveStatusCard(
                title: "Routine preview ready",
                detail: "Sign in to sync these steps across your devices.",
                symbol: "person.crop.circle.badge.exclamationmark",
                accent: AIscendTheme.Colors.warning
            )

        case .failed(let message):
            routineSaveStatusCard(
                title: "Routine not saved yet",
                detail: message,
                symbol: "arrow.triangle.2.circlepath.icloud.fill",
                accent: AIscendTheme.Colors.warning
            )
        }
    }

    private func routineSaveStatusCard(
        title: String,
        detail: String,
        symbol: String,
        accent: Color
    ) -> some View {
        DashboardGlassCard(tone: .subtle) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(accent)
                    .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text(title)
                        .aiscendTextStyle(.cardTitle)
                    Text(detail)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var continueButtonTitle: String {
        switch saveState {
        case .failed: "Retry Saving"
        case .saving, .idle: "Saving Routine"
        case .saved, .unavailable: "Continue to Routine"
        }
    }

    private var continueButtonSymbol: String {
        switch saveState {
        case .failed: "arrow.clockwise"
        case .saving, .idle: "icloud.and.arrow.up.fill"
        case .saved, .unavailable: "checkmark.circle.fill"
        }
    }

    private func routineSummary(_ routine: BuiltSkinCareRoutine) -> some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                        Text("PERSONALISED PLAN")
                            .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                        Text("\(routine.recommendations.count) matched steps")
                            .aiscendTextStyle(.sectionTitle)
                    }
                    Spacer()
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.success)
                }

                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    AIscendBadge(title: routine.preferences.priceFocus.title, symbol: "eurosign", style: .neutral)
                    AIscendBadge(title: routine.preferences.ingredientFocus.title, symbol: "leaf.fill", style: .neutral)
                }

                if !routine.focusLabels.isEmpty {
                    Text("Focus: \(routine.focusLabels.joined(separator: " · "))")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func recommendationSection(
        schedule: SkinCareRoutineSchedule,
        recommendations: [SkinCareRoutineRecommendation]
    ) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: schedule.symbol)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentMint)
                Text(schedule.title)
                    .aiscendTextStyle(.sectionTitle)
                Spacer()
                Text("\(recommendations.count)")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }

            ForEach(Array(recommendations.enumerated()), id: \.element.id) { index, recommendation in
                SkinCareRecommendationCard(
                    number: index + 1,
                    recommendation: recommendation
                )
            }
        }
    }

    private func tretinoinSection(_ plan: SkinCareTretinoinPlan) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: "cross.vial.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentMint)
                Text("Tretinoin routine")
                    .aiscendTextStyle(.sectionTitle)
                Spacer()
                AIscendBadge(title: "Rx", symbol: "stethoscope", style: .neutral)
            }

            DashboardGlassCard(tone: .standard) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    Label("Tretinoin nights", systemImage: "moon.stars.fill")
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.accentGlow)
                    ForEach(Array(plan.eveningSteps.enumerated()), id: \.element.id) { index, step in
                        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                            Text("\(index + 1)")
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .frame(width: 26, height: 26)
                                .background(Circle().fill(AIscendTheme.Colors.accentPrimary.opacity(0.34)))
                            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                                Text(step.title)
                                    .aiscendTextStyle(.secondaryBody)
                                Text(step.detail)
                                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }

            DashboardGlassCard(tone: .subtle) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    Label("Ramp-up plan", systemImage: "chart.line.uptrend.xyaxis")
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.accentGlow)
                    ForEach(plan.rampUp) { phase in
                        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                                Text(phase.weeks)
                                    .aiscendTextStyle(.secondaryBody)
                                Text(phase.detail)
                                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: AIscendTheme.Spacing.small)
                            AIscendBadge(title: phase.frequency, symbol: "calendar", style: .subtle)
                        }
                    }
                    Divider().overlay(AIscendTheme.Colors.borderSubtle)
                    ForEach(plan.rules, id: \.self) { rule in
                        HStack(alignment: .top, spacing: AIscendTheme.Spacing.xSmall) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(AIscendTheme.Colors.accentMint)
                                .padding(.top, 2)
                            Text(rule)
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Text("Your prescriber's instructions always come first over this plan.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityIdentifier("skin-care-routine-tretinoin")
    }

    private func consultProfessionalCard(usesTretinoin: Bool) -> some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    AIscendIconOrb(symbol: "stethoscope", accent: .sky, size: 48)
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                        Text("Consult a professional")
                            .aiscendTextStyle(.cardTitle)
                        Text(usesTretinoin
                             ? "Check in with your prescriber or a dermatologist if irritation doesn't settle after a few weeks, or before adding new actives."
                             : "A dermatologist can confirm what's going on with your skin and tell you whether prescription options like tretinoin suit you.")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Text("See one sooner for anything painful, spreading, bleeding or changing, including moles.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)

                Button(action: findDermatologist) {
                    AIscendButtonLabel(title: "Find a Dermatologist", leadingSymbol: "mappin.and.ellipse", trailingSymbol: "arrow.up.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
                .accessibilityIdentifier("skin-care-routine-find-dermatologist")
            }
        }
    }

    private func findDermatologist() {
        guard let url = URL(string: "https://maps.apple.com/?q=dermatologist") else { return }
        AIscendHaptics.selection()
        openURL(url)
    }

    private func safetyNotes(_ warnings: [String]) -> some View {
        DashboardGlassCard(tone: .subtle) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                Label("Use with care", systemImage: "checkmark.shield.fill")
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.warning)
                ForEach(warnings, id: \.self) { warning in
                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.xSmall) {
                        Circle()
                            .fill(AIscendTheme.Colors.warning)
                            .frame(width: 5, height: 5)
                            .padding(.top, 7)
                        Text(warning)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Text("Cosmetic guidance only. Skin scans do not diagnose skin conditions.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var failureScreen: some View {
        VStack(spacing: AIscendTheme.Spacing.xLarge) {
            HStack {
                AIscendBadge(title: "Routine builder", symbol: "wand.and.stars", style: .accent)
                Spacer()
                closeButton
            }
            Spacer()
            AIscendIconOrb(symbol: "exclamationmark.triangle.fill", accent: .dawn, size: 68)
            VStack(spacing: AIscendTheme.Spacing.small) {
                Text("Routine build paused")
                    .aiscendTextStyle(.screenTitle)
                    .multilineTextAlignment(.center)
                Text(failureMessage)
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
            }
            Button(action: startBuilding) {
                AIscendButtonLabel(title: "Try Again", leadingSymbol: "arrow.clockwise")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            Button(action: adjustRoutine) {
                AIscendButtonLabel(title: "Back to Preferences", leadingSymbol: "slider.horizontal.3")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))
            Spacer()
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.top, AIscendTheme.Spacing.large)
        .padding(.bottom, AIscendTheme.Spacing.xxLarge)
    }

    private func topBar(badgeTitle: String, badgeSymbol: String) -> some View {
        HStack {
            AIscendBadge(title: badgeTitle, symbol: badgeSymbol, style: .accent)
            Spacer()
            closeButton
        }
    }

    private var closeButton: some View {
        Button(action: dismiss) {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .frame(width: 44, height: 44)
                .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
                .overlay(Circle().stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close routine builder")
    }

    private var scanLabels: [String] {
        guard let scan else { return [] }
        return scan.metrics
            .filter(\.isReliable)
            .sorted { ($0.concernDisplayScore ?? 0) > ($1.concernDisplayScore ?? 0) }
            .prefix(3)
            .map { SkinMetricCatalog.configuration(for: $0.type).displayName }
    }

    private var scanContextDetail: String {
        if let scan {
            return "Using \(scan.metrics.filter(\.isReliable).count) reliable signals from your most recent Skin Labs result."
        }
        return "Build a balanced starter routine now. Your next Skin Labs result can make the matches more specific."
    }

    private var buildProgress: Double {
        Double(buildStageIndex + 1) / Double(buildStages.count)
    }

    private func depthSymbol(for depth: SkinCareRoutineDepth) -> String {
        switch depth {
        case .essential: "3.circle.fill"
        case .balanced: "5.circle.fill"
        case .complete: "7.circle.fill"
        }
    }

    private func priceSymbol(for focus: SkinCarePriceFocus) -> String {
        switch focus {
        case .affordable: "eurosign.circle"
        case .balanced: "scale.3d"
        case .premium: "sparkles"
        }
    }

    private func ingredientSymbol(for focus: SkinCareIngredientFocus) -> String {
        switch focus {
        case .standard: "flask.fill"
        case .gentle: "drop.fill"
        case .organicMinimal: "leaf.fill"
        }
    }

    private func selectDepth(_ value: SkinCareRoutineDepth) {
        AIscendHaptics.selection()
        depth = value
    }

    private func selectPrice(_ value: SkinCarePriceFocus) {
        AIscendHaptics.selection()
        priceFocus = value
    }

    private func selectIngredients(_ value: SkinCareIngredientFocus) {
        AIscendHaptics.selection()
        ingredientFocus = value
    }

    private func selectTretinoin(_ value: SkinCareTretinoinStatus) {
        AIscendHaptics.selection()
        tretinoin = value
    }

    private func startBuilding() {
        buildTask?.cancel()
        buildStageIndex = 0
        saveState = .idle
        phase = .building
        let preferences = SkinCareRoutinePreferences(
            depth: depth,
            priceFocus: priceFocus,
            ingredientFocus: ingredientFocus,
            tretinoin: tretinoin
        )
        let metrics = scan?.metrics ?? []
        AIscendHaptics.softImpact()

        buildTask = Task { @MainActor in
            do {
                let catalog = try BundledSkinCareCatalog().load()
                let builtRoutine = SkinCareRoutineGenerator(catalog: catalog).build(
                    metrics: metrics,
                    preferences: preferences
                )
                for index in buildStages.indices {
                    guard !Task.isCancelled else { return }
                    buildStageIndex = index
                    tipIndex = index
                    try await Task.sleep(nanoseconds: reduceMotion ? 250_000_000 : 900_000_000)
                }
                guard !Task.isCancelled else { return }
                routine = builtRoutine
                AIscendHaptics.success()
                phase = .result
                await persistRoutine(builtRoutine)
            } catch is CancellationError {
                return
            } catch {
                failureMessage = (error as? LocalizedError)?.errorDescription
                    ?? "Your product matches could not be prepared. Please try again."
                AIscendHaptics.error()
                phase = .failed
            }
        }
    }

    private func adjustRoutine() {
        buildTask?.cancel()
        routine = nil
        saveState = .idle
        resultTab = "overview"
        wizardStep = Self.wizardTitles.count - 1
        AIscendHaptics.softImpact()
        phase = .preferences
    }

    private func onContinueTapped() {
        if case .failed = saveState {
            guard let routine else { return }
            buildTask?.cancel()
            buildTask = Task { @MainActor in
                await persistRoutine(routine)
            }
            return
        }
        guard saveState != .saving, saveState != .idle else { return }
        AIscendHaptics.success()
        onContinue()
    }

    @MainActor
    private func persistRoutine(_ routine: BuiltSkinCareRoutine) async {
        let resolvedUserID = (userID ?? scan?.userUID)?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let resolvedUserID, !resolvedUserID.isEmpty else {
            saveState = .unavailable
            return
        }

        saveState = .saving
        do {
            try await persistence.saveBuiltSkinCareRoutine(
                routine,
                scanID: scan?.scanID,
                userID: resolvedUserID
            )
            guard !Task.isCancelled else { return }
            saveState = .saved
            NotificationCenter.default.post(name: .aiscendRoutineStateChanged, object: nil)
        } catch is CancellationError {
            return
        } catch {
            saveState = .failed(
                (error as? LocalizedError)?.errorDescription
                    ?? "We couldn't sync these steps. Check your connection and retry."
            )
            AIscendHaptics.error()
        }
    }

    private func dismiss() {
        buildTask?.cancel()
        onDismiss()
    }
}

private struct SkinCareRecommendationCard: View {
    let number: Int
    let recommendation: SkinCareRoutineRecommendation

    var body: some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    Text("\(number)")
                        .font(.system(size: 14, weight: .black, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(AIscendTheme.Colors.accentPrimary.opacity(0.34)))
                        .overlay(Circle().stroke(AIscendTheme.Colors.accentGlow.opacity(0.28), lineWidth: 1))

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                        Text(recommendation.item.product)
                            .aiscendTextStyle(.cardTitle)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(recommendation.matchedConcern)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentMint)
                    }

                    Spacer(minLength: 0)
                    Text(recommendation.item.indicativePrice)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: true, vertical: false)
                }

                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    AIscendBadge(title: recommendation.item.frequency, symbol: "clock", style: .neutral)
                    AIscendBadge(title: recommendation.item.priceTier, symbol: "eurosign", style: .subtle)
                    Spacer(minLength: 0)
                    SkinCareStepTimerButton(
                        productName: recommendation.item.product,
                        slot: recommendation.item.routineSlot
                    )
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text("KEY INGREDIENTS")
                        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textMuted)
                    Text(recommendation.item.keyIngredients)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !recommendation.item.notes.isEmpty {
                    Label(recommendation.item.notes, systemImage: "info.circle.fill")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

#if DEBUG
#Preview {
    SkinCareRoutineBuilderFlowView(
        scan: SkinLabsPreviewFixtures.improved,
        onContinue: {},
        onDismiss: {}
    )
}
#endif

