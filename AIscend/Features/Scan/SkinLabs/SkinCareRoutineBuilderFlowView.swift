//
//  SkinCareRoutineBuilderFlowView.swift
//  AIscend
//
//  Why skin (Cendi) → product style → budget → Cendi builds it (each stage
//  ticks off when its work is really done, saving included) → the AM and PM
//  steps revealed in order, each with its sourced "why".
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

/// One real piece of work in the build, with what it found.
private struct SkinCareBuildStage: Identifiable {
    let id: Int
    let title: String
    let symbol: String
    var outcome: String?
}

struct SkinCareRoutineBuilderFlowView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL

    let scan: SavedSkinScan?
    let userID: String?
    let onContinue: () -> Void
    let onDismiss: () -> Void

    private let persistence: any BuiltSkinCareRoutinePersisting

    @State private var template: SkinCareRoutineTemplate
    @State private var priceFocus: SkinCarePriceFocus = .balanced
    @State private var tretinoin: SkinCareTretinoinStatus = .notUsing
    @State private var phase: SkinCareRoutineBuilderPhase = .preferences
    @State private var buildStages: [SkinCareBuildStage] = []
    @State private var completedStages = 0
    @State private var routine: BuiltSkinCareRoutine?
    @State private var saveState: SkinCareRoutineSaveState = .idle
    @State private var failureMessage = ""
    @State private var buildTask: Task<Void, Never>?
    @State private var wizardStep = 0
    @State private var wizardDirection: Edge = .trailing
    @State private var resultTime: SkinCareGuideStep.Time = .morning
    @State private var revealedSteps = 0
    @State private var revealTask: Task<Void, Never>?

    private static let wizardTitles = ["Why skin", "Product style", "Budget"]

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
        _template = State(initialValue: SkinCareGuideRoutineBuilder.recommendedTemplate(
            for: SkinCareGuideRoutineBuilder.signals(from: scan?.metrics ?? [])
        ))
    }

    private var signals: [SkinCareGuideRoutineBuilder.Signal] {
        SkinCareGuideRoutineBuilder.signals(from: scan?.metrics ?? [])
    }

    private var recommendedTemplate: SkinCareRoutineTemplate {
        SkinCareGuideRoutineBuilder.recommendedTemplate(for: signals)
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
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: phase)
        .onDisappear {
            buildTask?.cancel()
            revealTask?.cancel()
        }
    }

    // MARK: Wizard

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
            .scrollBounceBehavior(.basedOnSize)

            wizardFooter
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.bottom, AIscendTheme.Spacing.large)
        }
    }

    @ViewBuilder
    private var wizardPage: some View {
        switch wizardStep {
        case 0:
            SkinGlowMotivationView()
        case 1:
            wizardQuestion(
                cendiLine: styleCendiLine,
                title: "Pick a product style",
                subtitle: "Every style starts with cleanse, moisturise and SPF. You can change it later."
            ) {
                ForEach(SkinCareRoutineTemplate.allCases) { option in
                    SkinCareChoiceCard(
                        title: option.title,
                        detail: option.detail,
                        symbol: option.symbol,
                        isSelected: template == option,
                        badge: option == recommendedTemplate ? "Cendi's pick" : nil,
                        action: { select { template = option } }
                    )
                }
                if template == .retinoidStarter {
                    tretinoinToggle
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        default:
            wizardQuestion(
                cendiLine: "Same steps at every price. Pick what you'll happily rebuy.",
                title: "What's your budget?",
                subtitle: "I'll pick each product from that range."
            ) {
                ForEach(SkinCarePriceFocus.allCases) { option in
                    SkinCareChoiceCard(
                        title: option.title,
                        detail: option.detail,
                        symbol: priceSymbol(for: option),
                        isSelected: priceFocus == option,
                        action: { select { priceFocus = option } }
                    )
                }
            }
        }
    }

    private var styleCendiLine: String {
        guard scan != nil, !signals.isEmpty else {
            return "No skin scan yet, so I'd start with the basics. They do most of the work."
        }
        switch recommendedTemplate {
        case .basic: return "Your scan shows some redness, so I'd keep it gentle: the basics first."
        case .withExtras: return "I'd add a couple of extras matched to your latest scan."
        case .retinoidStarter: return "Your scan points to fine lines, so a slow retinoid start fits."
        }
    }

    private var tretinoinToggle: some View {
        Button {
            select { tretinoin = tretinoin == .prescribed ? .notUsing : .prescribed }
        } label: {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: tretinoin == .prescribed ? "checkmark.square.fill" : "square")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(tretinoin == .prescribed ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)
                    .contentTransition(.symbolEffect(.replace))
                VStack(alignment: .leading, spacing: 2) {
                    Text("A doctor prescribed me tretinoin")
                        .aiscendTextStyle(.secondaryBody)
                    Text("I'll build around it. Tretinoin is prescription-only.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, AIscendTheme.Spacing.medium)
            .frame(minHeight: 56)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(tretinoin == .prescribed ? .isSelected : [])
        .accessibilityIdentifier("skin-care-routine-tretinoin-toggle")
    }

    private func wizardQuestion<Content: View>(
        cendiLine: String,
        title: String,
        subtitle: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.xSmall) {
                CendiView(mood: .happy, size: 58, state: .curious, outfit: .skincare, isInteractive: false)
                    .frame(width: 64, height: 64)
                CendiBubble(text: cendiLine, fontSize: 15)
            }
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
            .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.85), value: template)
        }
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
                title: isLast ? "Build my routine" : (wizardStep == 0 ? "Build my skin routine" : "Continue"),
                leadingSymbol: isLast ? "wand.and.stars" : nil,
                trailingSymbol: "arrow.right"
            )
        }
        .buttonStyle(AIscendButtonStyle(variant: .primary))
        .accessibilityIdentifier(isLast ? "skin-care-routine-build" : "skin-care-routine-next")
    }

    private func select(_ change: () -> Void) {
        AIscendHaptics.selection()
        change()
    }

    private func goToStep(_ step: Int) {
        let clamped = min(max(step, 0), Self.wizardTitles.count - 1)
        guard clamped != wizardStep else { return }
        wizardDirection = clamped > wizardStep ? .trailing : .leading
        withAnimation(reduceMotion ? .easeInOut(duration: 0.15) : .spring(response: 0.42, dampingFraction: 0.88)) {
            wizardStep = clamped
        }
    }

    private func priceSymbol(for focus: SkinCarePriceFocus) -> String {
        switch focus {
        case .affordable: "sterlingsign.circle"
        case .balanced: "scale.3d"
        case .premium: "sparkles"
        }
    }

    // MARK: Building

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
                    SkinCareBuildingVisual(
                        progress: buildProgress,
                        chips: routine.map { Array(Set($0.guideSteps.map(\.kind))).sorted { $0.layer < $1.layer }.map(\.title) } ?? []
                    )
                    .padding(.top, AIscendTheme.Spacing.small)

                    Text(buildProgress >= 1 ? "Your routine is ready" : "Cendi is building your routine")
                        .font(.system(size: 26, weight: .black, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.center)
                        .contentTransition(.opacity)

                    VStack(spacing: 6) {
                        ForEach(buildStages) { stage in
                            buildStageRow(stage)
                        }
                    }
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, AIscendTheme.Spacing.large)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.85), value: completedStages)
    }

    private func buildStageRow(_ stage: SkinCareBuildStage) -> some View {
        let isComplete = stage.id < completedStages
        let isActive = stage.id == completedStages
        let tint = isComplete ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentGlow
        return HStack(spacing: AIscendTheme.Spacing.small) {
            ZStack {
                Circle()
                    .fill(isComplete || isActive ? tint.opacity(0.18) : Color.white.opacity(0.06))
                Image(systemName: isComplete ? "checkmark" : stage.symbol)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(isComplete || isActive ? tint : AIscendTheme.Colors.textMuted)
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(stage.title)
                    .aiscendTextStyle(.secondaryBody, color: isActive || isComplete ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)
                if isComplete, let outcome = stage.outcome {
                    Text(outcome)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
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
        .accessibilityElement(children: .combine)
        .accessibilityValue(isComplete ? "Done" : (isActive ? "In progress" : "Waiting"))
    }

    private var buildProgress: Double {
        guard !buildStages.isEmpty else { return 0 }
        return Double(completedStages) / Double(buildStages.count)
    }

    private func startBuilding() {
        buildTask?.cancel()
        saveState = .idle
        completedStages = 0
        routine = nil
        resultTime = .morning
        buildStages = [
            SkinCareBuildStage(id: 0, title: "Reading your skin signals", symbol: "scope"),
            SkinCareBuildStage(id: 1, title: "Choosing your steps", symbol: "list.number"),
            SkinCareBuildStage(id: 2, title: "Matching products to your budget", symbol: "slider.horizontal.3"),
            SkinCareBuildStage(id: 3, title: "Ordering thinnest to thickest", symbol: "square.3.layers.3d.down.right"),
            SkinCareBuildStage(id: 4, title: "Saving to your Routine", symbol: "icloud.and.arrow.up.fill")
        ]
        phase = .building
        let preferences = SkinCareRoutinePreferences(
            depth: .balanced,
            priceFocus: priceFocus,
            ingredientFocus: .standard,
            tretinoin: tretinoin,
            template: template
        )
        let metrics = scan?.metrics ?? []
        AIscendHaptics.softImpact()

        buildTask = Task { @MainActor in
            // Each stage does its work, then holds long enough to be read before it ticks off.
            let hold: Duration = reduceMotion ? .milliseconds(250) : .milliseconds(850)
            @MainActor func finish(_ outcome: String) async -> Bool {
                try? await Task.sleep(for: hold)
                guard !Task.isCancelled else { return false }
                buildStages[completedStages].outcome = outcome
                completedStages += 1
                AIscendHaptics.selection()
                return true
            }

            let signals = SkinCareGuideRoutineBuilder.signals(from: metrics)
            let signalLabels = Self.signalLabels(signals)
            guard await finish(scan == nil
                ? "No scan yet, so I'm using a safe baseline."
                : (signalLabels.isEmpty ? "Nothing that needs actives right now." : signalLabels.joined(separator: " · ")))
            else { return }

            let built = SkinCareGuideRoutineBuilder(preferences: preferences).build(metrics: metrics)
            routine = built
            let morning = built.guideSteps.filter { $0.time == .morning }.count
            let evening = built.guideSteps.count - morning
            guard await finish("\(template.title): \(morning) morning, \(evening) evening") else { return }
            guard await finish("\(priceFocus.detail): \(Set(built.guideSteps.map(\.product)).count) products") else { return }
            guard await finish("SPF last each morning, moisturiser before it") else { return }

            await persistRoutine(built)
            guard !Task.isCancelled else { return }
            let saved: String = switch saveState {
            case .saved: "Saved. It's in your Routine tab."
            case .unavailable: "Sign in to save it. Here's your preview."
            case .failed: "Couldn't save yet. You can retry."
            case .idle, .saving: "Done"
            }
            guard await finish(saved) else { return }

            try? await Task.sleep(for: reduceMotion ? .milliseconds(200) : .milliseconds(600))
            guard !Task.isCancelled else { return }
            AIscendHaptics.success()
            phase = .result
            revealSteps()
        }
    }

    private static func signalLabels(_ signals: [SkinCareGuideRoutineBuilder.Signal]) -> [String] {
        signals.prefix(3).map {
            switch $0 {
            case .breakouts: "Breakouts"
            case .dullTexture: "Texture"
            case .pigmentation: "Uneven tone"
            case .redness: "Redness"
            case .dryness: "Dryness"
            case .lines: "Fine lines"
            }
        }
    }

    // MARK: Result

    private var resultScreen: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                topBar(badgeTitle: "Routine ready", badgeSymbol: "checkmark.seal.fill")

                if let routine {
                    let morning = routine.guideSteps.filter { $0.time == .morning }
                    let evening = routine.guideSteps.filter { $0.time == .evening }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                        Text("Your skin care routine")
                            .aiscendTextStyle(.screenTitle)
                        HStack(alignment: .center, spacing: AIscendTheme.Spacing.xSmall) {
                            CendiView(mood: .proud, size: 58, outfit: .skincare, isInteractive: false)
                                .frame(width: 64, height: 64)
                            CendiBubble(
                                text: "\(routine.preferences.template.title): \(morning.count) steps in the morning, \(evening.count) at night. Follow them in this order.",
                                fontSize: 15
                            )
                        }
                    }

                    SkinCareResultTabBar(
                        tabs: [
                            SkinCareResultTab(id: SkinCareGuideStep.Time.morning.rawValue, title: "Morning", symbol: "sun.max.fill", count: morning.count),
                            SkinCareResultTab(id: SkinCareGuideStep.Time.evening.rawValue, title: "Evening", symbol: "moon.stars.fill", count: evening.count)
                        ],
                        selection: Binding(
                            get: { resultTime.rawValue },
                            set: { value in
                                guard let time = SkinCareGuideStep.Time(rawValue: value), time != resultTime else { return }
                                resultTime = time
                                revealSteps()
                            }
                        )
                    )

                    let steps = resultTime == .morning ? morning : evening
                    VStack(spacing: AIscendTheme.Spacing.small) {
                        ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                            SkinCareGuideStepCard(number: index + 1, step: step)
                                .opacity(index < revealedSteps ? 1 : 0)
                                .offset(y: index < revealedSteps || reduceMotion ? 0 : 16)
                        }
                    }
                    .id(resultTime)

                    if let plan = routine.tretinoinPlan {
                        tretinoinSection(plan)
                    }

                    rulesCard(routine.rules)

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
                        Text("Change my answers")
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.plain)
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

    /// Reveals the visible list one step at a time, top to bottom.
    private func revealSteps() {
        revealTask?.cancel()
        let count = routine?.guideSteps.filter { $0.time == resultTime }.count ?? 0
        guard !reduceMotion else {
            revealedSteps = count
            return
        }
        revealedSteps = 0
        revealTask = Task { @MainActor in
            for index in 0..<count {
                try? await Task.sleep(for: .milliseconds(index == 0 ? 150 : 110))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) { revealedSteps = index + 1 }
            }
        }
    }

    private func rulesCard(_ rules: [SkinCareGuideRule]) -> some View {
        DashboardGlassCard(tone: .subtle) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                Text("HOW TO USE IT")
                    .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                ForEach(rules) { rule in
                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.accentMint)
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(rule.text)
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            SkinCareSourceLinks(sources: rule.sources)
                        }
                    }
                }
                Text("Sources checked on \(SkinCareSources.checkedOn). General guidance, not personal medical advice.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityIdentifier("skin-care-routine-rules")
    }

    @ViewBuilder
    private var routineSaveStatus: some View {
        switch saveState {
        case .idle, .saving, .saved:
            EmptyView()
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

    private func adjustRoutine() {
        buildTask?.cancel()
        revealTask?.cancel()
        routine = nil
        saveState = .idle
        wizardStep = 1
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

/// One routine step: what, which product, how, and the sourced reason it's there.
private struct SkinCareGuideStepCard: View {
    let number: Int
    let step: SkinCareGuideStep

    @State private var showsWhy = false

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            Text("\(number)")
                    .font(.system(size: 14, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(AIscendTheme.Colors.accentPrimary.opacity(0.4)))
                    .overlay(Circle().stroke(AIscendTheme.Colors.accentGlow.opacity(0.35), lineWidth: 1))

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Label(step.kind.title, systemImage: step.kind.symbol)
                        .aiscendTextStyle(.cardTitle)
                    Spacer(minLength: 0)
                    SkinCareStepTimerButton(productName: step.product)
                }
                Text(step.product)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.accentGlow)
                    .fixedSize(horizontal: false, vertical: true)
                Text(step.howTo)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    AIscendBadge(title: step.frequency, symbol: "clock", style: .neutral)
                    if let reason = step.reason {
                        AIscendBadge(title: reason, symbol: "scope", style: .subtle)
                    }
                }

                Button {
                    AIscendHaptics.selection()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { showsWhy.toggle() }
                } label: {
                    Label(showsWhy ? "Hide why" : "Why this step?", systemImage: showsWhy ? "chevron.up" : "questionmark.circle")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .frame(minHeight: 32)
                }
                .buttonStyle(.plain)

                if showsWhy {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(step.why)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        SkinCareSourceLinks(sources: step.sources)
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(AIscendTheme.Colors.surfaceGlass.opacity(0.85)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1))
        .accessibilityElement(children: .contain)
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
