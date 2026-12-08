//
//  EntryOnboardingFlowView.swift
//  AIscend
//

import SwiftUI

enum EntryOnboardingGender: String, CaseIterable, Codable, Identifiable {
    case male = "Male"
    case female = "Female"
    case other = "Other"

    var id: String { rawValue }
}

struct EntryOnboardingDraft: Codable, Equatable {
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
    var outcomeGoals: Set<EntryOutcomeGoal> = []
    var goals: [AnalysisGoal] = []
    var celebrityPreferences: Set<EntryCelebrityPreference> = []
    var skippedCelebrityPreferences = false
    var dailyDedicationMinutes: Double = 15
    var lifestyle = RoutineLifestyleProfile()
    var notificationChoice: EntryNotificationChoice?
    var behavioralContext = BehavioralContextPlan()
    var compoundUses: Set<EntryCompoundUse> = []
    var symmetryResult: SymmetryAnalysisResult?
}

extension EntryOnboardingDraft {
    /// Starts the height and weight rulers near a typical value for the chosen
    /// profile, in the units the person's region uses, so most people only nudge
    /// them. Leaves anything the person has already changed alone.
    mutating func applyTypicalBodyMetricsIfUntouched(usesMetric: Bool) {
        let factory = EntryOnboardingDraft()
        guard heightFeet == factory.heightFeet,
              heightInches == factory.heightInches,
              weightPounds == factory.weightPounds,
              heightCentimeters == factory.heightCentimeters,
              weightKilograms == factory.weightKilograms,
              usesMetricMeasurements == factory.usesMetricMeasurements
        else { return }

        usesMetricMeasurements = usesMetric
        switch gender {
        case .male:
            (heightFeet, heightInches, weightPounds) = (5, 10, 170)
            (heightCentimeters, weightKilograms) = (178, 77)
        case .female:
            (heightFeet, heightInches, weightPounds) = (5, 4, 140)
            (heightCentimeters, weightKilograms) = (163, 63)
        case .other, nil:
            break
        }
    }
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
    case growthIntro = 100
    case starterAction = 101
    case starterProgress = 102
    case outcomeGoals
    case outcomePlan
    case gender
    case name
    case age
    case heightWeight
    case skinLabsTour
    case protocolTrackerTour
    case ratingsTour
    case goals
    case celebrities
    case dedication
    case routineOpportunity
    case routineContextAnchor
    case routineFallback
    case notifications
    case analysisAdvantage
    case results
    case confidence
    case blindspots
    case habits
    case compoundUse
    case routineWakeTime
    case routineBedTime
    case routineWorkStart
    case routineWorkEnd
    case routineActiveDays
    case routineDayActivity
    case routineWorkout
    case routineMeals
    case routineBuild
    case faceScan
    case referral
    case valueReveal
    case symmetry = 1000
    case yourScore = 1002
    case yourPotential = 1003
    case potentialProjection = 1004
    case journeyStartsNow = 1005
    case appReview = 1001
    case firstSteps = 1006
    case haloEffect = 1007
    case everythingNeeded = 1008
    case meetCendi = 1009
    // Streamlined merges: one page each for gender/name/age, both goal pickers,
    // and the four routine times.
    case aboutYou = 1010
    case focusGoals = 1011
    case yourDay = 1012
    /// 3D face scan + landmark map, last step of "Your face" (face-tracking devices only).
    case faceMesh = 1013
    /// Optional free-text notes for Cendi, right before the plan is built.
    case cendiNotes = 1014
    /// The Best Self preview: right after `faceScan`, reusing the photo it just
    /// captured, before the final account hand-off.
    case bestVersion = 1015
    /// Fitness Cendi: how body fat, training and sleep show in the face, plus starting goals.
    case fitnessCendi = 1016
    /// The five pillars Cendi reads a scan through, taught before the first photo.
    case pillars = 1017
    /// Trusted-by stats, before/after results and reviews, after the plan builds.
    case socialProof = 1018

    var id: Int { rawValue }

    var progress: Double {
        Double(rawValue + 1) / Double(Self.allCases.count)
    }
}

