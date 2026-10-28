//
//  MogBattleView.swift
//  AIscend
//

import Foundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import UIKit

enum MogBattleParticipantSlot: String, CaseIterable, Identifiable {
    case person1
    case person2

    var id: String { rawValue }

    var title: String {
        switch self {
        case .person1:
            "Person 1"
        case .person2:
            "Person 2"
        }
    }

    var contenderTitle: String {
        switch self {
        case .person1:
            "Contender 1"
        case .person2:
            "Contender 2"
        }
    }

    var shortTitle: String {
        switch self {
        case .person1:
            "P1"
        case .person2:
            "P2"
        }
    }

    var subtitle: String {
        switch self {
        case .person1:
            "Left contender"
        case .person2:
            "Right contender"
        }
    }

    var accent: Color {
        switch self {
        case .person1:
            AIscendTheme.Colors.accentGlow
        case .person2:
            AIscendTheme.Colors.accentCyan
        }
    }
}

enum MogBattleUploadPhase: Equatable {
    case idle
    case loading
    case validating
    case ready(faceCount: Int)
    case failed(String)

    var isWorking: Bool {
        switch self {
        case .loading, .validating:
            true
        case .idle, .ready, .failed:
            false
        }
    }

    var errorMessage: String? {
        if case .failed(let message) = self {
            return message
        }

        return nil
    }

    var statusTitle: String {
        switch self {
        case .idle:
            "Awaiting image"
        case .loading:
            "Loading"
        case .validating:
            "Checking face"
        case .ready(let faceCount):
            faceCount == 1 ? "Face confirmed" : "\(faceCount) faces confirmed"
        case .failed:
            "Needs attention"
        }
    }
}

private enum MogBattleFlowStep: Int, CaseIterable, Hashable {
    case intro
    case contender1
    case contender2
    case review
    case processing
    case results

    var progressStep: Int {
        switch self {
        case .intro, .contender1:
            0
        case .contender2:
            1
        case .review, .processing:
            2
        case .results:
            3
        }
    }

    var title: String {
        switch self {
        case .intro:
            "Mog Battle"
        case .contender1:
            "Choose contender one"
        case .contender2:
            "Choose contender two"
        case .review:
            "Ready the face-off"
        case .processing:
            "Battle in progress"
        case .results:
            "Battle result"
        }
    }

    var detail: String {
        switch self {
        case .intro:
            "A guided head-to-head comparison from photo check to final verdict."
        case .contender1:
            "Upload one clear, straight-on photo for the first contender."
        case .contender2:
            "Upload the challenger with both eyes visible and face forward."
        case .review:
            "Review the stacked photos and confirm every face check."
        case .processing:
            "You can leave the app. Progress shows on your Lock Screen while AIscend scores the matchup."
        case .results:
            "The scores are in. Review the winner and full breakdown."
        }
    }
}

private enum MogBattleRunStageVisualState {
    case pending
    case active
    case complete
}

