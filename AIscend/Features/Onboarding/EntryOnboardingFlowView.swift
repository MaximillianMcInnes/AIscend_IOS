//
//  EntryOnboardingFlowView.swift
//  AIscend
//

import SwiftUI

enum EntryOnboardingGender: String, CaseIterable, Identifiable {
    case male = "Male"
    case female = "Female"
    case other = "Other"

    var id: String { rawValue }
}

struct EntryOnboardingDraft: Equatable {
    var gender: EntryOnboardingGender?
    var name = ""
    var referralCode = ""
    var age: Double = 18
    var heightFeet = 5
    var heightInches = 7
    var weightPounds = 150
    var usesMetricMeasurements = false
    var heightCentimeters = 170
    var weightKilograms = 68
    var goals: [AnalysisGoal] = []
    var celebrityPreferences: Set<EntryCelebrityPreference> = []
    var skippedCelebrityPreferences = false
    var dailyDedicationMinutes: Double = 15
    var lifestyle = RoutineLifestyleProfile()
    var notificationChoice: EntryNotificationChoice?
    var rating: Int = 0
    var hasShownRatingPrompt = false
}

enum EntryOnboardingNameValidator {
    private static let maxLength = 32
    private static let allowedPunctuation = CharacterSet(charactersIn: "-' ")
    private static let boundaryCharacters = CharacterSet(charactersIn: " -'")

    static func filtered(_ value: String) -> String {
        var result = ""
        var previousWasSeparator = false

        for scalar in value.unicodeScalars {
            guard CharacterSet.letters.contains(scalar) || allowedPunctuation.contains(scalar) else {
                continue
            }

            let isSeparator = scalar == " " || scalar == "-" || scalar == "'"
            if isSeparator && (result.isEmpty || previousWasSeparator) {
                continue
            }

            result.append(String(scalar))
            previousWasSeparator = isSeparator

            if result.count >= maxLength {
                break
            }
        }

        return result
    }

    static func normalized(_ value: String) -> String {
        filtered(value).trimmingCharacters(in: boundaryCharacters)
    }

    static func isValid(_ value: String) -> Bool {
        let cleanName = normalized(value)
        return cleanName.count >= 2
    }
}

enum EntryOnboardingPage: Int, CaseIterable, Identifiable {
    case gender
    case name
    case age
    case heightWeight
    case goals
    case celebrities
    case dedication
    case notifications
    case analysisAdvantage
    case results
    case confidence
    case blindspots
    case habits
    case rating
    case referral
    case faceScan
    case bestVersionScan
    case lifestyle
    case routineBuild

    var id: Int { rawValue }

    var progress: Double {
        Double(rawValue + 1) / Double(Self.allCases.count)
    }
}

struct EntryOnboardingFlowView: View {
    @Bindable var model: AppModel
    let session: AuthSessionStore

    @State private var pageIndex = 0
    @State private var pageDirection: EntryOnboardingPageDirection = .forward
    @State private var draft = EntryOnboardingDraft()
    @State private var showsRatingPrompt = false
    @State private var chromeAppeared = false
    @State private var routineBuildIsComplete = false
    @State private var faceScanCapture: EntryFaceScanCapture?
    @State private var bestVersionScanResponse: BestVersionScanResponse?

    private let pages = EntryOnboardingPage.allCases

    private var currentPage: EntryOnboardingPage {
        pages[min(pageIndex, pages.count - 1)]
    }

    private var canAdvance: Bool {
        canAdvance(from: currentPage)
    }