struct EntryOnboardingFlowView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var model: AppModel
    let session: AuthSessionStore
    private let progressDefaults: UserDefaults

    @State private var pageIndex = 0
    @State private var pageDirection: EntryOnboardingPageDirection = .forward
    @State private var isPageTransitioning = false
    @State private var draft = EntryOnboardingDraft()
    @State private var chromeAppeared = false
    @AppStorage(AIscendSound.enabledDefaultsKey) private var soundsEnabled = true
    @State private var routineBuildIsComplete = false
    @State private var faceScanCapture: EntryFaceScanCapture?
    @State private var faceScanCanNavigateBackInternally = false
    @State private var faceScanBackRequest = 0
    @State private var showsTuningResults = false
    /// Set when the scan photo is accepted; the tuning screen then finishes its run.
    @State private var tuningFinished = false
    @State private var starterAction: GrowthAction?
    @State private var starterActionCompleted = false
    @State private var analysisAdvantageReady = false
    @State private var milestoneTransition: EntryOnboardingMilestone?
    @State private var milestoneTask: Task<Void, Never>?
    /// Moment pages lock Next until their typed copy and reveals have finished.
    @State private var momentAnimationFinished = false
    /// What the footer companion is acting out. One Cendi stays in the footer across pages.
    @State private var companionCue: CendiCue?
    /// Bumped to make the current moment page finish its typing and reveals at once.
    @State private var momentSkipRequest = 0
    /// Skipping unlocks 5 s into a moment page, so nobody taps straight past it.
    @State private var momentSkipUnlocked = false
    @State private var momentSkipLockTask: Task<Void, Never>?
    /// 0→1 over the timed lock, drawn as a fill on the locked Next button.
    @State private var lockFill: Double = 0
    /// Set by the score reveals once the number is on screen; Next waits for it.
    @State private var revealedPage: EntryOnboardingPage?
    /// Answer chip flying from a tapped row into the plan card.
    @State private var planFlight: EntryOnboardingPlanFlight?
    @State private var nextPlanSlotFrame: CGRect = .zero
    /// Chips that arrived by flight before their page was passed.
    @State private var landedPlanChipIDs: Set<String> = []
    /// Premium bought before sign-up; the purchase moves onto the account at sign-in (RevenueCat logIn + backend verify).
    @State private var socialProofPaywall: AIScendPremiumPaywallPresentation?

    /// Which journey this view runs, fixed for the life of the view.
    private let variant: EntryOnboardingVariant

    /// The full personalization journey ends with one concise value reveal.
    /// Legacy first-action pages remain decodable for saved progress, but are
    /// intentionally no longer part of the active signed-out experience.
    static let classicPages: [EntryOnboardingPage] = [
        // Cendi says hi before the first question.
        .meetCendi,
        .gender,
        .age,
        // Name third, so the first questions are quick taps.
        .name,
        .heightWeight,
        .outcomeGoals,
        .outcomePlan,
        .goals,
        .celebrities,
        .dedication,
        // Celebrate the start right before the first photo upload.
        .firstSteps,
        .symmetry,
        .yourScore,
        .yourPotential,
        .potentialProjection,
        .starterAction,
        .starterProgress,
        .notifications,
        .analysisAdvantage,
        .compoundUse,
        .routineWakeTime,
        .routineBedTime,
        .routineWorkStart,
        .routineWorkEnd,
        .everythingNeeded,
        .routineBuild,
        .referral,
        .valueReveal,
        // The face photo for the Best Self preview. It is pre-filled with the
        // symmetry baseline photo so the user never picks it twice.
        .faceScan,
        // Final step: the Best Self preview itself, right before account hand-off.
        .bestVersion,
        // Peak desire: right after seeing their Best Self, what Premium adds plus the offer before sign-in.
        .socialProof
    ]

    /// Same questions and order as `classicPages`; only Your day stays merged.
    /// Gender/name/age and the goal pages are back to one question per page.
    static let streamlinedPages: [EntryOnboardingPage] = [
        // Chapter 1: About you. Cendi already introduced himself in the welcome intro.
        .gender,
        .age,
        // Name third, so the first questions are quick taps.
        .name,
        .heightWeight,
        // Chapter 2: Your goals
        .outcomeGoals,
        .goals,
        .outcomePlan,
        .celebrities,
        // Fitness Cendi and the five pillars run after sign-in (Routine tab, first scan).
        .dedication,
        // Chapter 3: Your face. Why AIscend reads faces differently, right before the first photo.
        .analysisAdvantage,
        .firstSteps,
        .symmetry,
        .yourScore,
        // potentialProjection is classic-only: yourPotential already shows the same three numbers.
        .yourPotential,
        .faceMesh,
        // Chapter 4: Your routine
        .starterAction,
        .starterProgress,
        .compoundUse,
        .yourDay,
        // After Your day, so its example nudges use their own wake and bed times.
        .notifications,
        .cendiNotes,
        // Chapter 5: Your plan
        .everythingNeeded,
        .routineBuild,
        .referral,
        .valueReveal,
        .faceScan,
        // Final step: the Best Self preview itself, right before account hand-off.
        .bestVersion,
        // Peak desire: right after seeing their Best Self, what Premium adds plus the offer before sign-in.
        .socialProof
    ]

    static func pages(for variant: EntryOnboardingVariant) -> [EntryOnboardingPage] {
        switch variant {
        case .classic: classicPages
        // The 3D map shows the symmetry step's combined scan; with no mapped scan there's nothing to show (and never a second scan).
        case .streamlined: streamlinedPages.filter { $0 != .faceMesh || FaceMeshScan.lastCapture != nil }
        }
    }

    @MainActor
    static var activePages: [EntryOnboardingPage] {
        pages(for: .current)
    }

    private var pages: [EntryOnboardingPage] {
        Self.pages(for: variant)
    }

    private var isStreamlined: Bool {
        variant == .streamlined
    }

    init(
        model: AppModel,
        session: AuthSessionStore,
        progressDefaults: UserDefaults = .standard
    ) {
        self.model = model
        self.session = session
        self.progressDefaults = progressDefaults
        let variant = EntryOnboardingVariant.current
        self.variant = variant
        let pages = Self.pages(for: variant)

        if ProcessInfo.processInfo.arguments.contains("--uitest-entry-symmetry-result") {
            var previewDraft = EntryOnboardingDraft()
            previewDraft.symmetryResult = SymmetryAnalysisResult(
                score: 84.5,
                best_point: SymmetryAnalysisPoint(name: "Eye symmetry", score: 91),
                weakest_point: SymmetryAnalysisPoint(name: "Jaw symmetry", score: 72)
            )
            _draft = State(initialValue: previewDraft)
            _pageIndex = State(initialValue: pages.firstIndex(of: .symmetry) ?? 0)
            return
        }

        if ProcessInfo.processInfo.arguments.contains("--uitest-entry-value-reveal") {
            var previewDraft = EntryOnboardingDraft()
            previewDraft.name = "Alex"
            previewDraft.outcomeGoals = [.confidence, .appearance]
            previewDraft.goals = [.skin, .jawline]
            previewDraft.dailyDedicationMinutes = 15
            _draft = State(initialValue: previewDraft)
            _pageIndex = State(initialValue: pages.firstIndex(of: .valueReveal) ?? pages.count - 1)
            return
        }

        if let pageArgument = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("--uitest-entry-page=") }),
           let pageIndex = pages.firstIndex(where: { "--uitest-entry-page=\($0)" == pageArgument }) {
            var previewDraft = EntryOnboardingDraft()
            previewDraft.name = "Alex"
            previewDraft.outcomeGoals = [.confidence, .appearance]
            previewDraft.goals = [.skin, .jawline]
            previewDraft.lifestyle.wakeUpHour = 7
            previewDraft.lifestyle.wakeUpMinute = 0
            previewDraft.lifestyle.bedTimeHour = 23
            previewDraft.lifestyle.bedTimeMinute = 0
            // Score pages need a scan result to show anything in the sim.
            if [.yourScore, .yourPotential, .potentialProjection].contains(pages[pageIndex]) {
                previewDraft.symmetryResult = SymmetryAnalysisResult(
                    score: 71.3,
                    best_point: SymmetryAnalysisPoint(name: "Eye symmetry", score: 91),
                    weakest_point: SymmetryAnalysisPoint(name: "Jaw symmetry", score: 58)
                )
            }
            _draft = State(initialValue: previewDraft)
            _pageIndex = State(initialValue: pageIndex)
            return
        }

        guard let snapshot = EntryOnboardingProgressStore.load(defaults: progressDefaults) else {
            // Pre-selects the answer from the first-open "What do you want to change first?".
            if variant == .streamlined, let firstChange = FirstOpenSequence.firstChange() {
                var seeded = EntryOnboardingDraft()
                seeded.goals = [firstChange]
                _draft = State(initialValue: seeded)
            }
            return
        }

        // Restore by stable page ID, including journeys saved before the current page order.
        let restoredPage = Self.resumePage(for: snapshot.page, in: variant)
        let restoredIndex = restoredPage
            .flatMap { pages.firstIndex(of: $0) } ?? 0
        _pageIndex = State(initialValue: restoredIndex)
        if restoredPage == .faceScan || restoredPage == .bestVersion {
            _faceScanCapture = State(initialValue: PendingBestVersionOnboardingStore.load()?.capture)
        }
        _draft = State(initialValue: snapshot.restoringDraft())
        _starterAction = State(initialValue: snapshot.starterAction)
        _starterActionCompleted = State(initialValue: snapshot.starterActionCompleted)
        _routineBuildIsComplete = State(initialValue: snapshot.routineBuildIsComplete)
    }

    /// Maps a saved page onto the journey being run: retired pages move to their
    /// replacement, and pages that only exist in the other variant move to the
    /// page that asks the same question here.
    static func resumePage(
        for savedPage: EntryOnboardingPage?,
        in variant: EntryOnboardingVariant = .classic,
        supportsFaceMesh: Bool = FaceMeshScan.lastCapture != nil
    ) -> EntryOnboardingPage? {
        let page = retiredPageReplacement(for: savedPage)
        switch (variant, page) {
        case (.streamlined, .aboutYou), (.classic, .aboutYou), (.streamlined, .meetCendi):
            return .gender
        case (.streamlined, .focusGoals), (.classic, .focusGoals):
            return .outcomeGoals
        case (.streamlined, .routineWakeTime), (.streamlined, .routineBedTime),
             (.streamlined, .routineWorkStart), (.streamlined, .routineWorkEnd):
            return .yourDay
        case (.classic, .faceMesh):
            return .starterAction
        case (.streamlined, .faceMesh) where !supportsFaceMesh:
            return .starterAction
        case (.streamlined, .potentialProjection):
            return supportsFaceMesh ? .faceMesh : .starterAction
        case (.classic, .cendiNotes):
            return .everythingNeeded
        case (.classic, .yourDay):
            return .routineWakeTime
        default:
            return page
        }
    }

    private static func retiredPageReplacement(for savedPage: EntryOnboardingPage?) -> EntryOnboardingPage? {
        switch savedPage {
        case .skinLabsTour, .protocolTrackerTour, .ratingsTour:
            .symmetry
        case .habits, .confidence, .blindspots:
            .compoundUse
        case .journeyStartsNow:
            .starterAction
        case .routineActiveDays, .routineDayActivity, .routineWorkout, .routineMeals:
            .routineBuild
        case .growthIntro, .routineOpportunity, .routineContextAnchor,
             .routineFallback:
            .valueReveal
        case .appReview:
            .notifications
        // Moved to after sign-in.
        case .fitnessCendi, .haloEffect:
            .dedication
        case .pillars:
            .firstSteps
        default:
            savedPage
        }
    }

    private var flowProgress: Double {
        Double(pageIndex + 1) / Double(max(pages.count, 1))
    }

    private var currentPage: EntryOnboardingPage {
        pages[min(pageIndex, pages.count - 1)]
    }

    private var canAdvance: Bool {
        canAdvance(from: currentPage)
    }

    private func canAdvance(from page: EntryOnboardingPage) -> Bool {
        switch page {
        case .growthIntro:
            true
        case .starterAction:
            starterActionCompleted
        case .starterProgress:
            starterActionCompleted
        case .outcomeGoals:
            !draft.outcomeGoals.isEmpty
        case .outcomePlan:
            // A short watch of Cendi's demo first; the button fills as the lock runs down.
            !draft.outcomeGoals.isEmpty && momentSkipUnlocked
        case .gender:
            draft.gender != nil
        case .name:
            EntryOnboardingNameValidator.isValid(draft.name)
        case .aboutYou:
            draft.gender != nil && EntryOnboardingNameValidator.isValid(draft.name)
        case .focusGoals:
            !draft.outcomeGoals.isEmpty && !draft.goals.isEmpty
        case .yourDay:
            EntryRoutineTimeQuestion.allCases.allSatisfy { question in
                draft.lifestyle[keyPath: question.hourKeyPath] != nil
                    && draft.lifestyle[keyPath: question.minuteKeyPath] != nil
            }
        case .goals:
            !draft.goals.isEmpty
        case .celebrities:
            true
        case .notifications:
            true
        case .analysisAdvantage:
            analysisAdvantageReady
        case .routineOpportunity:
            draft.behavioralContext.opportunity != nil
                && (draft.behavioralContext.opportunity != .custom || !draft.behavioralContext.customOpportunity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        case .routineContextAnchor:
            draft.behavioralContext.anchor != nil
                && (draft.behavioralContext.anchor != .custom || !draft.behavioralContext.customAnchor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        case .routineFallback:
            draft.behavioralContext.fallback != nil
                && (draft.behavioralContext.fallback != .custom || !draft.behavioralContext.customFallback.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        case .routineWakeTime:
            draft.lifestyle.wakeUpHour != nil && draft.lifestyle.wakeUpMinute != nil
        case .routineBedTime:
            draft.lifestyle.bedTimeHour != nil && draft.lifestyle.bedTimeMinute != nil
        case .routineWorkStart:
            draft.lifestyle.workSchoolStartHour != nil && draft.lifestyle.workSchoolStartMinute != nil
        case .routineWorkEnd:
            draft.lifestyle.workSchoolEndHour != nil && draft.lifestyle.workSchoolEndMinute != nil
        case .routineActiveDays:
            !draft.lifestyle.activeDays.isEmpty
        case .routineBuild:
            routineBuildIsComplete
        case .firstSteps, .haloEffect, .everythingNeeded:
            momentAnimationFinished
        case .yourScore, .yourPotential:
            // Locked until the loader hands over and the result is on screen. Tagged by page,
            // so a late callback from the page being left can't unlock this one.
            revealedPage == page
        default:
            true
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let topInset: CGFloat = 10
            // Clear the progress row and the plan card so scrolled titles never slide under them.
            let pageTopInset = topInset + topChromeHeight + 16
            let footerBottomInset = max(geometry.safeAreaInsets.bottom + 10, 18)
            let pageBottomInset = showsFooter
                ? footerBottomInset + 132
                : max(geometry.safeAreaInsets.bottom + 18, 24)
            // Scrolled content fades out above the footer Cendi instead of being cut under him.
            let footerFade: CGFloat = showsFooter ? 32 : 0

            ZStack(alignment: .top) {
                EntryOnboardingBackdrop()

                if currentPage.showsMomentGlow {
                    EntryMomentAmbientGlow()
                        .transition(.opacity)
                }

                ZStack {
                    pageView(for: currentPage)
                        .id(currentPage.id)
                        // The top bar's sound switch covers Cendi's voice too.
                        .environment(\.showsCendiMuteBadge, false)
                        // The end of every list can scroll clear of the fade above the footer.
                        .contentMargins(.bottom, footerFade, for: .scrollContent)
                        .padding(.top, pageTopInset)
                        .padding(.bottom, pageBottomInset)
                        .transition(pageTransition)
                }
                // One screen at a time: the page fades out before a chapter break fades in,
                // and back in only once the break has gone.
                // Scoped to the opacity, so the page swap under the break never animates with it.
                .animation(.easeInOut(duration: 0.2).delay(milestoneTransition == nil ? 0.2 : 0)) {
                    $0.opacity(milestoneTransition == nil ? 1 : 0)
                }
                // Any tap on a moment page shows the rest of it at once.
                .simultaneousGesture(
                    TapGesture().onEnded { skipMomentAnimation() },
                    including: canSkipMoment ? .all : .subviews
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                // Scrolled content fades out under the progress row. The fade is long and
                // eased so a page's own full-screen glow melts into the backdrop instead of
                // stopping at a visible line under the heading.
                .mask {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: max(pageTopInset - 96, 0))
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0),
                                .init(color: .black.opacity(0.25), location: 0.45),
                                .init(color: .black.opacity(0.75), location: 0.8),
                                .init(color: .black, location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 96)
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: footerFade)
                        Color.clear.frame(height: showsFooter ? pageBottomInset : 0)
                    }
                    .ignoresSafeArea(edges: .bottom)
                }

                topBar
                    .padding(.horizontal, 20)
                    .padding(.top, topInset)
                    .opacity(chromeAppeared ? 1 : 0)
                    .offset(y: chromeAppeared ? 0 : -14)
                    .animation(reduceMotion ? nil : .spring(response: 0.52, dampingFraction: 0.86), value: chromeAppeared)

                if showsFooter {
                    footer
                        .padding(.horizontal, 24)
                        .padding(.bottom, footerBottomInset)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .opacity(chromeAppeared ? 1 : 0)
                        .offset(y: chromeAppeared ? 0 : 18)
                        .animation(reduceMotion ? nil : .spring(response: 0.56, dampingFraction: 0.88).delay(0.08), value: chromeAppeared)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .ignoresSafeArea(edges: .bottom)
                }

                if showsTuningResults {
                    EntryTuningResultsOnboardingView(isFinished: tuningFinished) {
                        guard currentPage == .faceScan, showsTuningResults else { return }
                        // Pause on "your plan is tuned", then straight to the Best Self preview
                        // (the next stage), with the account hand-off waiting after that.
                        moveForward()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
                            var transaction = Transaction()
                            transaction.disablesAnimations = true
                            withTransaction(transaction) { showsTuningResults = false }
                        }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 1.02)))
                        .zIndex(20)
                }

                if let milestoneTransition {
                    EntryOnboardingMilestoneTransition(milestone: milestoneTransition) {
                        finishMilestone(milestoneTransition)
                    }
                        // Waits for the page underneath to fade out, and leaves before it fades back.
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: reduceMotion ? 1 : 1.025))
                                .animation(.easeOut(duration: 0.28).delay(0.2)),
                            removal: .opacity.animation(.easeIn(duration: 0.2))
                        ))
                        .zIndex(30)
                }

                if let planFlight {
                    EntryOnboardingFlyingChip(flight: planFlight)
                        .zIndex(40)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .coordinateSpace(.named(EntryOnboardingPlanFlight.coordinateSpace))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea(edges: .bottom)
        .preferredColorScheme(.dark)
        .onAppear {
            if reduceMotion {
                chromeAppeared = true
            } else {
                withAnimation(.spring(response: 0.52, dampingFraction: 0.86)) {
                    chromeAppeared = true
                }
            }
            AnalyticsManager.trackOnboardingStarted()
            logOnboardingStep(.onboardingStepViewed, page: currentPage)
            companionCue = CendiCue(companionAct(for: currentPage))
            restartMomentSkipLock()
            // Reopened on Best Version after it already ran or was skipped: on to sign-in.
            if currentPage == .bestVersion,
               PendingBestVersionOnboardingStore.wasSkippedDuringOnboarding()
                || PendingBestVersionOnboardingStore.wasGeneratedDuringOnboarding() {
                completeJourney()
            }
        }
        .onChange(of: canAdvance) { wasReady, isReady in
            // The step just became complete: a nod for progress. Never a reaction to
            // which answer it was, and not on moment pages, which unlock themselves.
            guard !wasReady, isReady, isAnswerMilestone(currentPage), !currentPage.showsMomentGlow else { return }
            companionCue = CendiCue(.acknowledge)
        }
        .onChange(of: routineBuildIsComplete) { _, done in
            if done, currentPage == .routineBuild { companionCue = CendiCue(.acknowledge, then: .happiness) }
        }
        .aiscendScreen("onboarding")
        .onDisappear {
            milestoneTask?.cancel()
            milestoneTask = nil
            milestoneTransition = nil
            isPageTransitioning = false
            momentSkipLockTask?.cancel()
        }
        .fullScreenCover(item: $socialProofPaywall) { presentation in
            AIScendPremiumPaywallView(
                presentation: presentation,
                onDismiss: { socialProofPaywall = nil },
                onPurchase: { await PremiumAccessManager.shared.purchase(productID: $0) },
                onRestore: { await PremiumAccessManager.shared.restorePurchases() },
                onActivation: { _, _ in
                    socialProofPaywall = nil
                    moveForward()
                }
            )
        }
        .onChange(of: pageIndex) { _, _ in
            companionCue = CendiCue(companionAct(for: currentPage))
            momentAnimationFinished = false
            restartMomentSkipLock()
            saveProgress()
            logOnboardingStep(.onboardingStepViewed, page: currentPage)
        }
        .onChange(of: draft) { _, _ in
            saveProgress()
        }
        .onChange(of: starterAction) { _, _ in
            saveProgress()
        }
        .onChange(of: starterActionCompleted) { _, _ in
            saveProgress()
        }
        .onChange(of: routineBuildIsComplete) { _, _ in
            saveProgress()
        }
    }

    /// The footer companion stays settled on ordinary pages; only named moments act.
    private func companionAct(for page: EntryOnboardingPage) -> CendiAct {
        switch page {
        case .routineBuild:
            return .settle(.thoughtfulness)
        case .yourScore, .yourPotential, .potentialProjection, .valueReveal, .journeyStartsNow:
            return .settle(.attention)
        default:
            if page.showsMomentGlow { return .settle(.curiosity) }
            return .settle(.attention)
        }
    }

    /// React only when a real answer unlocks a question page. Optional choices,
    /// result reveals and timed story pages do not get a generic completion cheer.
    private func isAnswerMilestone(_ page: EntryOnboardingPage) -> Bool {
        switch page {
        case .gender, .name, .age, .heightWeight, .aboutYou,
             .outcomeGoals, .goals, .focusGoals, .yourDay,
             .routineWakeTime, .routineBedTime, .routineWorkStart, .routineWorkEnd,
             .routineActiveDays, .routineDayActivity, .routineWorkout, .routineMeals:
            true
        default:
            false
        }
    }

    private var pageTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .entryOnboardingBlurRise(forward: pageDirection == .forward)
    }

    private var showsFooter: Bool {
        currentPage != .gender
            && currentPage != .faceScan
            && currentPage != .symmetry
            && currentPage != .faceMesh
            && currentPage != .starterProgress
            && currentPage != .bestVersion
            && currentPage != .fitnessCendi
            && currentPage != .notifications // its own Enable / Not now buttons decide and advance
    }

    /// Progress row (30), plus gap (10) and plan card (82) when the card shows.
    private var topChromeHeight: CGFloat {
        showsPlanCard ? 122 : 30
    }

    private var topBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    EntryOnboardingHaptics.tap()
                    if currentPage == .faceScan, faceScanCanNavigateBackInternally {
                        faceScanBackRequest += 1
                    } else {
                        moveBack()
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())
                .accessibilityLabel(backButtonAccessibilityLabel)

                EntryOnboardingSegmentedProgress(segments: stageProgress, label: chapterLabel)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Onboarding step \(pageIndex + 1) of \(max(pages.count, 1))")
                    .accessibilityIdentifier("entry-onboarding-progress")

                // Tune your plan has no skip: it reuses the scan photo anyway.
                soundToggle
            }
            .frame(height: 30)

            if showsPlanCard, let section = currentSection {
                EntryOnboardingPlanHeader(
                    eyebrow: section.eyebrow,
                    chips: visiblePlanChips,
                    placeholderCount: planPlaceholderCount,
                    onNextSlotFrame: { nextPlanSlotFrame = $0 }
                )
                .id(section.id)
                .transition(.opacity.combined(with: .offset(y: -8)))
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: currentSection?.id)
    }

    /// Sounds on/off, always in reach so people know they can pick. Spelled out on the first page.
    private var soundToggle: some View {
        Button {
            soundsEnabled.toggle()
            EntryOnboardingHaptics.tap()
            if soundsEnabled { AIscendSound.select.play() }
        } label: {
            let showsLabel = pageIndex == 0
            HStack(spacing: 6) {
                // Fixed icon box, so on/off symbols of different widths don't shift the pill.
                Image(systemName: soundsEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 16, height: 16)
                if showsLabel {
                    Text(soundsEnabled ? "Sounds on" : "Sounds off")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .fixedSize()
                }
            }
            .foregroundStyle(Color.white.opacity(soundsEnabled ? 0.85 : 0.55))
            .padding(.horizontal, showsLabel ? 11 : 0)
            .frame(width: showsLabel ? nil : 30, height: 30)
            .background(Capsule(style: .continuous).fill(Color.white.opacity(soundsEnabled ? 0.12 : 0.06)))
            .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.1), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
        .accessibilityLabel(soundsEnabled ? "Sounds on" : "Sounds off")
        .accessibilityHint("Turns app sounds on or off. You can change this later in Preferences.")
        .accessibilityIdentifier("entry-onboarding-sound-toggle")
    }

    /// Journey stages shown as progress segments, each starting at its marker page.
    private static let classicStageMarkers: [EntryOnboardingPage] = [
        .gender, .outcomeGoals, .firstSteps, .starterAction, .everythingNeeded
    ]

    /// The streamlined journey's five named chapters, none longer than seven pages,
    /// so the "N OF 5" label moves on instead of sitting on one chapter for a dozen pages.
    private static let streamlinedStageMarkers: [EntryOnboardingPage] = [
        .gender, .outcomeGoals, .analysisAdvantage, .starterAction, .everythingNeeded
    ]

    private var stageMarkers: [EntryOnboardingPage] {
        isStreamlined ? Self.streamlinedStageMarkers : Self.classicStageMarkers
    }

    private var stageProgress: [Double] {
        let starts = stageMarkers.compactMap { pages.firstIndex(of: $0) }.sorted()
        return starts.enumerated().map { offset, start in
            let end = offset + 1 < starts.count ? starts[offset + 1] : pages.count
            guard pageIndex >= start else { return 0 }
            guard pageIndex < end else { return 1 }
            return Double(pageIndex - start + 1) / Double(max(end - start, 1))
        }
    }

    /// The plan card only holds the answers from the stage the user is in, so it
    /// resets at each new stage instead of piling every answer into one row.
    private struct PlanSection {
        let id: Int
        let eyebrow: String
        let range: Range<Int>
        /// Pages in this stage that add a chip, in order.
        let chipPages: [EntryOnboardingPage]
    }

    private static let classicSectionEyebrows = ["ABOUT YOU", "YOUR GOALS", "YOUR SCAN", "YOUR ROUTINE", "YOUR PLAN"]
    private static let streamlinedSectionEyebrows = ["ABOUT YOU", "YOUR GOALS", "YOUR FACE", "YOUR ROUTINE", "YOUR PLAN"]

    private var sectionEyebrows: [String] {
        isStreamlined ? Self.streamlinedSectionEyebrows : Self.classicSectionEyebrows
    }

    private static let chipPages: [EntryOnboardingPage] = [
        .gender, .name, .age, .aboutYou, .heightWeight, .outcomeGoals, .goals, .focusGoals, .celebrities,
        .dedication, .symmetry, .notifications, .routineWakeTime, .routineBedTime, .routineWorkEnd, .yourDay
    ]

    /// "YOUR GOALS · 2 OF 5" under the bar, so the journey reads as five short chapters.
    private var chapterLabel: String? {
        guard isStreamlined, let currentSection else { return nil }
        return "\(currentSection.eyebrow) · \(currentSection.id + 1) OF \(sectionEyebrows.count)"
    }

    private var currentSection: PlanSection? {
        let starts = stageMarkers.compactMap { pages.firstIndex(of: $0) }.sorted()
        guard let offset = starts.lastIndex(where: { $0 <= pageIndex }) else { return nil }
        let start = starts[offset]
        let end = offset + 1 < starts.count ? starts[offset + 1] : pages.count
        return PlanSection(
            id: offset,
            eyebrow: sectionEyebrows[min(offset, sectionEyebrows.count - 1)],
            range: start..<end,
            chipPages: Array(pages[start..<end]).filter(Self.chipPages.contains)
        )
    }

    /// Only the opening "About you" questions keep the card, where answers fly into
    /// it. Info pages and every later stage get the full screen instead.
    private var showsPlanCard: Bool {
        guard let currentSection, currentSection.id == 0 else { return false }
        return Self.chipPages.contains(currentPage)
    }

    /// One dashed slot while the stage still has questions that add a chip.
    private var planPlaceholderCount: Int {
        guard let currentSection else { return 0 }
        let remaining = currentSection.chipPages.filter { page in
            guard let index = pages.firstIndex(of: page) else { return false }
            return index >= pageIndex
        }
        return remaining.isEmpty ? 0 : 1
    }

    /// The chip that is mid-flight stays out of the card until it lands.
    private var visiblePlanChips: [EntryOnboardingPlanChip] {
        guard let planFlight, !planFlight.landed else { return planChips }
        return planChips.filter { $0.id != planFlight.chip.id }
    }

    /// Answers from the current stage, oldest first. A chip appears once its page
    /// is passed, or immediately on selection for pages without a default value.
    private var planChips: [EntryOnboardingPlanChip] {
        let section = currentSection?.range ?? 0..<0
        func reached(_ page: EntryOnboardingPage, live: Bool = false) -> Bool {
            // A question asked on a merged page counts once that page is reached.
            let host = Self.resumePage(for: page, in: variant) ?? page
            guard let index = pages.firstIndex(of: host), section.contains(index) else { return false }
            return index < pageIndex || (live && index == pageIndex)
        }

        var chips: [EntryOnboardingPlanChip] = []
        let name = EntryOnboardingNameValidator.normalized(draft.name)

        let genderIsLive = isStreamlined || landedPlanChipIDs.contains("gender")
        if let gender = draft.gender, reached(.gender) || (reached(.gender, live: true) && genderIsLive) {
            chips.append(.init(id: "gender", symbol: Self.symbol(for: gender), text: gender.rawValue))
        }
        if reached(.name, live: true), EntryOnboardingNameValidator.isValid(name) {
            chips.append(.init(id: "name", symbol: "person.fill", text: name))
        }
        if reached(.age) {
            chips.append(.init(id: "age", symbol: "calendar", text: "\(Int(draft.age.rounded())) yrs"))
        }
        if reached(.heightWeight) {
            let text = draft.usesMetricMeasurements
                ? "\(draft.heightCentimeters) cm · \(draft.weightKilograms) kg"
                : "\(draft.heightFeet)'\(draft.heightInches)\" · \(draft.weightPounds) lb"
            chips.append(.init(id: "body", symbol: "ruler.fill", text: text))
        }
        if reached(.outcomeGoals, live: true), let primary = draft.outcomeGoals.primary {
            chips.append(.init(
                id: "outcome",
                symbol: "scope",
                text: primary.shortTitle + Self.moreSuffix(draft.outcomeGoals.count)
            ))
        }
        if reached(.goals, live: true), let first = draft.goals.first {
            chips.append(.init(
                id: "focus",
                symbol: "sparkles",
                text: first.shortTitle + Self.moreSuffix(draft.goals.count)
            ))
        }
        if reached(.celebrities, live: true),
           let look = EntryCelebrityPreference.allCases.first(where: draft.celebrityPreferences.contains) {
            chips.append(.init(
                id: "look",
                symbol: "star.fill",
                text: look.title + Self.moreSuffix(draft.celebrityPreferences.count)
            ))
        }
        if reached(.dedication) {
            chips.append(.init(id: "dedication", symbol: "timer", text: "\(Int(draft.dailyDedicationMinutes.rounded())) min/day"))
        }
        if reached(.symmetry, live: true), let result = draft.symmetryResult {
            chips.append(.init(id: "score", symbol: "faceid", text: "Score \(Int(result.score.rounded()))"))
        }
        if reached(.notifications, live: true), draft.notificationChoice == .allowed {
            chips.append(.init(id: "reminders", symbol: "bell.fill", text: "Reminders on"))
        }
        if reached(.routineWakeTime), draft.lifestyle.wakeUpHour != nil {
            chips.append(.init(id: "wake", symbol: "sunrise.fill", text: draft.lifestyle.wakeLabel))
        }
        if reached(.routineBedTime), draft.lifestyle.bedTimeHour != nil {
            chips.append(.init(id: "bed", symbol: "moon.fill", text: draft.lifestyle.bedLabel))
        }
        if reached(.routineWorkEnd), draft.lifestyle.workSchoolStartHour != nil, draft.lifestyle.workSchoolEndHour != nil {
            chips.append(.init(
                id: "work",
                symbol: "briefcase.fill",
                text: "\(draft.lifestyle.workSchoolStartLabel)–\(draft.lifestyle.workSchoolEndLabel)"
            ))
        }

        return chips
    }

    static func symbol(for gender: EntryOnboardingGender) -> String {
        switch gender {
        case .male: "figure.stand"
        case .female: "figure.stand.dress"
        case .other: "person.fill"
        }
    }

    private static func moreSuffix(_ count: Int) -> String {
        count > 1 ? " +\(count - 1)" : ""
    }

    @ViewBuilder
    private func pageView(for page: EntryOnboardingPage) -> some View {
        switch page {
        case .meetCendi:
            EntryMeetCendiOnboardingPage()
        case .symmetry:
            EntrySymmetryOnboardingPage(
                result: $draft.symmetryResult,
                goal: draft.goals.first,
                onContinue: { moveForward() },
                onSkip: { skipSymmetryBaseline() }
            )
        case .yourScore:
            EntryYourScoreOnboardingPage(result: draft.symmetryResult) { revealedPage = .yourScore }
        case .yourPotential:
            EntryYourPotentialOnboardingPage(result: draft.symmetryResult) { revealedPage = .yourPotential }
        case .potentialProjection:
            EntryPotentialProjectionOnboardingPage(result: draft.symmetryResult)
        case .faceMesh:
            EntryFaceMeshOnboardingPage(onContinue: { moveForward() })
        case .journeyStartsNow:
            EntryJourneyStartsNowOnboardingPage()
        case .firstSteps:
            EntryFirstStepsOnboardingPage(name: draft.name, skipRequest: momentSkipRequest) {
                finishMomentAnimation()
            }
        case .haloEffect:
            EntryHaloEffectOnboardingPage(skipRequest: momentSkipRequest) {
                finishMomentAnimation()
            }
        case .everythingNeeded:
            EntryEverythingNeededOnboardingPage(
                name: draft.name,
                outcomes: draft.outcomeGoals,
                goals: draft.goals,
                dedicationMinutes: draft.dailyDedicationMinutes,
                lifestyle: draft.lifestyle,
                skipRequest: momentSkipRequest
            ) {
                finishMomentAnimation()
            }
        case .appReview:
            // Kept only so older persisted page values remain decodable. Active
            // journeys and restored sessions route directly to Notifications.
            EmptyView()
        case .growthIntro:
            EntryGrowthIntroPage()
        case .starterAction:
            EntryStarterActionPage(
                actions: StarterGrowthActionCatalog.actions(
                    for: draft.outcomeGoals.primary,
                    analysisGoal: draft.goals.first
                ),
                selectedAction: $starterAction,
                isCompleted: $starterActionCompleted
            )
            .onAppear {
                if starterAction == nil {
                    starterAction = StarterGrowthActionCatalog.actions(
                        for: draft.outcomeGoals.primary,
                        analysisGoal: draft.goals.first
                    ).first
                }
            }
        case .starterProgress:
            EntryStarterProgressPage(action: starterAction) {
                guard currentPage == .starterProgress else { return }
                moveForward()
            }
        case .valueReveal:
            EntryPersonalizedValueRevealPage(
                name: EntryOnboardingNameValidator.normalized(draft.name),
                outcomeGoals: draft.outcomeGoals,
                analysisGoals: draft.goals,
                dedicationMinutes: Int(draft.dailyDedicationMinutes.rounded())
            )
        case .outcomeGoals:
            EntryOutcomeGoalsOnboardingPage(selection: $draft.outcomeGoals)
        case .outcomePlan:
            EntryOutcomePlanOnboardingPage(selection: draft.outcomeGoals)
        case .gender:
            EntryGenderOnboardingPage(draft: $draft) { rowFrame in
                guard let gender = draft.gender else { return }
                flyAnswer(
                    EntryOnboardingPlanChip(id: "gender", symbol: Self.symbol(for: gender), text: gender.rawValue),
                    from: rowFrame,
                    thenAdvanceFrom: .gender
                )
            }
        case .name:
            EntryNameOnboardingPage(draft: $draft)
        case .age:
            EntryAgeOnboardingPage(draft: $draft)
        case .aboutYou:
            EntryAboutYouOnboardingPage(draft: $draft)
        case .focusGoals:
            EntryFocusGoalsOnboardingPage(draft: $draft)
        case .yourDay:
            EntryYourDayOnboardingPage(lifestyle: $draft.lifestyle)
        case .cendiNotes:
            EntryCendiNotesOnboardingPage()
        case .heightWeight:
            EntryHeightWeightOnboardingPage(draft: $draft)
        case .skinLabsTour:
            EntryFeatureTourOnboardingPage(feature: .skinLabs)
        case .protocolTrackerTour:
            EntryFeatureTourOnboardingPage(feature: .protocolTracker)
        case .ratingsTour:
            EntryFeatureTourOnboardingPage(feature: .ratingsAndMore)
        case .goals:
            EntryGoalsSelectionOnboardingPage(draft: $draft)
        case .celebrities:
            EntryCelebrityPreferenceOnboardingPage(draft: $draft)
        case .dedication:
            EntrySleepOnboardingPage(draft: $draft)
        case .routineOpportunity:
            EntryAscendOpportunityOnboardingPage(plan: $draft.behavioralContext)
        case .routineContextAnchor:
            EntryAscendAnchorOnboardingPage(plan: $draft.behavioralContext)
        case .routineFallback:
            EntryAscendFallbackOnboardingPage(plan: $draft.behavioralContext)
        case .notifications:
            EntryNotificationsOnboardingPage(draft: $draft) {
                autoAdvance(from: .notifications, after: 0.6)
            }
        case .analysisAdvantage:
            EntryAIAdvantageOnboardingPage(skipRequest: momentSkipRequest) {
                analysisAdvantageReady = true
            }
        case .pillars:
            EntryPillarsOnboardingPage()
        case .fitnessCendi:
            FitnessCendiIntroView(isEmbedded: true) {
                if let userID = session.user?.id {
                    FitnessGoalsStore.markSeen(for: userID)
                } else {
                    FitnessCendiIntroView.markShownInOnboarding()
                }
                moveForward()
            }
        case .results:
            EntryLongTermResultsPage()
        case .confidence:
            EntryConfidenceOnboardingPage()
        case .blindspots:
            EntryBlindspotsOnboardingPage()
        case .habits:
            EntryHabitImpactOnboardingPage()
        case .compoundUse:
            EntryCompoundUseOnboardingPage(draft: $draft)
        case .socialProof:
            EntrySocialProofOnboardingPage()
        case .referral:
            EntryReferralOnboardingPage(draft: $draft)
        case .faceScan:
            EntryFaceScanOnboardingPage(
                initialCapture: faceScanCapture ?? (replacingPhoto ? nil : baselineCapture),
                backRequest: faceScanBackRequest,
                onInternalBackAvailabilityChanged: { isAvailable in
                    faceScanCanNavigateBackInternally = isAvailable
                },
                onSubmissionStarted: {
                    beginFaceScanSubmission()
                },
                onSubmissionFailed: {
                    cancelFaceScanSubmission()
                },
                reusedCaptureNote: !replacingPhoto && faceScanCapture == nil && baselineCapture != nil
                    ? "We saved the photo from your symmetry scan. Submit it for your Best Self preview, or pick a different one."
                    : nil,
                onComplete: { capture in
                    replacingPhoto = false
                    faceScanCapture = capture
                    PendingBestVersionOnboardingStore.markSkippedDuringOnboarding(false)
                    PreauthImageUploadStore.beginNewUploadAttempt()
                    PendingBestVersionOnboardingStore.save(
                        capture: capture,
                        userImprovements: bestVersionImprovements,
                        userGoals: bestVersionGoals,
                        userLookmodels: bestVersionLookmodels
                    )
                    // No sound here: the tuning screen plays its finish when it really finishes.
                    finishFaceScanSubmission()
                }
            )
        case .bestVersion:
            EntryBestVersionScanOnboardingPage(
                capture: faceScanCapture ?? baselineCapture,
                userImprovements: bestVersionImprovements,
                userGoals: bestVersionGoals,
                userLookmodels: bestVersionLookmodels,
                session: session,
                onComplete: { _ in
                    PendingBestVersionOnboardingStore.markGeneratedDuringOnboarding(true)
                    // Straight to sign-in, which carries the "your plan is built" line.
                    moveForward()
                },
                onSkip: {
                    PendingBestVersionOnboardingStore.markSkippedDuringOnboarding(true)
                    moveForward()
                },
                onRetakePhoto: retakeBestVersionPhoto,
                onUploadDifferentImage: retakeBestVersionPhoto
            )
        case .routineWakeTime:
            EntryRoutineTimeOnboardingPage(
                lifestyle: $draft.lifestyle,
                question: .wakeUp
            )
        case .routineBedTime:
            EntryRoutineTimeOnboardingPage(
                lifestyle: $draft.lifestyle,
                question: .bedTime
            )
        case .routineWorkStart:
            EntryRoutineTimeOnboardingPage(
                lifestyle: $draft.lifestyle,
                question: .workStart
            )
        case .routineWorkEnd:
            EntryRoutineTimeOnboardingPage(
                lifestyle: $draft.lifestyle,
                question: .workEnd
            )
        case .routineActiveDays:
            EntryRoutineActiveDaysOnboardingPage(lifestyle: $draft.lifestyle)
        case .routineDayActivity:
            EntryRoutineDayActivityOnboardingPage(lifestyle: $draft.lifestyle)
        case .routineWorkout:
            EntryRoutineWorkoutOnboardingPage(lifestyle: $draft.lifestyle)
        case .routineMeals:
            EntryRoutineMealsOnboardingPage(lifestyle: $draft.lifestyle)
        case .routineBuild:
            EntryRoutineBuildOnboardingPage(
                name: draft.name,
                outcomes: draft.outcomeGoals,
                dedicationMinutes: draft.dailyDedicationMinutes,
                goals: draft.goals,
                lifestyle: draft.lifestyle,
                isComplete: $routineBuildIsComplete,
                onPlanReady: applyDraft
            )
        }
    }

    /// Single-choice pages move on by themselves once the check has had a beat to land.
    private func autoAdvance(from page: EntryOnboardingPage, after delay: TimeInterval = 0.42) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard currentPage == page, canAdvance else { return }
            moveForward()
        }
    }

    /// The picked answer lifts off its row, lands in the next plan slot, then the
    /// page moves on — the reference's "every answer shapes the plan" beat.
    private func flyAnswer(
        _ chip: EntryOnboardingPlanChip,
        from rowFrame: CGRect,
        thenAdvanceFrom page: EntryOnboardingPage
    ) {
        guard !reduceMotion, rowFrame != .zero, nextPlanSlotFrame != .zero else {
            landedPlanChipIDs.insert(chip.id)
            autoAdvance(from: page)
            return
        }

        planFlight = EntryOnboardingPlanFlight(chip: chip, from: rowFrame, to: nextPlanSlotFrame)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.8)) {
                planFlight?.landed = true
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
            // Swap the flying chip for the real one in the same frame, with no fade.
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                landedPlanChipIDs.insert(chip.id)
                planFlight = nil
            }
            EntryOnboardingHaptics.selection()
        }

        autoAdvance(from: page, after: 1.05)
    }

    private func finishMomentAnimation() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            momentAnimationFinished = true
        }
    }

    /// Streamlined moment pages can be tapped through instead of waited out, 5 s in.
    private var canSkipMoment: Bool {
        guard isStreamlined, momentSkipUnlocked else { return false }
        if currentPage == .analysisAdvantage { return !analysisAdvantageReady }
        return currentPage.showsMomentGlow && !momentAnimationFinished
    }

    private func restartMomentSkipLock() {
        momentSkipLockTask?.cancel()
        momentSkipUnlocked = false
        revealedPage = nil
        let seconds: Double = currentPage == .outcomePlan ? 4 : 5
        var reset = Transaction()
        reset.disablesAnimations = true
        withTransaction(reset) { lockFill = 0 }
        withAnimation(.linear(duration: seconds)) { lockFill = 1 }
        momentSkipLockTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { momentSkipUnlocked = true }
        }
    }

    private func skipMomentAnimation() {
        guard canSkipMoment else { return }
        EntryOnboardingHaptics.tap()
        momentSkipRequest += 1
        AnalyticsManager.logRaw("onboarding_moment_skipped", parameters: [
            "onboarding_step": String(describing: currentPage),
            "app_area": "onboarding"
        ])
    }

    private var backButtonAccessibilityLabel: String {
        if currentPage == .faceScan, faceScanCanNavigateBackInternally {
            return "Back to face upload options"
        }

        return pageIndex == 0 ? "Back to intro" : "Previous page"
    }

    /// Without a baseline the score, potential and projection pages have
    /// nothing to show, so jump straight past them.
    private func skipSymmetryBaseline() {
        guard currentPage == .symmetry, !isPageTransitioning,
              // The 3D scan runs on-device, so it still works when the baseline can't.
              let target = pages.firstIndex(of: .faceMesh) ?? pages.firstIndex(of: .starterAction) else { return }
        logOnboardingStep(.onboardingStepCompleted, page: currentPage)
        beginPageTransition(duration: 0.34) {
            pageDirection = .forward
            pageIndex = target
        }
        EntryOnboardingHaptics.stage()
    }

    private var baselineCapture: EntryFaceScanCapture? {
        EntrySymmetryOnboardingPage.savedBaselineCapture()
    }

    @State private var replacingPhoto = false

    private func retakeBestVersionPhoto() {
        guard !isPageTransitioning else { return }
        replacingPhoto = true
        faceScanCapture = nil
        PendingBestVersionOnboardingStore.clear()
        PendingBestVersionOnboardingStore.markGeneratedDuringOnboarding(false)
        PendingBestVersionOnboardingStore.markSkippedDuringOnboarding(false)
        moveBack()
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

    @ViewBuilder
    private var footer: some View {
        if currentPage == .valueReveal, canAdvance {
            // The "start my plan" moment: a held fingerprint instead of a tap.
            EntryFingerprintHold {
                guard currentPage == .valueReveal else { return }
                moveForward()
            }
            .id(currentPage)
        } else {
            buttonFooter
        }
    }

    private var buttonFooter: some View {
        VStack(spacing: 0) {
            Button {
                guard canAdvance else {
                    if canSkipMoment {
                        skipMomentAnimation()
                    } else {
                        EntryOnboardingHaptics.warning()
                        companionCue = CendiCue(.reassure)
                    }
                    return
                }

                EntryOnboardingHaptics.advance()

                if offersPremium {
                    socialProofPaywall = AIScendPremiumPaywallPresentation(
                        feature: .glowUpRoutine,
                        placement: .onboardingResultReveal,
                        source: "onboarding_social_proof",
                        surface: .onboarding
                    )
                    return
                }
                moveForward()
            } label: {
                VStack(spacing: 10) {
                    HStack(spacing: 7) {
                        // Cendi beside the hint, so the guidance reads as Cendi talking. The
                        // row keeps its height: Cendi's drawing overflows into the gap above.
                        if !currentPage.featuresCendi {
                            CendiCharacter(size: 58, cue: companionCue)
                                .frame(width: 58, height: 34)
                                .accessibilityHidden(true)
                        }

                        Text(footerHint)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.white.opacity(canAdvance ? 0.66 : 0.42))
                            .multilineTextAlignment(currentPage.featuresCendi ? .center : .leading)
                            .lineLimit(2)
                            .minimumScaleFactor(0.78)
                    }

                    EntryOnboardingPrimaryButtonLabel(
                        title: primaryButtonTitle,
                        isActive: canAdvance || canSkipMoment,
                        progress: flowProgress,
                        lockFill: isTimerLocked ? lockFill : nil
                    )
                }
            }
            .buttonStyle(EntryOnboardingTactileButtonStyle())
            .accessibilityLabel(primaryButtonTitle)
            .accessibilityHint(primaryButtonAccessibilityHint)
            .accessibilityIdentifier("growth-onboarding-next")

            if offersPremium {
                Button("Continue for free") { moveForward() }
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("growth-onboarding-continue-free")
            }
        }
    }

    /// The social proof page sells Premium before sign-up; anyone already Premium just continues.
    private var offersPremium: Bool {
        currentPage == .socialProof && !PremiumAccessManager.shared.isPremium
    }

    /// Next is waiting only on the clock (its answers are in), so the fill shows the wait.
    private var isTimerLocked: Bool {
        currentPage == .outcomePlan && !draft.outcomeGoals.isEmpty && !momentSkipUnlocked
    }

    private var primaryButtonAccessibilityHint: String {
        if canAdvance { return "Moves to the next onboarding stage" }
        if canSkipMoment { return "Shows the rest of this page now" }
        return currentPage.showsMomentGlow ? "Unlocks when the page finishes" : "Choose an option to continue"
    }

    private var primaryButtonTitle: String {
        if canSkipMoment { return "Tap to skip" }
        return switch currentPage {
        case .meetCendi:
            "Hey, Cendi"
        case .growthIntro:
            "Choose what you want"
        case .outcomeGoals, .focusGoals:
            "Build my path"
        case .outcomePlan:
            "Choose my focus areas"
        case .starterAction:
            starterActionCompleted ? "See my progress" : "Complete the action above"
        case .starterProgress:
            "Continue"
        case .valueReveal:
            "Continue"
        case .name:
            "Next"
        case .celebrities:
            draft.celebrityPreferences.isEmpty && !draft.skippedCelebrityPreferences ? "Skip references" : "Next"
        case .notifications:
            draft.notificationChoice == nil ? "Set later" : "Next"
        case .compoundUse:
            draft.compoundUses.isEmpty ? "Skip" : "Next"
        case .routineMeals:
            "Build my framework"
        case .firstSteps:
            momentAnimationFinished ? "Start my face scan" : "Keep reading…"
        case .haloEffect:
            momentAnimationFinished ? "Next" : "Keep reading…"
        case .analysisAdvantage:
            analysisAdvantageReady ? "Next" : "Keep watching…"
        case .everythingNeeded:
            momentAnimationFinished ? "Build my plan" : "Keep reading…"
        case .faceScan:
            "Submit head scan"
        case .routineBuild:
            routineBuildIsComplete ? "Continue" : "Building your plan"
        case .referral:
            "Continue"
        case .socialProof:
            offersPremium ? "Unlock my glow-up" : "Continue"
        case .yourScore, .yourPotential:
            revealedPage == currentPage ? "Next" : "Calculating…"
        default:
            "Next"
        }
    }

    private var footerHint: String {
        switch currentPage {
        case .meetCendi:
            "No account needed yet. What you tell me stays private."
        case .growthIntro:
            "You will complete something useful before creating an account."
        case .outcomeGoals:
            canAdvance ? "Nice. I’ll shape every next step around this." : "Pick at least one, so I know what we’re aiming for."
        case .outcomePlan:
            "Your choices set direction—not guaranteed outcomes."
        case .starterAction:
            "One honest completion is enough to begin."
        case .starterProgress:
            "Create an account next, then AIscend will start your private facial scan."
        case .valueReveal:
            "Next: one photo to tune your plan."
        case .gender:
            "I only use this to tune your scan and tips."
        case .aboutYou:
            canAdvance ? "Nice to meet you. I’ll tune your scan and tips to you." : "Pick a profile and tell me your first name."
        case .focusGoals:
            if canAdvance {
                "Nice. I’ll shape every next step around this."
            } else if draft.outcomeGoals.isEmpty {
                "Pick at least one, so I know what we’re aiming for."
            } else {
                "Now pick at least one area to start with."
            }
        case .yourDay:
            "Adjust anything that’s off. I’ll plan around your real day."
        case .cendiNotes:
            "Optional. Tap Next to skip."
        case .name:
            "What should I call you?"
        case .skinLabsTour:
            "Cosmetic skin signals support progress tracking, not diagnosis."
        case .protocolTrackerTour:
            "Educational tracking only—medical decisions stay with qualified clinicians."
        case .ratingsTour:
            "Ratings are optional, subjective, and controlled by you."
        case .goals:
            "Pick at least one, so I know where to start."
        case .celebrities:
            "Optional. It tells me your taste, I’ll never try to copy anyone."
        case .notifications:
            "Optional. I’ll only nudge you when it actually helps."
        case .compoundUse:
            "Optional and stored on this device after sign in."
        case .routineWakeTime:
            "I’ll start your morning routine around then."
        case .routineBedTime:
            "Sleep matters for your skin, so I’ll plan around it."
        case .routineWorkStart, .routineWorkEnd:
            "I’ll keep your routine clear of work or school."
        case .routineActiveDays:
            canAdvance ? "Your framework will follow these days." : "Choose at least one active day."
        case .routineDayActivity:
            "Movement suggestions will match your actual day."
        case .routineWorkout:
            "Choose the window you are most likely to keep."
        case .routineMeals:
            "Last routine question, then AIscend builds your framework."
        case .analysisAdvantage:
            analysisAdvantageReady
                ? "Now you know how I read faces."
                : "Cendi’s testing the other apps. Tap to skip."
        case .faceScan:
            "One scan gives AIscend a starting point."
        case .routineBuild:
            "I’m building this from your real answers, nothing generic."
        case .firstSteps:
            "Next up: one private photo, so I know your starting point."
        case .haloEffect:
            "Based on published research on first impressions."
        case .pillars:
            "Your scan scores each pillar from 0 to 100."
        case .everythingNeeded:
            "Everything here comes from what you told me."
        case .socialProof:
            offersPremium ? "Cancel anytime in Settings. Or carry on free." : "You’re Premium. Let’s save your plan."
        default:
            "A few quick answers and your plan stops being generic."
        }
    }

    private func moveBack() {
        guard !isPageTransitioning else { return }

        logOnboardingStep(.onboardingStepBack, page: currentPage)

        guard pageIndex > 0 else {
            withAnimation(.smooth(duration: 0.3)) {
                model.resetEntryIntro()
            }
            return
        }

        beginPageTransition(duration: 0.34) {
            pageDirection = .backward
            pageIndex = neighbourIndex(-1)
        }

        EntryOnboardingHaptics.stage()
    }

    /// The celebrity grid only shows men, so anyone who didn't pick Male skips it.
    private func neighbourIndex(_ delta: Int) -> Int {
        let next = pageIndex + delta
        guard pages.indices.contains(next), pages[next] == .celebrities, draft.gender != .male else { return next }
        return next + delta
    }

    private func moveForward() {
        guard !isPageTransitioning else { return }

        logOnboardingStep(.onboardingStepCompleted, page: currentPage)

        guard currentPage != pages.last else {
            completeJourney()
            return
        }

        // Skin-only goal: go to the skin path (breakout map, no face scores), the same as picking Skin in More.
        if currentPage == .goals, draft.goals == [.skin] {
            AppPath.choose(.skin)
            completeJourney()
            return
        }

        if let milestone = milestone(after: currentPage) {
            presentMilestone(milestone, after: currentPage)
            return
        }

        beginPageTransition(duration: 0.34) {
            applyLowFrictionDefaultsIfNeeded()
            pageDirection = .forward
            pageIndex = neighbourIndex(1)
        }

        EntryOnboardingHaptics.stage()
    }

    private func completeJourney() {
        AnalyticsManager.trackOnboardingCompleted(totalSteps: pages.count)
        CendiCompanionStore.rememberOnboardingFocus(draft.outcomeGoals.primary)
        CendiCompanionStore.rememberOnboardingGoals(draft.outcomeGoals.ordered)
        withAnimation(.smooth(duration: 0.32)) {
            applyDraft()
            model.completeEntryOnboarding()
        }
    }

    private func logOnboardingStep(_ event: AnalyticsEventName, page: EntryOnboardingPage) {
        AnalyticsManager.trackOnboardingStep(
            event,
            step: String(describing: page),
            index: pages.firstIndex(of: page) ?? pageIndex,
            total: pages.count
        )
    }

    private func milestone(after page: EntryOnboardingPage) -> EntryOnboardingMilestone? {
        let cleanName = EntryOnboardingNameValidator.normalized(draft.name)
        let namedPrefix = cleanName.isEmpty ? "" : "\(cleanName), "

        switch (variant, page) {
        case (.streamlined, .heightWeight):
            return EntryOnboardingMilestone(
                id: "about-you",
                eyebrow: "CHAPTER 1 DONE",
                title: cleanName.isEmpty ? "Nice to meet you" : "Nice to meet you, \(cleanName)",
                detail: "Next: what you want out of this, so your plan aims at the right things.",
                symbol: "person.fill",
                tint: EntryOnboardingStyle.mint,
                line: cleanName.isEmpty
                    ? "Got it all down. From here on, everything I show you is tuned to you."
                    : "\(cleanName)! Love that. From here on, everything I show you is tuned to you.",
                learned: aboutYouChips,
                act: .heardName
            )
        case (.classic, .outcomePlan), (.streamlined, .dedication):
            let wants = draft.outcomeGoals.ordered.prefix(2).map { $0.shortTitle.lowercased() }
            let wantsLine = wants.isEmpty ? "Noted." : "Noted: \(wants.joined(separator: " and "))."
            // Classic asks the daily time later, so only quote it once it's a real answer.
            let minutes = page == .dedication ? Int(draft.dailyDedicationMinutes.rounded()) : nil
            return EntryOnboardingMilestone(
                id: "direction",
                eyebrow: variant == .streamlined ? "CHAPTER 2 DONE" : "DIRECTION SET",
                title: "\(namedPrefix)your path is taking shape",
                detail: variant == .streamlined
                    ? "Next: your face. I’ll read where you’re starting from."
                    : "Next: the areas you want me to focus on.",
                symbol: "scope",
                tint: EntryOnboardingStyle.cyan,
                line: minutes.map { "\(wantsLine) \($0) minutes a day is plenty for me to work with." }
                    ?? "\(wantsLine) I’ll aim everything at that.",
                learned: draft.goals.prefix(3).map(\.shortTitle) + (minutes.map { ["\($0) min a day"] } ?? []),
                act: .takingNotes
            )
        // "Your face" ends with the 3D map when the scan mapped a face.
        case (.classic, .potentialProjection), (.streamlined, .faceMesh),
             (.streamlined, .yourPotential) where !pages.contains(.faceMesh):
            let symmetry = draft.symmetryResult
            return EntryOnboardingMilestone(
                id: "first-action",
                eyebrow: "CHAPTER 3 DONE",
                title: "\(namedPrefix)I’ve got your face mapped",
                detail: "Next: one small first action, then your plan.",
                symbol: "bolt.fill",
                tint: EntryOnboardingStyle.purpleSoft,
                line: symmetry?.best_point.map { "Your \($0.name.lowercased()) is your strongest read. Now let’s turn this into momentum." }
                    ?? "That gives me a real starting point. Now let’s turn it into momentum.",
                learned: symmetryChips(symmetry),
                act: .studyFace
            )
        default:
            return nil
        }
    }

    /// Chapter 1's answers, said back the way the person entered them.
    private var aboutYouChips: [String] {
        let height = draft.usesMetricMeasurements
            ? "\(draft.heightCentimeters) cm"
            : "\(draft.heightFeet)′\(draft.heightInches)″"
        let weight = draft.usesMetricMeasurements ? "\(draft.weightKilograms) kg" : "\(draft.weightPounds) lb"
        return ["Age \(Int(draft.age.rounded()))", height, weight]
    }

    private func symmetryChips(_ result: SymmetryAnalysisResult?) -> [String] {
        guard let result else { return [] }
        var chips = ["Symmetry \(Int(result.score.rounded()))"]
        if let best = result.best_point { chips.append("Best: \(best.name)") }
        if let weakest = result.weakest_point, weakest.name != result.best_point?.name { chips.append("Focus: \(weakest.name)") }
        return chips
    }

    private func presentMilestone(_ milestone: EntryOnboardingMilestone, after sourcePage: EntryOnboardingPage) {
        milestoneTask?.cancel()
        isPageTransitioning = true
        EntryOnboardingHaptics.stage()

        // Kept for the post-sign-in tour, which quotes these back (real answers only).
        switch milestone.id {
        case "direction" where sourcePage == .dedication:
            CendiJourneyMemory.remember(dailyMinutes: Int(draft.dailyDedicationMinutes.rounded()))
        case "first-action":
            CendiJourneyMemory.remember(symmetry: draft.symmetryResult)
        default:
            break
        }

        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86)) {
            milestoneTransition = milestone
        }

        // Cendi's reaction, his line and the ring's landing need ~4s; a tap moves on sooner.
        milestoneTask = Task { @MainActor in
            try? await Task.sleep(for: reduceMotion ? .milliseconds(2_400) : .milliseconds(4_200))
            guard !Task.isCancelled else { return }
            finishMilestone(milestone, expectedPage: sourcePage)
        }
    }

    private func finishMilestone(_ milestone: EntryOnboardingMilestone, expectedPage: EntryOnboardingPage? = nil) {
        guard milestoneTransition?.id == milestone.id else { return }
        milestoneTask?.cancel()
        guard expectedPage == nil || currentPage == expectedPage else {
            milestoneTransition = nil
            isPageTransitioning = false
            milestoneTask = nil
            return
        }

        applyLowFrictionDefaultsIfNeeded()
        pageDirection = .forward
        // Swap the page while the break still covers it, so its insertion never plays under the fading overlay.
        var swap = Transaction()
        swap.disablesAnimations = true
        withTransaction(swap) { pageIndex = neighbourIndex(1) }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.30)) {
            milestoneTransition = nil
        }
        EntryOnboardingHaptics.advance()

        milestoneTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            isPageTransitioning = false
            milestoneTask = nil
        }
    }

    private func beginPageTransition(duration: TimeInterval, _ changes: () -> Void) {
        isPageTransitioning = true

        withAnimation(.smooth(duration: duration)) {
            changes()
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            isPageTransitioning = false
        }
    }

    private func beginFaceScanSubmission() {
        guard currentPage == .faceScan else {
            return
        }

        tuningFinished = false
        withAnimation(.smooth(duration: 0.24)) {
            showsTuningResults = true
        }
        EntryOnboardingHaptics.stage()
    }

    private func cancelFaceScanSubmission() {
        tuningFinished = false
        withAnimation(.smooth(duration: 0.24)) {
            showsTuningResults = false
        }
    }

    private func finishFaceScanSubmission() {
        guard currentPage == .faceScan else {
            cancelFaceScanSubmission()
            return
        }

        if !showsTuningResults {
            beginFaceScanSubmission()
        }

        // The tuning screen fills its ring, plays the finish and then shows the handoff.
        tuningFinished = true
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
        if draft.usesMetricMeasurements {
            model.profile.heightCm = Double(draft.heightCentimeters)
            model.profile.weightKg = Double(draft.weightKilograms)
        } else {
            model.profile.heightCm = (Double(draft.heightFeet * 12 + draft.heightInches) * 2.54).rounded()
            model.profile.weightKg = (Double(draft.weightPounds) * 0.453_592 * 10).rounded() / 10
        }
        if draft.behavioralContext.isComplete {
            var context = draft.behavioralContext
            context.activeRoutineWeekdays = draft.lifestyle.activeDays.map(\.rawValue).sorted()
            context.createdAt = context.createdAt ?? .now
            model.profile.behavioralContextPlan = context
            AnalyticsManager.logRaw(
                "context_anchor_created",
                parameters: [
                    "anchor": context.anchor?.rawValue ?? "custom",
                    "opportunity": context.opportunity?.rawValue ?? "custom",
                    "app_area": "onboarding"
                ]
            )
            AnalyticsManager.logRaw(
                "fallback_plan_created",
                parameters: ["fallback": context.fallback?.rawValue ?? "custom", "app_area": "onboarding"]
            )
        }
        if let starterAction {
            let envelope = PendingGrowthOnboardingEnvelope(
                anonymousID: UUID().uuidString.lowercased(),
                selectedGoalID: draft.goals.first?.rawValue ?? "general_growth",
                contextPlan: draft.behavioralContext,
                starterAction: starterAction,
                completedAt: starterActionCompleted ? .now : nil,
                claimedUserID: nil,
                createdAt: .now,
                schemaVersion: PendingGrowthOnboardingEnvelope.schemaVersion
            )
            Task { try? await GrowthLifecycleLocalStore.shared.savePendingOnboardingEnvelope(envelope) }
        }
        EntryCompoundUsePreferenceStore.savePending(draft.compoundUses)
        if let wakeHour = draft.lifestyle.wakeUpHour, let wakeMinute = draft.lifestyle.wakeUpMinute {
            model.profile.wakeUpHour = wakeHour
            model.profile.wakeUpMinute = wakeMinute
        }
    }

    private func applyLowFrictionDefaultsIfNeeded() {
        switch currentPage {
        case .aboutYou:
            draft.applyTypicalBodyMetricsIfUntouched(usesMetric: Locale.current.measurementSystem != .us)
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

    private func saveProgress() {
        let snapshot = EntryOnboardingProgressSnapshot(
            page: currentPage,
            draft: draft,
            starterAction: starterAction,
            starterActionCompleted: starterActionCompleted,
            routineBuildIsComplete: routineBuildIsComplete
        )
        EntryOnboardingProgressStore.save(snapshot, defaults: progressDefaults)
    }
}

private extension EntryOnboardingPage {
    /// Pages where Cendi is already the centrepiece, so the footer skips the small face.
    var featuresCendi: Bool {
        switch self {
        case .meetCendi, .firstSteps, .everythingNeeded, .analysisAdvantage, .yourDay, .notifications, .cendiNotes,
             .pillars, .fitnessCendi,
             .yourScore, .yourPotential: // These pages show their own Cendi.
            true
        default:
            false
        }
    }
}

private enum EntryOnboardingPageDirection {
    case forward
    case backward
}

private struct EntryOnboardingMilestone: Identifiable {
    let id: String
    let eyebrow: String
    let title: String
    let detail: String
    let symbol: String
    let tint: Color
    /// Cendi's line about what the person just told him.
    let line: String
    /// Their real answers, said back as chips.
    let learned: [String]
    let act: CendiJourneyAct
}

private struct EntryOnboardingMilestoneTransition: View {
    let milestone: EntryOnboardingMilestone
    let onContinue: () -> Void

    var body: some View {
        CendiChapterBreakView(
            id: milestone.id,
            eyebrow: milestone.eyebrow,
            title: milestone.title,
            line: milestone.line,
            next: milestone.detail,
            learned: milestone.learned,
            symbol: milestone.symbol,
            tint: milestone.tint,
            act: milestone.act,
            onContinue: onContinue
        )
    }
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
        case .symmetry, .overallAttractiveness:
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

#Preview {
    EntryOnboardingFlowView(model: AppModel(), session: AuthSessionStore())
}