struct MogBattleView<Chrome: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    let session: AuthSessionStore
    let showsBackdrop: Bool
    let initialBattleID: String?
    private let chrome: Chrome
    @ObservedObject private var battleStore: RatioBattleResultStore
    @StateObject private var premiumAccessManager = PremiumAccessManager.shared

    @State private var person1Selection: MogBattleImageSelection?
    @State private var person2Selection: MogBattleImageSelection?
    // Person 1 is usually the user, so their choice is remembered.
    @State private var person1Phase: MogBattleUploadPhase = .idle
    @State private var person2Phase: MogBattleUploadPhase = .idle
    @State private var isPerson1DropTargeted = false
    @State private var isPerson2DropTargeted = false
    @State private var submissionPhase: MogBattleSubmissionPhase = .idle
    @State private var runStage: MogBattleRunStage = .preparing

    @State private var flowStep: MogBattleFlowStep = .intro
    @State private var isPresentingBattleFlow = false
    @State private var activeRatioBattle: ArchivedRatioBattleRecord?
    @State private var selectedArchivedBattle: ArchivedRatioBattleRecord?
    @State private var premiumPresentation: AIScendPremiumPaywallPresentation?
    @State private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    @State private var battleTask: Task<Void, Never>?
    @State private var isShowingAIConsent = false
    @State private var isRecordingAIConsent = false
    @State private var showingNotificationPrompt = false

    private var canStartBattle: Bool {
        person1Selection != nil
            && person2Selection != nil
            && person1Selection?.isFrontFacing == true
            && person2Selection?.isFrontFacing == true
            && person1Phase.isReady
            && person2Phase.isReady
            && !submissionPhase.isSubmitting
    }

    private var canContinueCurrentStep: Bool {
        switch flowStep {
        case .intro:
            true
        case .contender1:
            person1Selection != nil && person1Phase.isReady
        case .contender2:
            person2Selection != nil && person2Phase.isReady
        case .review:
            canStartBattle
        case .processing, .results:
            false
        }
    }

    @MainActor
    init(
        session: AuthSessionStore,
        showsBackdrop: Bool = true,
        initialBattleID: String? = nil,
        battleStore: RatioBattleResultStore? = nil,
        @ViewBuilder chrome: () -> Chrome
    ) {
        self.session = session
        self.showsBackdrop = showsBackdrop
        self.initialBattleID = initialBattleID
        _battleStore = ObservedObject(wrappedValue: battleStore ?? .shared)
        self.chrome = chrome()
    }

    var body: some View {
        screenBody.aiscendScreen("mog_battle")
    }

    @ViewBuilder
    private var screenBody: some View {
        dashboardFlow
        .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: canContinueCurrentStep)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: submissionPhase)
        .preferredColorScheme(.dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mog-battle-view")
        .fullScreenCover(isPresented: $isPresentingBattleFlow) {
            // The paywall is attached inside the battle cover: SwiftUI can't present
            // a second full-screen cover from the parent while this one is showing,
            // which made "Confirm & Run Model" silently do nothing for free users.
            fullScreenBattleFlow
                .scanNotificationPrompt(.mogBattle, isPresented: $showingNotificationPrompt)
                .onChange(of: flowStep) { _, step in
                    if step != .processing { showingNotificationPrompt = false }
                }
                .preferredColorScheme(.dark)
                .fullScreenCover(item: $premiumPresentation) { presentation in
                    AIScendPremiumPaywallView(
                        presentation: presentation,
                        onDismiss: { premiumPresentation = nil },
                        onPurchase: { productID in
                            await premiumAccessManager.purchase(productID: productID)
                        },
                        onRestore: {
                            await premiumAccessManager.restorePurchases()
                        },
                        onActivation: { action, _ in
                            premiumPresentation = nil
                            switch action {
                            case .continueToUnlockedFeature:
                                runBattle()
                            case .openToday:
                                PremiumPurchaseSuccessRouting.openToday()
                            }
                        }
                    )
                }
                .fullScreenCover(isPresented: $isShowingAIConsent) {
                    ScanFaceDataConsentView(
                        isWorking: isRecordingAIConsent,
                        onAgree: {
                            isRecordingAIConsent = true
                            Task {
                                await ScanFaceDataConsentStore.recordConsent(for: nil)
                                isRecordingAIConsent = false
                                isShowingAIConsent = false
                                runBattle()
                            }
                        },
                        onCancel: { isShowingAIConsent = false }
                    )
                }
        }
        .fullScreenCover(item: $selectedArchivedBattle) { record in
            ArchivedRatioBattleFlowView(
                record: record,
                onClose: { selectedArchivedBattle = nil },
                onRunAnotherBattle: {
                    selectedArchivedBattle = nil
                    beginBattleFlow()
                }
            )
        }
        .task(id: session.user?.id) {
            await battleStore.applyAuthenticatedUserID(session.user?.id)
            if let initialBattleID, selectedArchivedBattle == nil {
                selectedArchivedBattle = battleStore.record(id: initialBattleID)
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .background where submissionPhase.isSubmitting:
                beginBackgroundExecutionIfNeeded()
            case .active:
                endBackgroundExecution()
                MogBattleLiveActivityController.shared.clearFinishedActivities()
            case .inactive, .background:
                break
            @unknown default:
                break
            }
        }
    }

    @ViewBuilder
    private var fullScreenBattleFlow: some View {
        switch flowStep {
        case .intro:
            Color.clear
        case .contender1:
            captureStepPage(for: .person1)
        case .contender2:
            captureStepPage(for: .person2)
        case .review:
            confirmationPage
        case .processing:
            if let person1Selection, let person2Selection {
                MogBattleAnalysisLoadingPage(
                    stage: runStage,
                    person1: person1Selection,
                    person2: person2Selection,
                    reduceMotion: reduceMotion,
                    onCancel: cancelBattle
                )
            } else {
                confirmationPage
            }
        case .results:
            if case .ready(let submission) = submissionPhase,
               let person1Selection,
               let person2Selection {
                MogBattleResultsPage(
                    submission: submission,
                    ratioBattle: activeRatioBattle,
                    person1: person1Selection,
                    person2: person2Selection,
                    reduceMotion: reduceMotion,
                    onRematch: runBattle,
                    onNewBattle: beginBattleFlow,
                    onDone: dismissBattleFlow
                )
            } else {
                // e.g. a rematch that was sent to the paywall; never leave a blank screen.
                confirmationPage
            }
        }
    }

    private var dashboardFlow: some View {
        GeometryReader { geometry in
            ZStack {
                if showsBackdrop {
                    AIscendBackdrop()
                    DashboardAmbientLayer()
                }

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        chrome

                        if flowStep == .intro {
                            introCard
                            PreviousBattlesView(
                                records: battleStore.records,
                                isLoading: battleStore.isLoading,
                                errorMessage: battleStore.errorMessage,
                                embedded: true,
                                onOpenBattle: { selectedArchivedBattle = $0 }
                            )
                        } else {
                            flowHeader
                            MogBattleProgressRail(activeStep: flowStep.progressStep)
                            flowContent(availableWidth: geometry.size.width)
                        }
                    }
                    .frame(maxWidth: 920)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.top, AIscendTheme.Spacing.large)
                    .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
                }
                .id(flowStep)
            }
        }
    }

    private func captureStepPage(for slot: MogBattleParticipantSlot) -> some View {
        let selection = selection(for: slot)
        let phase = phase(for: slot)

        return ScanCapturePageView(
            title: slot == .person1 ? "Upload contender one" : "Upload contender two",
            subtitle: "Use one clear, straight-on portrait. Keep both eyes visible, your face centered, and your expression neutral.",
            image: selection?.image,
            symbol: slot == .person1 ? "person.crop.square" : "person.crop.square.fill",
            guide: .front,
            buttonTitle: selection == nil ? "Upload Photo" : "Replace Upload",
            stepTitle: slot == .person1 ? "Contender 1 of 2" : "Contender 2 of 2",
            flowTitle: "Mog Battle",
            showsSideProfileStep: false,
            cropsPhotoToPortrait: true,
            validatesFaceOnImport: false,
            fitsPhotoInFrame: false,
            onBack: {
                submissionPhase = .idle
                if slot == .person1 {
                    dismissBattleFlow()
                } else {
                    transition(to: .contender1)
                }
            },
            onClose: {
                dismissBattleFlow()
            },
            onPickImage: { _, data in
                Task {
                    await importImageData(data, fileName: "\(slot.rawValue).jpg", for: slot)
                }
            },
            onContinue: phase.isReady ? {
                advance(from: slot)
            } : nil,
            continueTitle: slot == .person1 ? "Continue" : "Review Matchup",
            footnote: phase.errorMessage
        )
        .overlay {
            if phase.isWorking {
                MogBattleCaptureValidationOverlay()
            }
        }
    }

    private var introCard: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                Button(action: beginBattleFlow) {
                    MogBattleIntroArena()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Choose two contenders")
                .accessibilityHint("Begins the guided contender setup")

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    Text("Who mogs who?")
                        .aiscendTextStyle(.screenTitle)
                    Text("Add two front-facing photos. AIscend checks each face, then compares facial ratios head-to-head.")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                MogBattleIntroSteps()

                VStack(spacing: AIscendTheme.Spacing.small) {
                    Button(action: beginBattleFlow) {
                        AIscendButtonLabel(title: "Start Mog Battle", leadingSymbol: "bolt.fill", trailingSymbol: "arrow.right")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                    .accessibilityHint("Begins the guided contender setup")
                    .accessibilityIdentifier("mog-battle-start-button")

                    Label("Photos are only used for this battle", systemImage: "lock.fill")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("mog-battle-intro")
    }

    private var flowHeader: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            if flowStep != .processing {
                Button(action: goBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(width: 42, height: 42)
                }
                .buttonStyle(AIScendCompactCircleButtonStyle())
                .accessibilityLabel(flowStep == .results ? "Start a new battle" : "Previous battle step")
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(flowStep.title)
                    .aiscendTextStyle(.screenTitle)
                    .fixedSize(horizontal: false, vertical: true)
                Text(flowStep.detail)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func flowContent(availableWidth: CGFloat) -> some View {
        switch flowStep {
        case .intro:
            EmptyView()
        case .contender1:
            contenderStep(for: .person1)
        case .contender2:
            contenderStep(for: .person2)
        case .review:
            reviewStep(availableWidth: availableWidth)
        case .processing:
            processingStep
        case .results:
            resultStep
        }
    }

    private func contenderStep(for slot: MogBattleParticipantSlot) -> some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                uploadCard(for: slot)

                MogBattlePhotoTips(accent: slot.accent)

                Button {
                    advance(from: slot)
                } label: {
                    AIscendButtonLabel(
                        title: slot == .person1 ? "Continue to Contender 2" : "Review Face-off",
                        leadingSymbol: phase(for: slot).isReady ? "checkmark.circle.fill" : "viewfinder",
                        trailingSymbol: "arrow.right"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: phase(for: slot).isReady ? .primary : .secondary))
                .disabled(!phase(for: slot).isReady)
                .accessibilityHint(phase(for: slot).isReady ? "Moves to the next battle step" : "Choose a photo with one confirmed face first")
                .accessibilityIdentifier("mog-battle-\(slot.rawValue)-continue-button")
            }
        }
    }

    @ViewBuilder
    private func battleArena(availableWidth: CGFloat) -> some View {
        let usesTwoColumns = availableWidth >= 760

        DashboardGlassCard(tone: .standard) {
            if usesTwoColumns {
                HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                    uploadCard(for: .person1)
                    MogBattleVSMedallion(isLive: submissionPhase.isSubmitting, reduceMotion: reduceMotion)
                        .frame(width: 96)
                    uploadCard(for: .person2)
                }
            } else {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    uploadCard(for: .person1)
                    MogBattleVSMedallion(isLive: submissionPhase.isSubmitting, reduceMotion: reduceMotion)
                        .frame(maxWidth: .infinity)
                    uploadCard(for: .person2)
                }
            }
        }
        .accessibilityIdentifier("mog-battle-arena")
    }

    private func uploadCard(for slot: MogBattleParticipantSlot) -> some View {
        MogBattleUploadCard(
            slot: slot,
            selection: selectionBinding(for: slot),
            phase: phaseBinding(for: slot),
            isDropTargeted: dropTargetBinding(for: slot),
            onPickedItem: { item in
                Task {
                    await importPickerItem(item, for: slot)
                }
            },
            onDroppedData: { data in
                Task {
                    await importImageData(data, fileName: "\(slot.rawValue).jpg", for: slot)
                }
            },
            onRemove: {
                reset(slot)
            }
        )
    }

    private var confirmationPage: some View {
        GeometryReader { geometry in
            ZStack {
                AIscendBackdrop()
                DashboardAmbientLayer()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        MogBattleFullScreenTopBar(
                            eyebrow: "Mog Battle",
                            title: "Confirm matchup",
                            trailingSymbol: "checkmark.shield.fill",
                            onBack: {
                                submissionPhase = .idle
                                transition(to: .contender2)
                            },
                            onClose: dismissBattleFlow
                        )
                        .padding(.top, geometry.safeAreaInsets.top + AIscendTheme.Spacing.small)

                        MogBattleProgressRail(activeStep: MogBattleFlowStep.review.progressStep)
                        reviewStep(availableWidth: geometry.size.width)
                    }
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.bottom, max(geometry.safeAreaInsets.bottom, AIscendTheme.Spacing.large) + AIscendTheme.Spacing.large)
                }
            }
        }
        .accessibilityIdentifier("mog-battle-confirmation-page")
    }

    private func reviewStep(availableWidth: CGFloat) -> some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                if let person1Selection, let person2Selection {
                    MogBattleMatchupPreview(
                        person1: person1Selection,
                        person2: person2Selection,
                        onChange: { slot in
                            submissionPhase = .idle
                            transition(to: slot == .person1 ? .contender1 : .contender2)
                        }
                    )
                }

                reviewStatus

                if case .failed(let message) = submissionPhase {
                    MogBattleResultPanel(
                        title: message.contains("No internet connection") ? "You're offline" : "Battle needs attention",
                        message: message,
                        symbol: message.contains("No internet connection") ? "wifi.slash" : "exclamationmark.triangle.fill",
                        tint: AIscendTheme.Colors.error
                    )
                }

                Button {
                    runBattle()
                } label: {
                    AIscendButtonLabel(
                        title: submissionPhase.hasFailed ? "Retry Battle" : "Start Battle",
                        leadingSymbol: submissionPhase.hasFailed ? "arrow.clockwise" : nil,
                        trailingSymbol: submissionPhase.hasFailed ? nil : "bolt.fill"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: canStartBattle ? .primary : .secondary))
                .disabled(!canStartBattle)
                .accessibilityIdentifier("mog-battle-run-button")
            }
        }
    }

    @ViewBuilder
    private var reviewStatus: some View {
        let failedSlots = MogBattleParticipantSlot.allCases.filter { slot in
            guard let selection = selection(for: slot) else { return true }
            return selection.faceCount != 1 || !selection.isFrontFacing
        }

        if failedSlots.isEmpty {
            MogBattleInlineMessage(
                message: "Both photos passed the face check.",
                symbol: "checkmark.seal.fill",
                tint: AIscendTheme.Colors.success
            )
        } else {
            ForEach(failedSlots, id: \.self) { slot in
                MogBattleInlineMessage(
                    message: "\(slot.title) needs a clear photo with exactly one face. Tap it to change.",
                    symbol: "exclamationmark.circle.fill",
                    tint: AIscendTheme.Colors.error
                )
            }
        }
    }

    private var processingStep: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(spacing: AIscendTheme.Spacing.large) {
                MogBattleVSMedallion(isLive: true, reduceMotion: reduceMotion)
                    .padding(.top, AIscendTheme.Spacing.small)

                MogBattleLoadingPanel(stage: runStage)

                VStack(spacing: AIscendTheme.Spacing.xSmall) {
                    ForEach(MogBattleRunStage.allCases, id: \.self) { stage in
                        MogBattleRunStageRow(
                            stage: stage,
                            state: runState(for: stage)
                        )
                    }
                }

                Text("This usually takes a moment. Don’t close the app while the matchup is running.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("mog-battle-processing-step")
    }

    @ViewBuilder
    private var resultStep: some View {
        if case .ready(let submission) = submissionPhase {
            MogBattleBattleResultView(
                submission: submission,
                reduceMotion: reduceMotion,
                onRunAgain: runBattle,
                onReplacePhotos: beginBattleFlow
            )
        } else {
            MogBattleResultPanel(
                title: "Result unavailable",
                message: "Start a new battle to generate another result.",
                symbol: "arrow.counterclockwise",
                tint: AIscendTheme.Colors.warning
            )
        }
    }

    private func runBattle() {
        guard !submissionPhase.isSubmitting else { return }
        battleTask?.cancel()
        battleTask = Task { await startBattle() }
    }

    @MainActor
    private func cancelBattle() {
        MogBattleDiagnostics.info("stage=battle_cancelled_by_user")
        battleTask?.cancel()
        battleTask = nil
        endBackgroundExecution()
        MogBattleLiveActivityController.shared.cancel()
        runStage = .preparing
        submissionPhase = .idle
        transition(to: .review)
        AIscendHaptics.softImpact()
    }

    private func beginBattleFlow() {
        battleTask?.cancel()
        battleTask = nil
        resetAll()
        isPresentingBattleFlow = true
        transition(to: .contender1)
        AIscendHaptics.softImpact()
    }

    private func dismissBattleFlow() {
        battleTask?.cancel()
        battleTask = nil
        MogBattleLiveActivityController.shared.cancel()
        isPresentingBattleFlow = false
        resetAll()
        flowStep = .intro
        AIscendHaptics.softImpact()
    }

    private func advance(from slot: MogBattleParticipantSlot) {
        guard phase(for: slot).isReady else {
            AIscendHaptics.warning()
            return
        }

        submissionPhase = .idle
        transition(to: slot == .person1 ? .contender2 : .review)
        AIscendHaptics.softImpact()
    }

    private func goBack() {
        switch flowStep {
        case .intro:
            break
        case .contender1:
            transition(to: .intro)
        case .contender2:
            transition(to: .contender1)
        case .review:
            submissionPhase = .idle
            transition(to: .contender2)
        case .processing:
            break
        case .results:
            beginBattleFlow()
        }
    }

    private func transition(to step: MogBattleFlowStep) {
        if reduceMotion {
            flowStep = step
        } else {
            withAnimation(.easeInOut(duration: 0.24)) {
                flowStep = step
            }
        }

        UIAccessibility.post(notification: .screenChanged, argument: step.title)
    }

    private func phase(for slot: MogBattleParticipantSlot) -> MogBattleUploadPhase {
        switch slot {
        case .person1:
            person1Phase
        case .person2:
            person2Phase
        }
    }

    private func runState(for stage: MogBattleRunStage) -> MogBattleRunStageVisualState {
        guard let currentIndex = MogBattleRunStage.allCases.firstIndex(of: runStage),
              let stageIndex = MogBattleRunStage.allCases.firstIndex(of: stage) else {
            return .pending
        }

        if stageIndex < currentIndex {
            return .complete
        }

        return stageIndex == currentIndex ? .active : .pending
    }

    @MainActor
    private func importPickerItem(_ item: PhotosPickerItem, for slot: MogBattleParticipantSlot) async {
        MogBattleDiagnostics.info("stage=photo_picker_started slot=\(slot.rawValue)")
        setPhase(.loading, for: slot)
        submissionPhase = .idle

        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                throw MogBattleImageValidationError.unavailable
            }

            MogBattleDiagnostics.info("stage=photo_picker_loaded slot=\(slot.rawValue) bytes=\(data.count)")
            await importImageData(data, fileName: "\(slot.rawValue).jpg", for: slot)
        } catch {
            MogBattleDiagnostics.error("photo_picker_failed slot=\(slot.rawValue)", error: error)
            setSelection(nil, for: slot)
            setPhase(.failed(MogBattleImageValidationError.message(for: error)), for: slot)
            AIscendHaptics.error()
        }
    }

    @MainActor
    private func importImageData(_ data: Data, fileName: String, for slot: MogBattleParticipantSlot) async {
        MogBattleDiagnostics.info("stage=image_validation_started slot=\(slot.rawValue) bytes=\(data.count)")
        setPhase(.validating, for: slot)
        submissionPhase = .idle

        do {
            let selection = try await MogBattleImageValidator().selection(from: data, fileName: fileName)
            setSelection(selection, for: slot)
            setPhase(.ready(faceCount: selection.faceCount), for: slot)
            MogBattleDiagnostics.info(
                "stage=image_validation_completed slot=\(slot.rawValue) width=\(Int(selection.image.size.width)) height=\(Int(selection.image.size.height)) output_bytes=\(selection.imageData.count) face_count=\(selection.faceCount)"
            )
            AIscendHaptics.softImpact()

            let expectedStep: MogBattleFlowStep = slot == .person1 ? .contender1 : .contender2
            if flowStep == expectedStep {
                if !reduceMotion {
                    try? await Task.sleep(nanoseconds: 220_000_000)
                }

                guard flowStep == expectedStep, phase(for: slot).isReady else {
                    return
                }

                advance(from: slot)
            }
        } catch {
            MogBattleDiagnostics.error("image_validation_failed slot=\(slot.rawValue)", error: error)
            setSelection(nil, for: slot)
            setPhase(.failed(MogBattleImageValidationError.message(for: error)), for: slot)
            AIscendHaptics.warning()
        }
    }

    @MainActor
    private func startBattle() async {
        MogBattleDiagnostics.info("stage=battle_start_requested")
        guard !submissionPhase.isSubmitting else {
            MogBattleDiagnostics.info("stage=battle_start_ignored reason=already_submitting")
            return
        }
        submissionPhase = .idle

        guard AIScendPremiumAccessPolicy.canAccess(
            .mogBattleGeneration,
            isPremium: premiumAccessManager.isPremium
        ) else {
            premiumPresentation = PaywallRouter.shared.makePresentation(
                feature: .mogBattleGeneration,
                placement: .mogBattleReview,
                source: "mog_battle_review"
            )
            return
        }

        // Both photos go to AIscend's backend; ask before uploading.
        guard ScanFaceDataConsentStore.hasValidConsent(for: nil) else {
            isShowingAIConsent = true
            return
        }

        let selections: (MogBattleImageSelection, MogBattleImageSelection)
        do {
            selections = try MogBattleImagePairValidator.validate(
                person1: person1Selection,
                person2: person2Selection
            )
        } catch let error as MogBattleImageValidationError {
            MogBattleDiagnostics.error("pair_validation_failed", error: error)
            switch error {
            case .noImageUploaded(let title) where title == "Person 1":
                person1Phase = .failed(error.localizedDescription)
                transition(to: .contender1)
            case .noImageUploaded(let title) where title == "Person 2":
                person2Phase = .failed(error.localizedDescription)
                transition(to: .contender2)
            default:
                submissionPhase = .failed(error.localizedDescription)
                transition(to: .review)
            }
            AIscendHaptics.warning()
            return
        } catch {
            MogBattleDiagnostics.error("pair_validation_failed", error: error)
            submissionPhase = .failed("Both photos need a confirmed face before the battle starts.")
            transition(to: .review)
            AIscendHaptics.warning()
            return
        }

        guard person1Phase.isReady, person2Phase.isReady else {
            MogBattleDiagnostics.warning("stage=pair_validation_failed reason=phase_not_ready")
            submissionPhase = .failed("Both photos need a confirmed face before the battle starts.")
            transition(to: .review)
            AIscendHaptics.warning()
            return
        }

        runStage = .preparing
        submissionPhase = .submitting
        transition(to: .processing)
        MogBattleLiveActivityController.shared.start()
        promptForNotificationsIfNeeded()
        defer {
            endBackgroundExecution()
            // No-op once the battle has already finished or failed.
            MogBattleLiveActivityController.shared.cancel()
        }

        do {
            let authContext = await MogBattleAuthContext.current(sessionUser: session.user)
            MogBattleDiagnostics.info(
                "stage=auth_resolved has_user_id=\(authContext.userId?.isEmpty == false) has_auth_token=\(authContext.authToken?.isEmpty == false) person1_bytes=\(selections.0.imageData.count) person2_bytes=\(selections.1.imageData.count)"
            )
            let request = MogBattleScanRequest(
                person1_image: selections.0.imageData,
                person2_image: selections.1.imageData,
                userId: authContext.userId,
                authToken: authContext.authToken
            )
            let submission = try await submitMogBattleScan(request) { stage in
                await MainActor.run {
                    guard !Task.isCancelled else { return }
                    MogBattleDiagnostics.info("stage=battle_progress value=\(stage.rawValue)")
                    runStage = stage
                    MogBattleLiveActivityController.shared.update(for: stage)
                }
            }
            // The user cancelled (or started over) while the request was in flight.
            guard !Task.isCancelled else { return }
            runStage = .revealing
            if !reduceMotion {
                try? await Task.sleep(nanoseconds: 260_000_000)
            }
            if let ratioResult = submission.result.ratioBattleResult {
                activeRatioBattle = await battleStore.cacheCompletedBattle(
                    id: submission.requestID,
                    result: ratioResult,
                    personAPhotoData: selections.0.imageData,
                    personBPhotoData: selections.1.imageData
                )
            } else {
                activeRatioBattle = nil
            }
            guard !Task.isCancelled else { return }
            submissionPhase = .ready(submission)
            MogBattleLiveActivityController.shared.finish(succeeded: true)
            MogBattleDiagnostics.info("stage=battle_completed request_id=\(submission.requestID)")
            transition(to: .results)
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else {
                MogBattleDiagnostics.info("stage=battle_submission_cancelled")
                return
            }
            MogBattleDiagnostics.error("battle_submission_failed", error: error)
            MogBattleLiveActivityController.shared.finish(succeeded: false)
            if case .photoRejected(let slot, _, _) = error as? MogBattleSubmissionError {
                // Send the user straight to the photo that needs replacing, with the
                // reason shown on that contender's step.
                submissionPhase = .idle
                setPhase(.failed(MogBattleSubmissionError.message(for: error)), for: slot)
                transition(to: slot == .person1 ? .contender1 : .contender2)
                AIscendHaptics.warning()
                return
            }
            submissionPhase = .failed(MogBattleSubmissionError.message(for: error))
            transition(to: .review)
            AIscendHaptics.error()
        }
    }

    /// Every battle asks until notifications are on, so the "verdict is in" alert can reach them.
    @MainActor
    private func promptForNotificationsIfNeeded() {
        Task { @MainActor in
            guard await ScanNotificationPromptPolicy.shouldPrompt(), submissionPhase.isSubmitting else { return }
            showingNotificationPrompt = true
        }
    }

    @MainActor
    private func beginBackgroundExecutionIfNeeded() {
        guard backgroundTaskID == .invalid else { return }
        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "AIscendMogBattle") {
            Task { @MainActor in
                // Do not cancel the underlying request when the lease expires.
                // URLSession can deliver its completion when the app resumes.
                endBackgroundExecution()
            }
        }
    }

    @MainActor
    private func endBackgroundExecution() {
        guard backgroundTaskID != .invalid else { return }
        let taskID = backgroundTaskID
        backgroundTaskID = .invalid
        UIApplication.shared.endBackgroundTask(taskID)
    }

    private func selectionBinding(for slot: MogBattleParticipantSlot) -> Binding<MogBattleImageSelection?> {
        Binding {
            switch slot {
            case .person1:
                person1Selection
            case .person2:
                person2Selection
            }
        } set: { newValue in
            setSelection(newValue, for: slot)
        }
    }

    private func selection(for slot: MogBattleParticipantSlot) -> MogBattleImageSelection? {
        switch slot {
        case .person1:
            person1Selection
        case .person2:
            person2Selection
        }
    }

    private func phaseBinding(for slot: MogBattleParticipantSlot) -> Binding<MogBattleUploadPhase> {
        Binding {
            switch slot {
            case .person1:
                person1Phase
            case .person2:
                person2Phase
            }
        } set: { newValue in
            setPhase(newValue, for: slot)
        }
    }

    private func dropTargetBinding(for slot: MogBattleParticipantSlot) -> Binding<Bool> {
        Binding {
            switch slot {
            case .person1:
                isPerson1DropTargeted
            case .person2:
                isPerson2DropTargeted
            }
        } set: { newValue in
            switch slot {
            case .person1:
                isPerson1DropTargeted = newValue
            case .person2:
                isPerson2DropTargeted = newValue
            }
        }
    }

    private func setSelection(_ selection: MogBattleImageSelection?, for slot: MogBattleParticipantSlot) {
        switch slot {
        case .person1:
            person1Selection = selection
        case .person2:
            person2Selection = selection
        }
    }

    private func setPhase(_ phase: MogBattleUploadPhase, for slot: MogBattleParticipantSlot) {
        switch slot {
        case .person1:
            person1Phase = phase
        case .person2:
            person2Phase = phase
        }
    }

    private func reset(_ slot: MogBattleParticipantSlot) {
        setSelection(nil, for: slot)
        setPhase(.idle, for: slot)
        submissionPhase = .idle
    }

    private func resetAll() {
        person1Selection = nil
        person2Selection = nil
        person1Phase = .idle
        person2Phase = .idle
        submissionPhase = .idle
        runStage = .preparing
        activeRatioBattle = nil
    }
}