    private func canAdvance(from page: EntryOnboardingPage) -> Bool {
        switch page {
        case .gender:
            draft.gender != nil
        case .name:
            EntryOnboardingNameValidator.isValid(draft.name)
        case .goals:
            !draft.goals.isEmpty
        case .celebrities:
            true
        case .notifications:
            true
        case .lifestyle:
            draft.lifestyle.hasRequiredSchedule
        case .routineBuild:
            routineBuildIsComplete
        default:
            true
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let topInset: CGFloat = 18
            let pageTopInset = topInset + 46
            let footerBottomInset = max(geometry.safeAreaInsets.bottom + 10, 18)
            let pageBottomInset = showsFooter
                ? footerBottomInset + 112
                : max(geometry.safeAreaInsets.bottom + 18, 24)

            ZStack(alignment: .top) {
                EntryOnboardingBackdrop()

                ZStack {
                    pageView(for: currentPage)
                        .id(currentPage.id)
                        .padding(.top, pageTopInset)
                        .padding(.bottom, pageBottomInset)
                        .transition(pageTransition)
                }
                .animation(.smooth(duration: 0.32), value: pageIndex)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                topBar
                    .padding(.horizontal, 24)
                    .padding(.top, topInset)
                    .opacity(chromeAppeared ? 1 : 0)
                    .offset(y: chromeAppeared ? 0 : -14)
                    .animation(.spring(response: 0.52, dampingFraction: 0.86), value: chromeAppeared)

                if showsFooter {
                    footer
                        .padding(.horizontal, 24)
                        .padding(.bottom, footerBottomInset)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .opacity(chromeAppeared ? 1 : 0)
                        .offset(y: chromeAppeared ? 0 : 18)
                        .animation(.spring(response: 0.56, dampingFraction: 0.88).delay(0.08), value: chromeAppeared)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .ignoresSafeArea(edges: .bottom)
                }

                if showsRatingPrompt {
                    EntryRatingPrompt(
                        rating: $draft.rating,
                        onDismiss: {
                            withAnimation(.smooth(duration: 0.22)) {
                                showsRatingPrompt = false
                            }
                        }
                    )
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
                    .zIndex(10)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea(edges: .bottom)
        .preferredColorScheme(.dark)
        .onAppear {
            withAnimation(.spring(response: 0.52, dampingFraction: 0.86)) {
                chromeAppeared = true
            }
        }
    }

    private var pageTransition: AnyTransition {
        let insertionEdge: Edge = pageDirection == .forward ? .trailing : .leading
        let removalEdge: Edge = pageDirection == .forward ? .leading : .trailing

        return .asymmetric(
            insertion: .move(edge: insertionEdge).combined(with: .opacity),
            removal: .move(edge: removalEdge).combined(with: .opacity)
        )
    }

    private var showsFooter: Bool {
        currentPage != .gender && currentPage != .faceScan && currentPage != .bestVersionScan
    }

    private var topBar: some View {
        HStack(spacing: 20) {
            Button {
                EntryOnboardingHaptics.tap()
                moveBack()
            } label: {
                Image(systemName: "arrow.left")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 54, height: 54)
                    .background(Circle().fill(Color.white.opacity(0.08)))
                    .overlay(Circle().stroke(Color.white.opacity(0.08), lineWidth: 1))
            }
            .buttonStyle(EntryOnboardingTactileButtonStyle())
            .accessibilityLabel(pageIndex == 0 ? "Back to intro" : "Previous page")

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.18))

                    Capsule(style: .continuous)
                        .fill(EntryOnboardingStyle.primaryGradient)
                        .frame(width: geometry.size.width * currentPage.progress)
                        .shadow(
                            color: EntryOnboardingStyle.purpleSoft.opacity(0.30 + 0.45 * currentPage.progress),
                            radius: 8 + 18 * currentPage.progress,
                            x: 0,
                            y: 0
                        )
                        .animation(.smooth(duration: 0.28), value: currentPage.progress)
                }
            }
            .frame(height: 7)