extension MogBattleView where Chrome == EmptyView {
    @MainActor
    init(
        session: AuthSessionStore,
        initialBattleID: String? = nil,
        battleStore: RatioBattleResultStore? = nil
    ) {
        self.init(
            session: session,
            showsBackdrop: true,
            initialBattleID: initialBattleID,
            battleStore: battleStore
        ) {
            EmptyView()
        }
    }
}

private struct MogBattleUploadCard: View {
    let slot: MogBattleParticipantSlot
    @Binding var selection: MogBattleImageSelection?
    @Binding var phase: MogBattleUploadPhase
    @Binding var isDropTargeted: Bool
    let onPickedItem: (PhotosPickerItem) -> Void
    let onDroppedData: (Data) -> Void
    let onRemove: () -> Void

    @State private var pickerItem: PhotosPickerItem?

    private let acceptedTypes: [UTType] = [.image, .jpeg, .png, .heic]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            header
            uploadSurface

            if let errorMessage = phase.errorMessage {
                MogBattleInlineMessage(
                    message: errorMessage,
                    symbol: "exclamationmark.circle.fill",
                    tint: AIscendTheme.Colors.error
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            } else {
                statusLine
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .animation(.easeOut(duration: 0.18), value: phase)
        .onChange(of: pickerItem) { _, newItem in
            guard let newItem else {
                return
            }

            onPickedItem(newItem)
            pickerItem = nil
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mog-battle-\(slot.rawValue)-upload-card")
    }

    private var header: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Text(slot.shortTitle)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.black)
                .frame(width: 34, height: 34)
                .background(Circle().fill(slot.accent))

            VStack(alignment: .leading, spacing: 2) {
                Text(slot.title)
                    .aiscendTextStyle(.cardTitle)

                Text(slot.subtitle)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var uploadSurface: some View {
        if let selection {
            previewSurface(selection)
        } else {
            PhotosPicker(selection: $pickerItem, matching: .images) {
                placeholderSurface
            }
            .buttonStyle(.plain)
            .disabled(phase.isWorking)
        }
    }

    private var placeholderSurface: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .fill(surfaceFill)

            scanInstructionPill
                .padding(AIscendTheme.Spacing.medium)

            VStack(spacing: AIscendTheme.Spacing.medium) {
                Image(systemName: "photo.badge.plus")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(slot.accent)
                    .frame(width: 74, height: 74)
                    .background(Circle().fill(Color.white.opacity(0.08)))
                    .overlay(Circle().stroke(Color.white.opacity(0.12), lineWidth: 1))

                VStack(spacing: AIscendTheme.Spacing.xxSmall) {
                    Text("Choose scan photo")
                        .aiscendTextStyle(.buttonLabel, color: AIscendTheme.Colors.textPrimary)
                    Text("Face check runs before the battle starts")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }
            }
            .padding(AIscendTheme.Spacing.large)
            .padding(.top, AIscendTheme.Spacing.large)

            if phase.isWorking {
                workingOverlay
            }
        }
        .frame(minHeight: 340)
        .contentShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous))
        .overlay(surfaceBorder)
        .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous))
        .onDrop(of: acceptedTypes.map(\.identifier), isTargeted: $isDropTargeted) { providers in
            handleDrop(providers)
        }
    }

    private func previewSurface(_ selection: MogBattleImageSelection) -> some View {
        ZStack(alignment: .bottom) {
            Image(uiImage: selection.image)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()

            LinearGradient(
                colors: [
                    .clear,
                    Color.black.opacity(0.18),
                    Color.black.opacity(0.78)
                ],
                startPoint: .center,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack {
                    MogBattleBadge(title: phase.statusTitle, symbol: "checkmark.seal.fill")
                    Spacer(minLength: 0)
                    controlButtons
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(selection.fileName)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                    Text(selection.mimeType)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }
            }
            .padding(AIscendTheme.Spacing.medium)

            if phase.isWorking {
                workingOverlay
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(ScanPhotoLayout.portraitAspectRatio, contentMode: .fit)
        .overlay(alignment: .topLeading) {
            scanInstructionPill
                .padding(AIscendTheme.Spacing.medium)
        }
        .frame(minHeight: 340)
        .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous))
        .overlay(surfaceBorder)
        .onDrop(of: acceptedTypes.map(\.identifier), isTargeted: $isDropTargeted) { providers in
            handleDrop(providers)
        }
    }

    private var controlButtons: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            PhotosPicker(selection: $pickerItem, matching: .images) {
                Image(systemName: "arrow.triangle.2.circlepath.camera")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.black.opacity(0.48)))
                    .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(phase.isWorking)
            .accessibilityLabel("Replace \(slot.title) image")

            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.black.opacity(0.48)))
                    .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(phase.isWorking)
            .accessibilityLabel("Remove \(slot.title) image")
        }
    }

    private var statusLine: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: statusSymbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(statusTint)

            Text(phase.statusTitle)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("mog-battle-\(slot.rawValue)-status")
    }

    private var scanInstructionPill: some View {
        HStack(spacing: 6) {
            Image(systemName: phase.isReady ? "checkmark.circle.fill" : "viewfinder.circle.fill")
                .font(.system(size: 11, weight: .bold))
            Text(phase.isReady ? "Face locked" : "Align one face")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Capsule(style: .continuous).fill(Color.black.opacity(0.38)))
        .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
    }

    private var workingOverlay: some View {
        ZStack {
            Color.black.opacity(0.52)

            VStack(spacing: AIscendTheme.Spacing.small) {
                SwiftUI.ProgressView()
                    .tint(AIscendTheme.Colors.textPrimary)

                Text(phase.statusTitle)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.black.opacity(0.44))
            )
        }
    }

    private var surfaceFill: LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(isDropTargeted ? 0.14 : 0.08),
                AIscendTheme.Colors.surfaceMuted.opacity(0.94),
                Color.black.opacity(0.20)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var surfaceBorder: some View {
        RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
            .stroke(
                LinearGradient(
                    colors: [
                        isDropTargeted ? slot.accent.opacity(0.88) : Color.white.opacity(0.18),
                        Color.white.opacity(0.06),
                        slot.accent.opacity(phase.isReady ? 0.36 : 0.12)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: isDropTargeted ? 1.4 : 1
            )
    }

    private var statusSymbol: String {
        switch phase {
        case .idle:
            "circle"
        case .loading, .validating:
            "hourglass"
        case .ready:
            "checkmark.circle.fill"
        case .failed:
            "exclamationmark.circle.fill"
        }
    }

    private var statusTint: Color {
        switch phase {
        case .idle, .loading, .validating:
            AIscendTheme.Colors.textMuted
        case .ready:
            AIscendTheme.Colors.success
        case .failed:
            AIscendTheme.Colors.error
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let match = firstImageProvider(in: providers) else {
            phase = .failed("That file is not a supported image.")
            return false
        }

        phase = .loading
        match.provider.loadDataRepresentation(forTypeIdentifier: match.type.identifier) { data, error in
            DispatchQueue.main.async {
                if let data {
                    onDroppedData(data)
                } else {
                    phase = .failed(MogBattleImageValidationError.message(for: error ?? MogBattleImageValidationError.unavailable))
                }
            }
        }

        return true
    }

    private func firstImageProvider(in providers: [NSItemProvider]) -> (provider: NSItemProvider, type: UTType)? {
        for provider in providers {
            for type in acceptedTypes where provider.hasItemConformingToTypeIdentifier(type.identifier) {
                return (provider, type)
            }
        }

        return nil
    }
}

private struct MogBattleCaptureValidationOverlay: View {
    var body: some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()

            VStack(spacing: AIscendTheme.Spacing.medium) {
                SwiftUI.ProgressView()
                    .tint(AIscendTheme.Colors.accentGlow)
                    .scaleEffect(1.18)

                VStack(spacing: AIscendTheme.Spacing.xxSmall) {
                    Text("Checking photo")
                        .aiscendTextStyle(.cardTitle)
                    Text("Running the same single-face check used by the regular scan preview.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(AIscendTheme.Spacing.large)
            .frame(maxWidth: 320)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .fill(AIscendTheme.Colors.elevatedSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.26), lineWidth: 1)
            )
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Checking photo for exactly one face")
    }
}

private struct MogBattleMatchupPreview: View {
    let person1: MogBattleImageSelection
    let person2: MogBattleImageSelection
    let onChange: (MogBattleParticipantSlot) -> Void

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            portrait(selection: person1, slot: .person1)
            portrait(selection: person2, slot: .person2)
        }
        .overlay {
            MogBattleVSMedallion(isLive: false, reduceMotion: true)
                .scaleEffect(0.62)
                .allowsHitTesting(false)
        }
        .accessibilityIdentifier("mog-battle-stacked-review")
    }

    private func portrait(selection: MogBattleImageSelection, slot: MogBattleParticipantSlot) -> some View {
        let passed = selection.faceCount == 1 && selection.isFrontFacing

        return Button {
            onChange(slot)
        } label: {
            Color.clear
                .aspectRatio(ScanPhotoLayout.portraitAspectRatio, contentMode: .fit)
                .overlay {
                    Image(uiImage: selection.image)
                        .resizable()
                        .scaledToFill()
                }
                .overlay {
                    LinearGradient(
                        colors: [.clear, .clear, Color.black.opacity(0.7)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
                .overlay(alignment: .topTrailing) {
                    Image(systemName: passed ? "checkmark.seal.fill" : "exclamationmark.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, passed ? AIscendTheme.Colors.success : AIscendTheme.Colors.error)
                        .padding(AIscendTheme.Spacing.xSmall)
                }
                .overlay(alignment: .bottomLeading) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(slot.accent)
                            .frame(width: 7, height: 7)
                        Text(slot.title)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                        Spacer(minLength: 0)
                        Text("Change")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    }
                    .padding(AIscendTheme.Spacing.small)
                }
                .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                        .stroke(passed ? Color.white.opacity(0.12) : AIscendTheme.Colors.error.opacity(0.6), lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityLabel("\(slot.title), \(passed ? "face check passed" : "face check failed")")
        .accessibilityHint("Choose a different photo")
    }
}

/// Two empty contender frames facing off — shows what the feature does before any copy does.
private struct MogBattleIntroArena: View {
    var body: some View {
        HStack(spacing: 0) {
            slot(.person1)
            versus
                .zIndex(1)
                .padding(.horizontal, -18)
            slot(.person2)
        }
        .frame(maxWidth: .infinity)
    }

    private var versus: some View {
        Text("VS")
            .font(.system(size: 17, weight: .black, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .frame(width: 50, height: 50)
            .background(Circle().fill(AIscendTheme.Colors.appBackground))
            .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.35), radius: 10, y: 4)
    }

    private func slot(_ slot: MogBattleParticipantSlot) -> some View {
        let shape = RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)

        return VStack(spacing: AIscendTheme.Spacing.small) {
            Spacer(minLength: 0)
            Image(systemName: "person.fill")
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(slot.accent.opacity(0.55))
            Spacer(minLength: 0)
            Text(slot.contenderTitle)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.vertical, AIscendTheme.Spacing.medium)
        .frame(maxWidth: .infinity)
        .aspectRatio(0.82, contentMode: .fit)
        .background(
            shape.fill(
                LinearGradient(
                    colors: [slot.accent.opacity(0.16), Color.white.opacity(0.03)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        )
        .overlay(shape.strokeBorder(slot.accent.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [5, 5])))
    }
}

private struct MogBattleIntroSteps: View {
    private let steps = ["Add two photos", "Face check", "Get the verdict"]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, title in
                    step(index + 1, title)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, title in
                    step(index + 1, title)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func step(_ number: Int, _ title: String) -> some View {
        HStack(spacing: 6) {
            Text("\(number)")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .frame(width: 20, height: 20)
                .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.28)))
            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .lineLimit(1)
                .fixedSize()
        }
    }
}

private struct MogBattlePhotoTips: View {
    let accent: Color

    private let tips: [(title: String, symbol: String)] = [
        ("One person", "person.fill.checkmark"),
        ("Face forward", "viewfinder"),
        ("Even lighting", "sun.max.fill")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("Photo checklist")
                .aiscendTextStyle(.cardTitle)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    ForEach(tips, id: \.title) { tip in
                        tipView(tip)
                    }
                }

                VStack(spacing: AIscendTheme.Spacing.xSmall) {
                    ForEach(tips, id: \.title) { tip in
                        tipView(tip)
                    }
                }
            }
        }
    }

    private func tipView(_ tip: (title: String, symbol: String)) -> some View {
        HStack(spacing: 7) {
            Image(systemName: tip.symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(accent)

            Text(tip.title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                .fill(accent.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                .stroke(accent.opacity(0.16), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }
}

private struct MogBattleRunStageRow: View {
    let stage: MogBattleRunStage
    let state: MogBattleRunStageVisualState

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(symbolColor)
                .frame(width: 32, height: 32)
                .background(Circle().fill(symbolColor.opacity(0.14)))

            Text(stage.title)
                .aiscendTextStyle(.secondaryBody, color: textColor)

            Spacer(minLength: 0)

            if state == .active {
                SwiftUI.ProgressView()
                    .controlSize(.small)
                    .tint(AIscendTheme.Colors.accentGlow)
            } else if state == .complete {
                Text("Done")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.success)
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                .fill(state == .active ? AIscendTheme.Colors.accentGlow.opacity(0.09) : Color.white.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                .stroke(state == .active ? AIscendTheme.Colors.accentGlow.opacity(0.22) : Color.white.opacity(0.07), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityValue(accessibilityState)
    }

    private var symbol: String {
        switch state {
        case .pending:
            "circle"
        case .active:
            "bolt.fill"
        case .complete:
            "checkmark"
        }
    }

    private var symbolColor: Color {
        switch state {
        case .pending:
            AIscendTheme.Colors.textMuted
        case .active:
            AIscendTheme.Colors.accentGlow
        case .complete:
            AIscendTheme.Colors.success
        }
    }

    private var textColor: Color {
        state == .pending ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary
    }

    private var accessibilityState: String {
        switch state {
        case .pending:
            "Pending"
        case .active:
            "In progress"
        case .complete:
            "Complete"
        }
    }
}

private enum MogBattleSubmissionPhase: Equatable {
    case idle
    case submitting
    case ready(MogBattleScanSubmission)
    case failed(String)

    var isSubmitting: Bool {
        if case .submitting = self {
            return true
        }

        return false
    }

    var hasFailed: Bool {
        if case .failed = self {
            return true
        }

        return false
    }
}

private struct AIScendCompactCircleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                Circle()
                    .fill(AIscendTheme.Colors.surfaceInteractive.opacity(configuration.isPressed ? 0.72 : 0.92))
            )
            .overlay(Circle().stroke(Color.white.opacity(0.14), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
    }
}

private struct MogBattleProgressRail: View {
    let activeStep: Int

    private let steps: [(title: String, symbol: String)] = [
        ("One", "person.crop.square"),
        ("Two", "person.crop.square.fill"),
        ("Confirm", "checkmark.shield.fill"),
        ("Result", "checkmark.seal.fill")
    ]

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xxSmall) {
            ForEach(steps.indices, id: \.self) { index in
                MogBattleProgressNode(
                    title: steps[index].title,
                    symbol: steps[index].symbol,
                    isActive: activeStep == index,
                    isComplete: activeStep > index
                )

                if index < steps.count - 1 {
                    Capsule(style: .continuous)
                        .fill(activeStep > index ? AIscendTheme.Colors.accentGlow.opacity(0.72) : Color.white.opacity(0.10))
                        .frame(minWidth: 8, maxWidth: .infinity)
                        .frame(height: 3)
                }
            }
        }
        .padding(AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.82))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct MogBattleProgressNode: View {
    let title: String
    let symbol: String
    let isActive: Bool
    let isComplete: Bool

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: isComplete ? "checkmark" : symbol)
                .font(.system(size: 12, weight: .black))
                .foregroundStyle(isActive || isComplete ? Color.black : AIscendTheme.Colors.textMuted)
                .frame(width: 30, height: 30)
                .background(
                    Circle()
                        .fill(isActive || isComplete ? AIscendTheme.Colors.accentGlow : Color.white.opacity(0.08))
                )
                .overlay(Circle().stroke(Color.white.opacity(isActive ? 0.26 : 0.10), lineWidth: 1))

            Text(title)
                .aiscendTextStyle(.caption, color: isActive || isComplete ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.76)
        }
        .frame(minWidth: 44, maxWidth: 64)
    }
}

private struct MogBattleVSMedallion: View {
    let isLive: Bool
    let reduceMotion: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            AIscendTheme.Colors.accentGlow.opacity(isLive ? 0.32 : 0.20),
                            AIscendTheme.Colors.accentCyan.opacity(0.16),
                            Color.white.opacity(0.05)
                        ],
                        center: .center,
                        startRadius: 4,
                        endRadius: 58
                    )
                )
                .frame(width: 86, height: 86)
                .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1))
                .shadow(color: AIscendTheme.Colors.accentGlow.opacity(isLive ? 0.20 : 0.08), radius: isLive ? 24 : 10)

            VStack(spacing: 0) {
                Text("VS")
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .minimumScaleFactor(0.8)

                Text(isLive ? "LIVE" : "BATTLE")
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .foregroundStyle(isLive ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)
                    .tracking(1.4)
            }
        }
        .scaleEffect(isLive && !reduceMotion ? 1.04 : 1)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: isLive)
        .accessibilityLabel(isLive ? "Battle running" : "Versus")
    }
}

private struct MogBattleLoadingPanel: View {
    let stage: MogBattleRunStage

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            SwiftUI.ProgressView()
                .tint(AIscendTheme.Colors.textPrimary)

            VStack(alignment: .leading, spacing: 2) {
                Text(stage.title)
                    .aiscendTextStyle(.cardTitle)
                Text(stage.detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            }

            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.62))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct MogBattleBattleResultView: View {
    let submission: MogBattleScanSubmission
    let reduceMotion: Bool
    let onRunAgain: () -> Void
    let onReplacePhotos: () -> Void

    @State private var isRevealed = false

    private var result: MogBattleResult {
        submission.result
    }

    private var sortedScores: [(key: String, value: Double)] {
        result.displayScores.sorted { lhs, rhs in
            lhs.key.localizedCaseInsensitiveCompare(rhs.key) == .orderedAscending
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            winnerBanner

            if !sortedScores.isEmpty {
                VStack(spacing: AIscendTheme.Spacing.xSmall) {
                    ForEach(sortedScores, id: \.key) { score in
                        MogBattleScoreRow(
                            title: score.key.mogBattleDisplayTitle,
                            value: score.value,
                            isWinner: isWinningScore(score.key)
                        )
                    }
                }
            }

            if let breakdownRows = breakdownRows, !breakdownRows.isEmpty {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    Text("Breakdown")
                        .aiscendTextStyle(.cardTitle)

                    ForEach(breakdownRows, id: \.title) { row in
                        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                            Text(row.title)
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                                .frame(width: 108, alignment: .leading)

                            Text(row.value)
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(AIscendTheme.Spacing.small)
                .background(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                        .fill(Color.white.opacity(0.055))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                        .stroke(Color.white.opacity(0.10), lineWidth: 1)
                )
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    resultActionButtons
                }

                VStack(spacing: AIscendTheme.Spacing.small) {
                    resultActionButtons
                }
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(AIscendTheme.Colors.success.opacity(0.09))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(AIscendTheme.Colors.success.opacity(0.20), lineWidth: 1)
        )
        .opacity(isRevealed || reduceMotion ? 1 : 0)
        .offset(y: isRevealed || reduceMotion ? 0 : 12)
        .onAppear {
            guard !reduceMotion else {
                isRevealed = true
                return
            }

            withAnimation(.spring(response: 0.46, dampingFraction: 0.82)) {
                isRevealed = true
            }
        }
        .accessibilityIdentifier("mog-battle-result-panel")
    }

    @ViewBuilder
    private var resultActionButtons: some View {
        Button(action: onRunAgain) {
            AIscendButtonLabel(title: "Rematch", leadingSymbol: "bolt.fill")
        }
        .buttonStyle(AIscendButtonStyle(variant: .primary))

        Button(action: onReplacePhotos) {
            AIscendButtonLabel(title: "New Battle", leadingSymbol: "arrow.triangle.2.circlepath.camera")
        }
        .buttonStyle(AIscendButtonStyle(variant: .secondary))
    }

    private var winnerBanner: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: "crown.fill")
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(Color.black)
                .frame(width: 40, height: 40)
                .background(Circle().fill(AIscendTheme.Colors.accentGlow))
                .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.25), radius: 18)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(winnerTitle)
                    .aiscendTextStyle(.sectionTitle)
                Text(summaryText)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.accentGlow.opacity(0.18),
                            AIscendTheme.Colors.accentCyan.opacity(0.08),
                            Color.white.opacity(0.04)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.24), lineWidth: 1)
        )
    }

    private var winnerTitle: String {
        switch result.winner.lowercased() {
        case "image_1", "person1", "person_1":
            "Image 1 wins"
        case "image_2", "person2", "person_2":
            "Image 2 wins"
        default:
            result.winner.mogBattleDisplayTitle
        }
    }

    private var summaryText: String {
        var parts: [String] = []

        if let scoreDifference = result.scoreDifference {
            parts.append("\(MogBattleNumberFormatter.score(abs(scoreDifference))) point difference")
        }

        if let confidence = result.confidence {
            parts.append("\(MogBattleNumberFormatter.percent(confidence)) confidence")
        }

        if parts.isEmpty {
            return "Comparison complete. Request \(submission.requestID.prefix(8)) finished successfully."
        }

        return parts.joined(separator: " · ")
    }

    private var breakdownRows: [(title: String, value: String)]? {
        guard case .object(let object) = result.comparisonBreakdown else {
            return nil
        }

        return object
            .sorted { lhs, rhs in
                lhs.key.localizedCaseInsensitiveCompare(rhs.key) == .orderedAscending
            }
            .compactMap { key, value in
                guard let displayValue = value.shortDisplayValue else {
                    return nil
                }

                return (key.mogBattleDisplayTitle, displayValue)
            }
            .prefix(6)
            .map { $0 }
    }

    private func isWinningScore(_ key: String) -> Bool {
        let normalizedKey = key.lowercased().replacingOccurrences(of: "-", with: "_")
        let normalizedWinner = result.winner.lowercased().replacingOccurrences(of: "-", with: "_")
        return normalizedKey == normalizedWinner
    }
}