            EntryOnboardingStagePill(
                step: pageIndex + 1,
                total: pages.count
            )
        }
        .frame(height: 54)
    }

    @ViewBuilder
    private func pageView(for page: EntryOnboardingPage) -> some View {
        switch page {
        case .gender:
            EntryGenderOnboardingPage(draft: $draft) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                    guard currentPage == .gender, draft.gender != nil else {
                        return
                    }

                    moveForward()
                }
            }
        case .name:
            EntryNameOnboardingPage(draft: $draft)
        case .age:
            EntryAgeOnboardingPage(draft: $draft)
        case .heightWeight:
            EntryHeightWeightOnboardingPage(draft: $draft)
        case .goals:
            EntryGoalsSelectionOnboardingPage(draft: $draft)
        case .celebrities:
            EntryCelebrityPreferenceOnboardingPage(draft: $draft)
        case .dedication:
            EntrySleepOnboardingPage(draft: $draft)
        case .notifications:
            EntryNotificationsOnboardingPage(draft: $draft)
        case .analysisAdvantage:
            EntryAIAdvantageOnboardingPage()
        case .results:
            EntryLongTermResultsPage()
        case .confidence:
            EntryConfidenceOnboardingPage()
        case .blindspots:
            EntryBlindspotsOnboardingPage()
        case .habits:
            EntryHabitImpactOnboardingPage()
        case .rating:
            EntryRatingOnboardingPage(
                rating: $draft.rating,
                showsRatingPrompt: $showsRatingPrompt
            )
        case .referral:
            EntryReferralOnboardingPage(draft: $draft)
        case .faceScan:
            EntryFaceScanOnboardingPage(
                initialCapture: faceScanCapture,
                onComplete: { capture in
                    faceScanCapture = capture
                    EntryOnboardingHaptics.success()
                    moveForward()
                }
            )
        case .bestVersionScan:
            EntryBestVersionScanOnboardingPage(
                capture: faceScanCapture,
                userImprovements: bestVersionImprovements,
                userGoals: bestVersionGoals,
                userLookmodels: bestVersionLookmodels,
                session: session,
                onComplete: { response in
                    bestVersionScanResponse = response
                    EntryOnboardingHaptics.success()
                    moveForward()
                },
                onSkip: {
                    EntryOnboardingHaptics.warning()
                    moveForward()
                },
                onRetakePhoto: {
                    moveBackToFaceScan()
                },
                onUploadDifferentImage: {
                    moveBackToFaceScan()
                }
            )
        case .lifestyle:
            EntryLifestyleOnboardingPage(lifestyle: $draft.lifestyle)
        case .routineBuild:
            EntryRoutineBuildOnboardingPage(
                dedicationMinutes: draft.dailyDedicationMinutes,
                goals: draft.goals,
                lifestyle: draft.lifestyle,
                isComplete: $routineBuildIsComplete
            )
        }
    }

    private var bestVersionImprovements: [String] {
        draft.goals.map(\.bestVersionImprovement)
    }

    private var bestVersionGoals: [String] {
        draft.goals.map(\.bestVersionGoal)
    }

    private var bestVersionLookmodels: [String] {
        draft.celebrityPreferences
            .sorted { lhs, rhs in
                let lhsIndex = EntryCelebrityPreference.allCases.firstIndex(of: lhs) ?? 0
                let rhsIndex = EntryCelebrityPreference.allCases.firstIndex(of: rhs) ?? 0
                return lhsIndex < rhsIndex
            }
            .map(\.title)
    }

    private var footer: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [
                    Color.black.opacity(0),
                    Color.black.opacity(0.88),
                    Color.black
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 86)

            Button {
                guard canAdvance else {
                    EntryOnboardingHaptics.warning()
                    return
                }

                if currentPage == .rating {
                    EntryOnboardingHaptics.success()
                } else {
                    EntryOnboardingHaptics.advance()
                }

                moveForward()
            } label: {
                VStack(spacing: 10) {
                    Text(footerHint)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(canAdvance ? 0.66 : 0.42))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.78)

                    EntryOnboardingPrimaryButtonLabel(
                        title: primaryButtonTitle,
                        isActive: canAdvance,
                        progress: currentPage.progress
                    )
                }
            }
            .buttonStyle(EntryOnboardingTactileButtonStyle())
            .accessibilityHint(canAdvance ? "Moves to the next onboarding stage" : "Choose an option to continue")
        }
    }

    private var primaryButtonTitle: String {
        switch currentPage {
        case .name:
            "Next"
        case .celebrities:
            draft.celebrityPreferences.isEmpty && !draft.skippedCelebrityPreferences ? "Skip references" : "Next"
        case .notifications:
            draft.notificationChoice == nil ? "Set later" : "Next"
        case .lifestyle:
            "Build routine"
        case .faceScan:
            "Submit head scan"
        case .routineBuild:
            routineBuildIsComplete ? "Continue to sign in" : "Building your plan"
        default:
            "Next"
        }
    }

    private var footerHint: String {
        switch currentPage {
        case .gender:
            "Used only to tune the scan and recommendations."
        case .name:
            "Enter your name to continue."
        case .goals:
            "Pick at least one priority so the plan has a direction."
        case .celebrities:
            "Optional taste signal. AIScend will never try to copy anyone."
        case .notifications:
            "Optional. Smart reminders can be enabled later."
        case .lifestyle:
            canAdvance ? "Your routine will use these exact times." : "Set wake, bed, start, and end times to continue."
        case .analysisAdvantage:
            "A stronger model stack makes every future scan more useful."
        case .faceScan:
            "One scan gives AIScend a starting point."
        case .routineBuild:
            "Your starter routine is being assembled from your choices."
        default:
            "A few quick signals make the first plan feel less generic."
        }
    }

    private func moveBack() {
        guard pageIndex > 0 else {
            withAnimation(.smooth(duration: 0.3)) {
                model.resetEntryIntro()
            }
            return
        }

        withAnimation(.smooth(duration: 0.25)) {
            pageDirection = .backward
            pageIndex -= 1
            showsRatingPrompt = false
        }

        EntryOnboardingHaptics.stage()
    }

    private func moveForward() {
        guard currentPage != .routineBuild else {
            withAnimation(.smooth(duration: 0.32)) {
                applyDraft()
                model.completeEntryOnboarding()
            }
            return
        }

        withAnimation(.smooth(duration: 0.25)) {
            applyLowFrictionDefaultsIfNeeded()
            pageDirection = .forward
            pageIndex += 1
        }

        EntryOnboardingHaptics.stage()
        showRatingPromptIfNeeded()
    }

    private func moveBackToFaceScan() {
        guard let faceScanIndex = pages.firstIndex(of: .faceScan) else {
            moveBack()
            return
        }

        withAnimation(.smooth(duration: 0.25)) {
            pageDirection = .backward
            pageIndex = faceScanIndex
            showsRatingPrompt = false
        }

        EntryOnboardingHaptics.stage()
    }

    private func showRatingPromptIfNeeded() {
        guard currentPage == .rating, !draft.hasShownRatingPrompt else {
            return
        }

        draft.hasShownRatingPrompt = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            guard currentPage == .rating else {
                return
            }

            EntryOnboardingHaptics.tap()
            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                showsRatingPrompt = true
            }
        }
    }

    private func applyDraft() {
        let trimmedName = EntryOnboardingNameValidator.normalized(draft.name)
        if !trimmedName.isEmpty {
            model.profile.name = trimmedName
        }

        if !draft.goals.isEmpty {
            model.analysisGoals = draft.goals
        }

        model.profile.lifestyle = draft.lifestyle
        if let wakeHour = draft.lifestyle.wakeUpHour, let wakeMinute = draft.lifestyle.wakeUpMinute {
            model.profile.wakeUpHour = wakeHour
            model.profile.wakeUpMinute = wakeMinute
        }
    }

    private func applyLowFrictionDefaultsIfNeeded() {
        switch currentPage {
        case .celebrities:
            if draft.celebrityPreferences.isEmpty {
                draft.skippedCelebrityPreferences = true
            }
        case .notifications:
            if draft.notificationChoice == nil {
                draft.notificationChoice = .skipped
            }
        default:
            break
        }
    }
}