private struct MogBattleScoreRow: View {
    let title: String
    let value: Double
    let isWinner: Bool

    private var progress: Double {
        if value <= 1 {
            return max(0, min(value, 1))
        }

        return max(0, min(value / 100, 1))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)

                if isWinner {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                }

                Spacer(minLength: 0)

                Text(MogBattleNumberFormatter.score(value))
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.10))

                    Capsule(style: .continuous)
                        .fill(isWinner ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.accentCyan.opacity(0.82))
                        .frame(width: max(8, proxy.size.width * progress))
                }
            }
            .frame(height: 7)
        }
        .padding(AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                .fill(isWinner ? AIscendTheme.Colors.accentGlow.opacity(0.11) : Color.white.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                .stroke(isWinner ? AIscendTheme.Colors.accentGlow.opacity(0.22) : Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}

private struct MogBattleResultPanel: View {
    let title: String
    let message: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(Circle().fill(tint.opacity(0.14)))

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(title)
                    .aiscendTextStyle(.cardTitle)
                Text(message)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(tint.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(tint.opacity(0.22), lineWidth: 1)
        )
    }
}

private struct MogBattleBadge: View {
    let title: String
    let symbol: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))

            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
        }
        .foregroundStyle(AIscendTheme.Colors.textPrimary)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(Color.white.opacity(0.08))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }
}

private struct MogBattleInlineMessage: View {
    let message: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .padding(.top, 1)

            Text(message)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                .fill(tint.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                .stroke(tint.opacity(0.22), lineWidth: 1)
        )
    }
}

private extension MogBattleUploadPhase {
    var isReady: Bool {
        if case .ready = self {
            return true
        }

        return false
    }
}

private extension String {
    var mogBattleDisplayTitle: String {
        let spaced = replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !spaced.isEmpty else {
            return self
        }

        return spaced
            .split(separator: " ")
            .map { word in
                let lower = word.lowercased()
                if lower == "url" || lower == "id" {
                    return lower.uppercased()
                }

                return lower.prefix(1).uppercased() + lower.dropFirst()
            }
            .joined(separator: " ")
    }
}