private enum EntryOnboardingPageDirection {
    case forward
    case backward
}

private extension AnalysisGoal {
    var bestVersionImprovement: String {
        switch self {
        case .jawline:
            "jawline"
        case .skin:
            "skin clarity"
        case .eyes:
            "eye area"
        case .hair:
            "hair texture"
        case .symmetry:
            "facial harmony"
        case .overallAttractiveness:
            "facial harmony"
        }
    }

    var bestVersionGoal: String {
        switch self {
        case .jawline:
            "define lower-face structure while preserving my identity"
        case .skin:
            "look healthier with clearer skin"
        case .eyes:
            "look more rested and photogenic"
        case .hair:
            "improve grooming, hair shape, and facial framing"
        case .symmetry:
            "improve facial harmony"
        case .overallAttractiveness:
            "look like a high-fashion editorial version of myself"
        }
    }
}

private struct EntryOnboardingStagePill: View {
    let step: Int
    let total: Int

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                .frame(width: 13)

            Text("\(step)/\(max(total, 1))")
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
        }
        .frame(width: 90, height: 54)
        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.08)))
        .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .accessibilityLabel("Onboarding step \(step) of \(max(total, 1))")
    }
}

#Preview {
    EntryOnboardingFlowView(model: AppModel(), session: AuthSessionStore())
}
