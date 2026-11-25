//
//  AnalyticsManager.swift
//  AIscend
//

import Foundation

#if canImport(UIKit)
import UIKit
#endif

import FirebaseAnalytics

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

#if canImport(PostHog)
import PostHog
#endif

enum AnalyticsSchema {
    static let version = 1
    static let platform = "ios"

    static let eventNamePattern = "domain_object_action"
}

enum AnalyticsEventName: String, CaseIterable {
    case appInstalledAttributed = "app_installed_attributed"
    case sessionStarted = "session_started"
    case appOpened = "app_opened"
    case appBackgrounded = "app_backgrounded"
    case screenViewed = "screen_viewed"
    case userActionCompleted = "user_action_completed"
    case authStarted = "auth_started"
    case authCompleted = "auth_completed"
    case authFailed = "auth_failed"
    case authSignedOut = "auth_signed_out"
    case accountDeleted = "account_deleted"
    case signupCompleted = "signup_completed"
    case onboardingStarted = "onboarding_started"
    case onboardingStepViewed = "onboarding_step_viewed"
    case onboardingStepCompleted = "onboarding_step_completed"
    case onboardingStepBack = "onboarding_step_back"
    case onboardingCompleted = "onboarding_completed"
    case onboardingIntroSlideViewed = "onboarding_intro_slide_viewed"
    case onboardingIntroCompleted = "onboarding_intro_completed"
    case assessmentStarted = "assessment_started"
    case assessmentCompleted = "assessment_completed"
    case resultPreviewSeen = "result_preview_seen"
    case scanStarted = "scan_started"
    case scanPhotoCaptured = "scan_photo_captured"
    case scanPhotoUploaded = "scan_photo_uploaded"
    case scanRequested = "scan_requested"
    case scanCompleted = "scan_completed"
    case scanFailed = "scan_failed"
    case scanRetried = "scan_retried"
    case scanResultViewed = "scan_result_viewed"
    case firstScanStarted = "first_scan_started"
    case firstScanCompleted = "first_scan_completed"
    case paywallViewed = "paywall_viewed"
    case paywallEligible = "paywall_eligible"
    case paywallCtaClicked = "paywall_cta_clicked"
    case paywallDismissed = "paywall_dismissed"
    case premiumValueMomentViewed = "premium_value_moment_viewed"
    case premiumValueMomentCtaTapped = "premium_value_moment_cta_tapped"
    case premiumValueMomentDismissed = "premium_value_moment_dismissed"
    case planSelected = "plan_selected"
    case pricingOptionSelected = "pricing_option_selected"
    case checkoutStarted = "checkout_started"
    case checkoutCompleted = "checkout_completed"
    case trialStarted = "trial_started"
    case initialPurchase = "initial_purchase"
    case purchaseCompleted = "purchase_completed"
    case purchaseFailed = "purchase_failed"
    case subscriptionStarted = "subscription_started"
    case restoreTapped = "restore_tapped"
    case restoreSuccess = "restore_success"
    case coreActionCompleted = "core_action_completed"
    case premiumFeatureAttempted = "premium_feature_attempted"
    case premiumFeatureUnlocked = "premium_feature_unlocked"
    case routineGenerated = "routine_generated"
    case routineViewed = "routine_viewed"
    case routineSectionSelected = "routine_section_selected"
    case routineViewAllOpened = "routine_view_all_opened"
    case routineQuickLogOpened = "routine_quick_log_opened"
    case nextTaskViewed = "next_task_viewed"
    case taskStarted = "task_started"
    case taskCompleted = "task_completed"
    case taskSkipped = "task_skipped"
    case taskRemindLater = "task_remind_later"
    case minimumRoutineOffered = "minimum_routine_offered"
    case minimumRoutineStarted = "minimum_routine_started"
    case minimumRoutineCompleted = "minimum_routine_completed"
    case minimumRoutineExited = "minimum_routine_exited"
    case routineStarted = "routine_started"
    case routineStepFeedback = "routine_step_feedback"
    case todayPlanCompleted = "today_plan_completed"
    case routineCoachOpened = "routine_coach_opened"
    case dailyRoutineCompleted = "daily_routine_completed"
    case streakExtended = "streak_extended"
    case streakBroken = "streak_broken"
    case meaningfulActionCompleted = "meaningful_action_completed"
    case weeklyReviewViewed = "weekly_review_viewed"
    case weeklyReviewCompleted = "weekly_review_completed"
    case routineAdaptationProposed = "routine_adaptation_proposed"
    case routineAdaptationApplied = "routine_adaptation_applied"
    case returnAfterInactivity = "return_after_inactivity"
    case progressBaselineRefreshed = "progress_baseline_refreshed"
    case nextBestActionViewed = "next_best_action_viewed"
    case nextBestActionCompleted = "next_best_action_completed"
    case notificationEffectivenessRecorded = "notification_effectiveness_recorded"
    case notificationSuppressed = "notification_suppressed"
    case d60RetentionSeen = "d60_retention_seen"
    case d90RetentionSeen = "d90_retention_seen"
    case sixMonthRetentionSeen = "six_month_retention_seen"
    case oneYearRetentionSeen = "one_year_retention_seen"
    case aiCoachMessageSent = "ai_coach_message_sent"
    case progressComparisonViewed = "progress_comparison_viewed"
    case premiumChallengeViewed = "premium_challenge_viewed"
    case premiumChallengeJoined = "premium_challenge_joined"
    case premiumChallengeProgressUpdated = "premium_challenge_progress_updated"
    case premiumChallengeRewardUnlocked = "premium_challenge_reward_unlocked"
    case d1RetentionSeen = "d1_retention_seen"
    case d3RetentionSeen = "d3_retention_seen"
    case d7RetentionSeen = "d7_retention_seen"
    case d14RetentionSeen = "d14_retention_seen"
    case d30RetentionSeen = "d30_retention_seen"
    case weeklyActive = "weekly_active"
    case streakStarted = "streak_started"
    case streakIncremented = "streak_incremented"
    case streakLost = "streak_lost"
    case streakRecovered = "streak_recovered"
    case notificationPermissionPrompted = "notification_permission_prompted"
    case notificationPermissionGranted = "notification_permission_granted"
    case notificationOpened = "notification_opened"
    case subscriptionRenewed = "subscription_renewed"
    case subscriptionCancelled = "subscription_cancelled"
    case billingIssueStarted = "billing_issue_started"
    case gracePeriodRecovered = "grace_period_recovered"
    case subscriptionExpired = "subscription_expired"
    case refundIssued = "refund_issued"
    case activationCompleted = "activation_completed"
    case premiumValueActivated = "premium_value_activated"
}

typealias AnalyticsEvent = AnalyticsEventName

enum AnalyticsPropertyKey: String {
    case analyticsSchemaVersion = "analytics_schema_version"
    case clientEventID = "client_event_id"
    case clientTimestamp = "client_timestamp"
    case timestamp
    case userID = "user_id"
    case anonymousID = "anonymous_id"
    case authState = "auth_state"
    case platform
    case osVersion = "os_version"
    case appBuild = "app_build"
    case buildNumber = "build_number"
    case appEnvironment = "app_environment"
    case deviceType = "device_type"
    case placement
    case planID = "plan_id"
    case price
    case billingPeriod = "billing_period"
    case sourceScreen = "source_screen"
    case appArea = "app_area"
    case experimentVariant = "experiment_variant"
    case paywallVariant = "paywall_variant"
    /// RevenueCat offering the paywall showed, so a price Experiment can be read in PostHog.
    case offeringID = "offering_id"
    case trigger
    case method
    case trialEligible = "trial_eligible"
    case productID = "product_id"
    case priceLocal = "price_local"
    case currency
    case planDuration = "plan_duration"
    case userEntitlement = "user_entitlement"
    case appVersion = "app_version"
    case countryBucket = "country_bucket"
    case installDate = "install_date"
    case daysSinceInstall = "days_since_install"
    case sessionsCount = "sessions_count"
    case scansCount = "scans_count"
    case routineCompletionCount = "routine_completion_count"
    case meaningfulActionsCount = "meaningful_actions_count"
    case currentStreak = "current_streak"
    case entitlement
    case pushOptIn = "push_opt_in"
    case onboardingGoal = "onboarding_goal"
    case source
    case error
    case screen
    case action
    case feature
    case result
    case reason
    case scanID = "scan_id"
    case scanType = "scan_type"
    case latencyMS = "latency_ms"
    case qualityScore = "quality_score"
    case errorCode = "error_code"
    case reportType = "report_type"
    case category
    case endpoint
    case httpStatus = "http_status"
    case durationMS = "duration_ms"
    case requestID = "request_id"
    case transactionID = "transaction_id"
    case originalTransactionID = "original_transaction_id"
    case failureReason = "failure_reason"
    case surface
    case sourceKind = "source_kind"
    case hasRealData = "has_real_data"
    case calibrationUsed = "calibration_used"
    case onboardingStep = "onboarding_step"
    case stepIndex = "step_index"
    case totalSteps = "total_steps"
    case stepDurationSeconds = "step_duration_seconds"
    case secondsSinceOnboardingStart = "seconds_since_onboarding_start"
    case onboardingDurationSeconds = "onboarding_duration_seconds"
    case onboardingActiveSeconds = "onboarding_active_seconds"
    case revenue
    case isFirstPurchase = "is_first_purchase"
    case isFirstScan = "is_first_scan"
}

protocol AnalyticsProvider {
    var isEnabled: Bool { get }

    func identifyUser(_ userID: String?)
    func setUserProperty(name: String, value: String?)
    func logEvent(name: String, properties: [String: Any])
}

private struct FirebaseAnalyticsProvider: AnalyticsProvider {
    var isEnabled: Bool {
        FirebaseBootstrapper.configure()
        return FirebaseBootstrapper.isReady && FirebaseBootstrapper.shouldCollectAnalytics
    }

    func identifyUser(_ userID: String?) {
        #if canImport(FirebaseAnalytics)
        Analytics.setUserID(userID)
        #else
        _ = userID
        #endif
    }

    func setUserProperty(name: String, value: String?) {
        #if canImport(FirebaseAnalytics)
        Analytics.setUserProperty(value, forName: name)
        #else
        _ = name
        _ = value
        #endif
    }

    func logEvent(name: String, properties: [String: Any]) {
        #if canImport(FirebaseAnalytics)
        Analytics.logEvent(name, parameters: properties)
        #else
        _ = name
        _ = properties
        #endif
    }
}

private struct PostHogAnalyticsProvider: AnalyticsProvider {
    var isEnabled: Bool {
        PostHogBootstrapper.configure()
        return PostHogBootstrapper.isReady && PostHogBootstrapper.shouldCollect
    }

    func identifyUser(_ userID: String?) {
        #if canImport(PostHog)
        if let userID, !userID.isEmpty {
            // identify() merges the anonymous pre-signup events into this person.
            PostHogSDK.shared.identify(
                userID,
                userProperties: nil,
                userPropertiesSetOnce: ["first_seen_app_version": AnalyticsManager.appVersion]
            )
        } else if PostHogSDK.shared.getDistinctId() != PostHogSDK.shared.getAnonymousId() {
            // Only reset after a real sign-out. The auth listener also reports "no user" on every
            // signed-out launch, and resetting then would split one onboarding user into many.
            PostHogSDK.shared.reset()
        }
        #else
        _ = userID
        #endif
    }

    func setUserProperty(name: String, value: String?) {
        #if canImport(PostHog)
        if let value {
            PostHogSDK.shared.setPersonProperties(userPropertiesToSet: [name: value])
        } else {
            PostHogSDK.shared.capture("$set", properties: ["$unset": [name]])
        }
        #else
        _ = name
        _ = value
        #endif
    }

    func logEvent(name: String, properties: [String: Any]) {
        #if canImport(PostHog)
        PostHogSDK.shared.capture(name, properties: properties)
        #else
        _ = name
        _ = properties
        #endif
    }
}

enum AnalyticsUserProperty: String, CaseIterable {
    case entitlement
    case planDuration = "plan_duration"
    case onboardingGoal = "onboarding_goal"
    case acquisitionSource = "acquisition_source"
    case paywallVariant = "paywall_variant"
    case onboardingVariant = "onboarding_variant"
    case trialEligible = "trial_eligible"
    case countryBucket = "country_bucket"
    case appEnvironment = "app_environment"
    case anonymousID = "anonymous_id"
    case pushOptIn = "push_opt_in"
    case first24hCoreActionCount = "first_24h_core_action_count"
    case sevenDayStreakBucket = "seven_day_streak_bucket"
    case isPremium = "is_premium"
}

@MainActor
final class AnalyticsManager {
    static let shared = AnalyticsManager()

    private static let anonymousIDDefaultsKey = "aiscend.analytics.anonymous_id"
    private static let sessionID = UUID().uuidString
    private static var identifiedUserID: String?
    private static var providers: [AnalyticsProvider] = [FirebaseAnalyticsProvider(), PostHogAnalyticsProvider()]

    private init() {}

    func logEvent(_ name: String, parameters: [String: Any] = [:]) {
        Self.logRaw(name, parameters: parameters)
    }

    func identifyUser(firebaseUID: String) {
        Self.setUserID(firebaseUID)
    }

    func clearUser() {
        Self.clearUser()
    }

    func setUserProperty(name: String, value: String?) {
        Self.setUserProperty(name: name, value: value)
    }

    func trackAppOpened() {
        Self.trackAppOpened()
    }

    func trackOnboardingStarted() {
        Self.trackOnboardingStarted()
    }

    func trackOnboardingCompleted() {
        Self.trackOnboardingCompleted()
    }

    func trackSignUp(method: String) {
        Self.trackSignUp(method: method)
    }

    func trackLogin(method: String) {
        Self.trackLogin(method: method)
    }

    func trackScanStarted(scanType: String) {
        Self.trackScanStarted(scanType: scanType)
    }

    func trackScanCompleted(scanType: String, latencyMs: Double, qualityScore: Double) {
        Self.trackScanCompleted(scanType: scanType, latencyMs: latencyMs, qualityScore: qualityScore)
    }

    func trackScanFailed(scanType: String, errorCode: String) {
        Self.trackScanFailed(scanType: scanType, errorCode: errorCode)
    }

    func trackReportViewed(reportType: String) {
        Self.trackReportViewed(reportType: reportType)
    }

    func trackRecommendationSaved(category: String) {
        Self.trackRecommendationSaved(category: category)
    }

    func trackPaywallViewed(sourceScreen: String) {
        Self.trackPaywallViewed(sourceScreen: sourceScreen)
    }

    func trackPurchaseCompleted(planId: String, price: Double, currency: String) {
        Self.trackPurchaseCompleted(planId: planId, price: price, currency: currency)
    }

    static func logEvent(_ name: String, parameters: [String: Any] = [:]) {
        shared.logEvent(name, parameters: parameters)
    }

    static func logEvent(name: String, properties: [String: Any] = [:]) {
        shared.logEvent(name, parameters: properties)
    }

    static func identifyUser(firebaseUID: String) {
        shared.identifyUser(firebaseUID: firebaseUID)
    }

    static func clearUser() {
        identifiedUserID = nil

        #if DEBUG
        print("AIscend analytics clear_user")
        #endif

        enabledProviders.forEach { $0.identifyUser(nil) }
        setUserProperty(.anonymousID, value: anonymousID)
    }

    static func resetUser() {
        clearUser()
    }

    static func configureProviders(_ nextProviders: [AnalyticsProvider]) {
        providers = nextProviders
    }

    static func setUserID(_ userID: String?) {
        let normalizedUserID = nonEmptyTrimmed(userID)
        identifiedUserID = normalizedUserID

        #if DEBUG
        print("AIscend analytics user_id:", normalizedUserID ?? "nil")
        #endif

        setUserProperty(.anonymousID, value: anonymousID)

        enabledProviders.forEach { $0.identifyUser(normalizedUserID) }
    }

    static func setUserProperty(_ property: AnalyticsUserProperty, value: String?) {
        setUserProperty(name: property.rawValue, value: value)
    }

    static func setUserProperty(name: String, value: String?) {
        let normalizedName = normalizedParameterKey(name)
        guard isAllowedParameterKey(normalizedName) else {
            return
        }
        let safeValue = value.map(privacySafeString)

        #if DEBUG
        print("AIscend analytics user_property:", normalizedName, safeValue ?? "nil")
        #endif

        enabledProviders.forEach { $0.setUserProperty(name: normalizedName, value: safeValue) }
    }

    static func configureDefaultUserProperties() {
        setUserProperty(.anonymousID, value: anonymousID)
        setUserProperty(.countryBucket, value: countryBucket)
        setUserProperty(.appEnvironment, value: appEnvironment)
        setUserProperty(.paywallVariant, value: RemoteConfigManager.shared.paywallVariant)
        PostHogBootstrapper.register([
            AnalyticsPropertyKey.paywallVariant.rawValue: RemoteConfigManager.shared.paywallVariant
        ])
    }

    static func updateEntitlementProperties(entitlement: UserEntitlement, plan: SubscriptionPlan) {
        setUserProperty(.entitlement, value: entitlement.rawValue)
        setUserProperty(.planDuration, value: plan.analyticsValue)
        PostHogBootstrapper.register([
            AnalyticsPropertyKey.entitlement.rawValue: entitlement.rawValue
        ])
    }

    static func log(_ event: AnalyticsEventName, parameters: [String: Any] = [:]) {
        logEvent(named: event.rawValue, parameters: parameters)
    }

    static func logRaw(_ eventName: String, parameters: [String: Any] = [:]) {
        let normalizedName = normalizedEventName(eventName)
        logEvent(named: normalizedName, parameters: parameters)
    }

    static func trackAppOpened() {
        logRaw("app_opened", parameters: [
            AnalyticsPropertyKey.appArea.rawValue: "lifecycle",
            AnalyticsPropertyKey.sourceScreen.rawValue: "app"
        ])
    }

    /// `onboarding_step_viewed` starts the screen clock; `_completed` and `_back` stop it and
    /// report `step_duration_seconds`, the foreground time spent on that screen.
    static func trackOnboardingStep(_ event: AnalyticsEventName, step: String, index: Int, total: Int) {
        var parameters: [String: Any] = [
            AnalyticsPropertyKey.onboardingStep.rawValue: step,
            AnalyticsPropertyKey.stepIndex.rawValue: index,
            AnalyticsPropertyKey.totalSteps.rawValue: total,
            AnalyticsPropertyKey.appArea.rawValue: "onboarding",
            AnalyticsPropertyKey.sourceScreen.rawValue: "onboarding"
        ]

        let clock = OnboardingAnalyticsClock.shared
        switch event {
        case .onboardingStepViewed, .onboardingIntroSlideViewed:
            clock.screenBegan(step)
        case .onboardingStepCompleted, .onboardingStepBack:
            if let seconds = clock.screenEnded(step) {
                parameters[AnalyticsPropertyKey.stepDurationSeconds.rawValue] = seconds
            }
        default:
            break
        }
        if let seconds = clock.secondsSinceStart() {
            parameters[AnalyticsPropertyKey.secondsSinceOnboardingStart.rawValue] = seconds
        }

        log(event, parameters: parameters)
    }

    /// Fires once per install so resumed onboarding sessions don't restart the funnel.
    static func trackOnboardingStarted() {
        OnboardingAnalyticsClock.shared.markStarted()

        let key = "aiscend.analytics.onboarding_started_logged"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)

        log(.onboardingStarted, parameters: [
            AnalyticsPropertyKey.appArea.rawValue: "onboarding",
            AnalyticsPropertyKey.sourceScreen.rawValue: "onboarding"
        ])
    }

    static func trackOnboardingIntroCompleted(totalSlides: Int) {
        log(.onboardingIntroCompleted, parameters: onboardingTimingParameters().merging([
            AnalyticsPropertyKey.totalSteps.rawValue: totalSlides,
            AnalyticsPropertyKey.appArea.rawValue: "onboarding",
            AnalyticsPropertyKey.sourceScreen.rawValue: "welcome"
        ]) { _, new in new })
    }

    /// Carries `onboarding_duration_seconds` (wall clock since start, including time away) and
    /// `onboarding_active_seconds` (foreground time on onboarding screens), then resets both.
    static func trackOnboardingCompleted(totalSteps: Int? = nil) {
        var parameters = onboardingTimingParameters()
        parameters[AnalyticsPropertyKey.appArea.rawValue] = "onboarding"
        parameters[AnalyticsPropertyKey.sourceScreen.rawValue] = "onboarding"
        if let totalSteps {
            parameters[AnalyticsPropertyKey.totalSteps.rawValue] = totalSteps
        }

        log(.onboardingCompleted, parameters: parameters)
        OnboardingAnalyticsClock.shared.reset()
    }

    private static func onboardingTimingParameters() -> [String: Any] {
        let clock = OnboardingAnalyticsClock.shared
        var parameters: [String: Any] = [
            AnalyticsPropertyKey.onboardingActiveSeconds.rawValue: clock.activeSeconds
        ]
        if let seconds = clock.secondsSinceStart() {
            parameters[AnalyticsPropertyKey.onboardingDurationSeconds.rawValue] = seconds
        }
        return parameters
    }

    static func trackSignUp(method: String) {
        logRaw(AnalyticsEventSignUp, parameters: [
            AnalyticsParameterMethod: sanitizedMethod(method),
            AnalyticsPropertyKey.appArea.rawValue: "auth",
            AnalyticsPropertyKey.sourceScreen.rawValue: "signup"
        ])
    }

    static func trackLogin(method: String) {
        logRaw(AnalyticsEventLogin, parameters: [
            AnalyticsParameterMethod: sanitizedMethod(method),
            AnalyticsPropertyKey.appArea.rawValue: "auth",
            AnalyticsPropertyKey.sourceScreen.rawValue: "login"
        ])
    }

    static func trackScanStarted(scanType: String) {
        logRaw("scan_started", parameters: [
            AnalyticsPropertyKey.scanType.rawValue: sanitizedCategory(scanType),
            AnalyticsPropertyKey.appArea.rawValue: "scan",
            AnalyticsPropertyKey.sourceScreen.rawValue: "scan"
        ])
    }

    static func trackScanCompleted(scanType: String, latencyMs: Double, qualityScore: Double) {
        logRaw("scan_completed", parameters: [
            AnalyticsPropertyKey.scanType.rawValue: sanitizedCategory(scanType),
            AnalyticsPropertyKey.latencyMS.rawValue: latencyMs,
            AnalyticsPropertyKey.qualityScore.rawValue: qualityScore,
            AnalyticsPropertyKey.appArea.rawValue: "scan",
            AnalyticsPropertyKey.sourceScreen.rawValue: "scan"
        ])
    }

    static func trackScanFailed(scanType: String, errorCode: String) {
        logRaw("scan_failed", parameters: [
            AnalyticsPropertyKey.scanType.rawValue: sanitizedCategory(scanType),
            AnalyticsPropertyKey.errorCode.rawValue: sanitizedCategory(errorCode),
            AnalyticsPropertyKey.appArea.rawValue: "scan",
            AnalyticsPropertyKey.sourceScreen.rawValue: "scan"
        ])
    }

    static func trackReportViewed(reportType: String) {
        logRaw("report_viewed", parameters: [
            AnalyticsPropertyKey.reportType.rawValue: sanitizedCategory(reportType),
            AnalyticsPropertyKey.appArea.rawValue: "report",
            AnalyticsPropertyKey.sourceScreen.rawValue: "report"
        ])
    }

    static func trackRecommendationSaved(category: String) {
        logRaw("recommendation_saved", parameters: [
            AnalyticsPropertyKey.category.rawValue: sanitizedCategory(category),
            AnalyticsPropertyKey.appArea.rawValue: "recommendations",
            AnalyticsPropertyKey.sourceScreen.rawValue: "report"
        ])
    }

    static func trackPaywallViewed(sourceScreen: String) {
        logRaw("paywall_viewed", parameters: [
            AnalyticsPropertyKey.appArea.rawValue: "revenue",
            AnalyticsPropertyKey.sourceScreen.rawValue: sanitizedCategory(sourceScreen)
        ])
    }

    static func trackPurchaseCompleted(planId: String, price: Double, currency: String) {
        logRaw(AnalyticsEventPurchase, parameters: [
            AnalyticsParameterTransactionID: UUID().uuidString,
            AnalyticsParameterAffiliation: "aiscend_ios",
            AnalyticsParameterValue: price,
            AnalyticsParameterCurrency: sanitizedCurrency(currency),
            AnalyticsPropertyKey.planID.rawValue: sanitizedCategory(planId),
            AnalyticsPropertyKey.appArea.rawValue: "revenue",
            AnalyticsPropertyKey.sourceScreen.rawValue: "paywall"
        ])
    }

    private static func logEvent(named eventName: String, parameters: [String: Any]) {
        logEvent(named: eventName, parameters: parameters, includeIdentity: true)
    }

    private static func logEvent(named eventName: String, parameters: [String: Any], includeIdentity: Bool) {
        let sanitized = eventParameters(parameters, includeIdentity: includeIdentity)

        #if DEBUG
        print("AIscend analytics event:", eventName, sanitized)
        #endif

        enabledProviders.forEach { $0.logEvent(name: eventName, properties: sanitized) }
    }

    static func logScreenViewed(_ screen: String, parameters: [String: Any] = [:]) {
        var params = parameters
        params[AnalyticsPropertyKey.screen.rawValue] = screen
        log(.screenViewed, parameters: params)
    }

    static func logPaywallEvent(
        _ event: AnalyticsEventName,
        placement: PaywallPlacement,
        product: StoreProductID? = nil,
        priceLocal: String? = nil,
        currency: String? = nil,
        extra: [String: Any] = [:]
    ) {
        var params = commonPaywallParameters(
            placement: placement,
            product: product,
            priceLocal: priceLocal,
            currency: currency
        )
        params.merge(extra) { _, new in new }
        logEvent(named: event.rawValue, parameters: params, includeIdentity: false)
    }

    static func logSubscriptionFunnelEvent(
        _ event: AnalyticsEventName,
        planID: String? = nil,
        price: String? = nil,
        currency: String? = nil,
        billingPeriod: String? = nil,
        sourceScreen: String? = nil,
        experimentVariant: String? = nil,
        extra: [String: Any] = [:]
    ) {
        var params = subscriptionFunnelParameters(
            planID: planID,
            price: price,
            currency: currency,
            billingPeriod: billingPeriod,
            sourceScreen: sourceScreen,
            experimentVariant: experimentVariant
        )
        params.merge(revenueParameters(for: event, price: price)) { _, new in new }
        params.merge(extra) { _, new in new }
        logEvent(named: event.rawValue, parameters: params, includeIdentity: false)
    }

    /// Logs a StoreKit renewal or refund once per transaction; `Transaction.updates` can
    /// redeliver the same transaction on later launches.
    static func logSubscriptionLifecycleEvent(
        _ event: AnalyticsEventName,
        productID: String,
        transactionID: String,
        price: String?,
        currency: String?
    ) {
        let defaults = UserDefaults.standard
        var logged = defaults.stringArray(forKey: loggedLifecycleTransactionsKey) ?? []
        let key = "\(event.rawValue):\(transactionID)"
        guard !logged.contains(key) else { return }
        logged.append(key)
        defaults.set(Array(logged.suffix(100)), forKey: loggedLifecycleTransactionsKey)

        logSubscriptionFunnelEvent(
            event,
            planID: productID,
            price: price,
            currency: currency,
            billingPeriod: StoreProductID(rawValue: productID)?.plan.analyticsValue,
            sourceScreen: "storekit_updates",
            extra: [AnalyticsPropertyKey.transactionID.rawValue: transactionID]
        )
    }

    /// Keys whose values always come from code enums (never user input), so a page named
    /// `gender` is reported as-is instead of being redacted as free text.
    private static let trustedCategoricalKeys: Set<String> = [
        AnalyticsPropertyKey.onboardingStep.rawValue
    ]

    private static let loggedLifecycleTransactionsKey = "aiscend.analytics.logged_lifecycle_transactions"
    private static let firstPurchaseLoggedKey = "aiscend.analytics.first_purchase_logged"

    /// Numeric `revenue` for PostHog revenue analytics, only on events that represent money moving.
    private static func revenueParameters(for event: AnalyticsEventName, price: String?) -> [String: Any] {
        guard let price, let amount = Double(price) else { return [:] }

        switch event {
        case .purchaseCompleted:
            let isFirstPurchase = !UserDefaults.standard.bool(forKey: firstPurchaseLoggedKey)
            UserDefaults.standard.set(true, forKey: firstPurchaseLoggedKey)
            return [
                AnalyticsPropertyKey.revenue.rawValue: amount,
                AnalyticsPropertyKey.isFirstPurchase.rawValue: isFirstPurchase
            ]
        case .subscriptionRenewed:
            return [AnalyticsPropertyKey.revenue.rawValue: amount]
        case .refundIssued:
            return [AnalyticsPropertyKey.revenue.rawValue: -amount]
        default:
            return [:]
        }
    }

    static func logSubscriptionFunnelEvent(
        _ event: AnalyticsEventName,
        placement: PaywallPlacement,
        product: StoreProductID? = nil,
        price: String? = nil,
        currency: String? = nil,
        extra: [String: Any] = [:]
    ) {
        logSubscriptionFunnelEvent(
            event,
            planID: product?.rawValue,
            price: price,
            currency: currency,
            billingPeriod: product?.plan.analyticsValue,
            sourceScreen: placement.trigger,
            experimentVariant: RemoteConfigManager.shared.paywallVariant,
            extra: extra
        )
    }

    static func logPaywallViewed(placement: PaywallPlacement, product: StoreProductID? = nil) {
        notePaywallViewed()
        logSubscriptionFunnelEvent(.paywallViewed, placement: placement, product: product)
    }

    static func logPaywallCTAClicked(
        placement: PaywallPlacement,
        product: StoreProductID? = nil,
        price: String? = nil,
        currency: String? = nil
    ) {
        logSubscriptionFunnelEvent(
            .paywallCtaClicked,
            placement: placement,
            product: product,
            price: price,
            currency: currency
        )
    }

    static func logPricingOptionSelected(
        placement: PaywallPlacement,
        product: StoreProductID,
        price: String? = nil,
        currency: String? = nil
    ) {
        logSubscriptionFunnelEvent(
            .pricingOptionSelected,
            placement: placement,
            product: product,
            price: price,
            currency: currency
        )
    }

    static func logPremiumFeatureAttempted(placement: PaywallPlacement, source: String? = nil) {
        var params = commonPaywallParameters(placement: placement)
        if let source {
            params[AnalyticsPropertyKey.source.rawValue] = source
        }
        logEvent(named: AnalyticsEventName.premiumFeatureAttempted.rawValue, parameters: params, includeIdentity: false)
    }

    static func logRetentionEvent(_ event: AnalyticsEventName, snapshot: RetentionAnalyticsSnapshot) {
        log(event, parameters: retentionParameters(snapshot))
    }

    static func noteAssessmentCompleted() {
        ActivationState.shared.assessmentCompleted = true
        evaluateActivation()
    }

    static func noteResultPreviewSeen() {
        ActivationState.shared.resultPreviewSeen = true
        evaluateActivation()
    }

    static func notePaywallViewed() {
        ActivationState.shared.paywallViewed = true
        evaluateActivation()
    }

    static func notePremiumFeatureAttempted() {
        ActivationState.shared.premiumFeatureAttempted = true
        evaluateActivation()
    }

    static func evaluateActivation() {
        guard ActivationState.shared.isActivated, !ActivationState.shared.activationLogged else {
            return
        }
        ActivationState.shared.activationLogged = true
        RetentionAnalyticsManager.shared.markActivated()
        log(.activationCompleted)
    }

    static func commonPaywallParameters(
        placement: PaywallPlacement,
        product: StoreProductID? = nil,
        priceLocal: String? = nil,
        currency: String? = nil
    ) -> [String: Any] {
        let entitlement = PremiumAccessManager.shared.isPremium ? UserEntitlement.premium.rawValue : UserEntitlement.free.rawValue
        let plan = product?.plan.analyticsValue ?? SubscriptionPlan.none.analyticsValue

        return [
            AnalyticsPropertyKey.placement.rawValue: placement.rawValue,
            AnalyticsPropertyKey.paywallVariant.rawValue: RemoteConfigManager.shared.paywallVariant,
            AnalyticsPropertyKey.offeringID.rawValue: PremiumAccessManager.shared.paywallOffering.identifier,
            AnalyticsPropertyKey.trigger.rawValue: placement.trigger,
            AnalyticsPropertyKey.trialEligible.rawValue: false,
            AnalyticsPropertyKey.productID.rawValue: product?.rawValue ?? "",
            AnalyticsPropertyKey.priceLocal.rawValue: priceLocal ?? "",
            AnalyticsPropertyKey.currency.rawValue: currency ?? "",
            AnalyticsPropertyKey.planDuration.rawValue: plan,
            AnalyticsPropertyKey.userEntitlement.rawValue: entitlement,
            AnalyticsPropertyKey.appVersion.rawValue: appVersion,
            AnalyticsPropertyKey.countryBucket.rawValue: countryBucket
        ]
    }

    static func subscriptionFunnelParameters(
        planID: String? = nil,
        price: String? = nil,
        currency: String? = nil,
        billingPeriod: String? = nil,
        sourceScreen: String? = nil,
        experimentVariant: String? = nil
    ) -> [String: Any] {
        [
            AnalyticsPropertyKey.planID.rawValue: planID ?? "",
            AnalyticsPropertyKey.price.rawValue: price ?? "",
            AnalyticsPropertyKey.currency.rawValue: currency ?? "",
            AnalyticsPropertyKey.billingPeriod.rawValue: billingPeriod ?? "",
            AnalyticsPropertyKey.sourceScreen.rawValue: sourceScreen ?? "",
            AnalyticsPropertyKey.experimentVariant.rawValue: experimentVariant ?? RemoteConfigManager.shared.paywallVariant,
            AnalyticsPropertyKey.offeringID.rawValue: PremiumAccessManager.shared.paywallOffering.identifier
        ]
    }

    static func retentionParameters(_ snapshot: RetentionAnalyticsSnapshot) -> [String: Any] {
        [
            AnalyticsPropertyKey.installDate.rawValue: snapshot.installDateString,
            AnalyticsPropertyKey.daysSinceInstall.rawValue: snapshot.daysSinceInstall,
            AnalyticsPropertyKey.sessionsCount.rawValue: snapshot.sessionCount,
            AnalyticsPropertyKey.scansCount.rawValue: snapshot.scanCompletions,
            AnalyticsPropertyKey.routineCompletionCount.rawValue: snapshot.routineCompletions,
            AnalyticsPropertyKey.meaningfulActionsCount.rawValue: snapshot.meaningfulActions,
            AnalyticsPropertyKey.currentStreak.rawValue: snapshot.streakCount,
            AnalyticsPropertyKey.entitlement.rawValue: PremiumAccessManager.shared.isPremium ? UserEntitlement.premium.rawValue : UserEntitlement.free.rawValue,
            AnalyticsPropertyKey.pushOptIn.rawValue: snapshot.pushOptIn,
            AnalyticsPropertyKey.onboardingGoal.rawValue: snapshot.onboardingGoal
        ]
    }

    nonisolated static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
    }

    nonisolated static var appBuild: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
    }

    static var countryBucket: String {
        Locale.current.region?.identifier ?? "unknown"
    }

    static var appEnvironment: String {
        #if DEBUG
        "dev"
        #else
        "prod"
        #endif
    }

    static var anonymousID: String {
        let defaults = UserDefaults.standard
        if let existing = defaults.string(forKey: anonymousIDDefaultsKey), !existing.isEmpty {
            return existing
        }

        let created = UUID().uuidString
        defaults.set(created, forKey: anonymousIDDefaultsKey)
        return created
    }

    private static var enabledProviders: [AnalyticsProvider] {
        providers.filter { $0.isEnabled }
    }

    static func privacySafePaywallParameters(_ parameters: [String: Any]) -> [String: Any] {
        eventParameters(parameters, includeIdentity: false)
    }

    private static func eventParameters(_ parameters: [String: Any], includeIdentity: Bool = true) -> [String: Any] {
        var merged = sanitizedParameters(parameters)
        if !includeIdentity {
            merged = merged.filter { !isProhibitedPaywallProperty($0.key) }
        }

        for pair in baseParameters(includeIdentity: includeIdentity) {
            if merged[pair.key] == nil {
                merged[pair.key] = pair.value
            }
        }

        return merged
    }

    private static func isProhibitedPaywallProperty(_ key: String) -> Bool {
        let normalized = normalizedParameterKey(key)
        return normalized == AnalyticsPropertyKey.userID.rawValue
            || normalized == AnalyticsPropertyKey.anonymousID.rawValue
            || normalized.contains("account_id")
            || normalized.contains("email")
            || normalized.contains("scan_id")
            || normalized.contains("face_image")
            || normalized.contains("measurement")
            || normalized.contains("score")
    }

    private static func baseParameters(includeIdentity: Bool = true) -> [String: Any] {
        let timestamp = ISO8601DateFormatter().string(from: Date())

        let base: [String: Any] = [
            AnalyticsPropertyKey.analyticsSchemaVersion.rawValue: AnalyticsSchema.version,
            AnalyticsPropertyKey.clientEventID.rawValue: UUID().uuidString,
            AnalyticsPropertyKey.clientTimestamp.rawValue: timestamp,
            AnalyticsPropertyKey.timestamp.rawValue: timestamp,
            AnalyticsPropertyKey.authState.rawValue: currentAuthState,
            AnalyticsPropertyKey.platform.rawValue: AnalyticsSchema.platform,
            AnalyticsPropertyKey.appArea.rawValue: "general",
            AnalyticsPropertyKey.sourceScreen.rawValue: "unknown",
            AnalyticsPropertyKey.osVersion.rawValue: ProcessInfo.processInfo.operatingSystemVersionString,
            AnalyticsPropertyKey.appVersion.rawValue: appVersion,
            AnalyticsPropertyKey.appBuild.rawValue: appBuild,
            AnalyticsPropertyKey.buildNumber.rawValue: appBuild,
            AnalyticsPropertyKey.appEnvironment.rawValue: appEnvironment,
            AnalyticsPropertyKey.deviceType.rawValue: deviceType,
            "session_id": sessionID
        ]
        return includeIdentity ? base.merging(identityParameters) { _, new in new } : base
    }

    private static var identityParameters: [String: Any] {
        if let userID = currentUserID {
            return [AnalyticsPropertyKey.userID.rawValue: userID]
        }

        return [AnalyticsPropertyKey.anonymousID.rawValue: anonymousID]
    }

    private static var currentUserID: String? {
        if let identifiedUserID {
            return identifiedUserID
        }

        #if canImport(FirebaseAuth)
        guard FirebaseBootstrapper.isReady else {
            FirebaseBootstrapper.configure()
            guard FirebaseBootstrapper.isReady else {
                return nil
            }
            return nonEmptyTrimmed(Auth.auth().currentUser?.uid)
        }

        return nonEmptyTrimmed(Auth.auth().currentUser?.uid)
        #else
        return nil
        #endif
    }

    private static var currentAuthState: String {
        currentUserID == nil ? "anonymous" : "authenticated"
    }

    private static var deviceType: String {
        #if canImport(UIKit)
        UIDevice.current.model
        #else
        "apple"
        #endif
    }

    private static func sanitizedParameters(_ parameters: [String: Any]) -> [String: Any] {
        parameters.reduce(into: [String: Any]()) { result, pair in
            let normalizedKey = normalizedParameterKey(pair.key)
            guard !normalizedKey.hasPrefix("$"), isAllowedParameterKey(normalizedKey) else {
                return
            }

            switch pair.value {
            case let value as String where trustedCategoricalKeys.contains(normalizedKey):
                result[normalizedKey] = String(value.prefix(100))
            case let value as String:
                result[normalizedKey] = privacySafeString(value)
            case let value as Bool:
                result[normalizedKey] = value
            case let value as Int:
                result[normalizedKey] = value
            case let value as Int64:
                result[normalizedKey] = value
            case let value as Double:
                result[normalizedKey] = value
            case let value as Float:
                result[normalizedKey] = Double(value)
            case let value as Date:
                result[normalizedKey] = ISO8601DateFormatter().string(from: value)
            default:
                result[normalizedKey] = privacySafeString(String(describing: pair.value))
            }
        }
    }

    private static func normalizedEventName(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_"))
        let normalized = value
            .unicodeScalars
            .map { allowed.contains($0) ? Character($0) : "_" }
            .reduce(into: "") { $0.append($1) }
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))

        return String((normalized.isEmpty ? "aiscend_event" : normalized).prefix(40))
    }

    private static func normalizedParameterKey(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_"))
        let normalized = value
            .unicodeScalars
            .map { allowed.contains($0) ? Character($0) : "_" }
            .reduce(into: "") { $0.append($1) }
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))

        return String((normalized.isEmpty ? "property" : normalized).prefix(40))
    }

    /// Blocks keys that could carry personal data. Multi-word entries match a key that contains
    /// them; single words must match a whole `_`-separated token so `screen_name` or `page` pass.
    static func isAllowedParameterKey(_ key: String) -> Bool {
        let blockedPhrases = [
            "age_estimate",
            "appearance_label",
            "display_name",
            "face_image",
            "face_photo",
            "first_name",
            "full_name",
            "image_data",
            "image_url",
            "last_name",
            "photo_url",
            "raw_text",
            "selfie_url",
            "user_name",
            "user_text"
        ]
        let blockedTokens: Set<String> = [
            "address",
            "authorization",
            "birthdate",
            "conversation",
            "diagnosis",
            "email",
            "ethnicity",
            "gender",
            "health",
            "medical",
            "message",
            "nonce",
            "password",
            "phone",
            "prompt",
            "race",
            "selfie",
            "sensitive",
            "symptom",
            "token",
            "transcript"
        ]

        let lowercased = key.lowercased()
        if lowercased == "name" || blockedPhrases.contains(where: { lowercased.contains($0) }) {
            return false
        }
        return tokens(in: lowercased).isDisjoint(with: blockedTokens)
    }

    static func privacySafeString(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if looksLikeEmail(trimmed) || containsSensitiveFreeText(trimmed) {
            return "[redacted]"
        }

        return String(trimmed.prefix(100))
    }

    private static func sanitizedMethod(_ value: String) -> String {
        sanitizedCategory(value, fallback: "unknown")
    }

    private static func sanitizedCurrency(_ value: String) -> String {
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let allowed = CharacterSet.uppercaseLetters
        let safe = normalized.unicodeScalars.allSatisfy { allowed.contains($0) } && normalized.count == 3
        return safe ? normalized : "USD"
    }

    private static func sanitizedCategory(_ value: String, fallback: String = "unknown") -> String {
        let lowercased = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lowercased.isEmpty, !containsSensitiveFreeText(lowercased), !looksLikeEmail(lowercased) else {
            return fallback
        }

        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-"))
        let normalized = lowercased
            .unicodeScalars
            .map { allowed.contains($0) ? Character($0) : "_" }
            .reduce(into: "") { $0.append($1) }
            .trimmingCharacters(in: CharacterSet(charactersIn: "_-"))

        return String((normalized.isEmpty ? fallback : normalized).prefix(40))
    }

    private static func nonEmptyTrimmed(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func looksLikeEmail(_ value: String) -> Bool {
        value.range(
            of: #"^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$"#,
            options: [.regularExpression, .caseInsensitive]
        ) != nil
    }

    /// Whole-word match so category values such as `onboarding_page` or `usage` are not redacted.
    static func containsSensitiveFreeText(_ value: String) -> Bool {
        let sensitiveWords: Set<String> = [
            "acne",
            "asymmetry",
            "attractive",
            "birthmark",
            "condition",
            "diagnosis",
            "disorder",
            "ethnicity",
            "gender",
            "health",
            "medical",
            "melasma",
            "pigmentation",
            "race",
            "rosacea",
            "scar",
            "symptom",
            "wrinkle"
        ]

        let lowercased = value.lowercased()
        if lowercased.contains("face shape") {
            return true
        }
        return !tokens(in: lowercased).isDisjoint(with: sensitiveWords)
    }

    private static func tokens(in value: String) -> Set<String> {
        Set(value.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
    }
}

private final class ActivationState {
    static let shared = ActivationState()

    var assessmentCompleted: Bool {
        get { defaults.bool(forKey: "aiscend.activation.assessment_completed") }
        set { defaults.set(newValue, forKey: "aiscend.activation.assessment_completed") }
    }

    var resultPreviewSeen: Bool {
        get { defaults.bool(forKey: "aiscend.activation.result_preview_seen") }
        set { defaults.set(newValue, forKey: "aiscend.activation.result_preview_seen") }
    }

    var paywallViewed: Bool {
        get { defaults.bool(forKey: "aiscend.activation.paywall_viewed") }
        set { defaults.set(newValue, forKey: "aiscend.activation.paywall_viewed") }
    }

    var premiumFeatureAttempted: Bool {
        get { defaults.bool(forKey: "aiscend.activation.premium_feature_attempted") }
        set { defaults.set(newValue, forKey: "aiscend.activation.premium_feature_attempted") }
    }

    var activationLogged: Bool {
        get { defaults.bool(forKey: "aiscend.activation.logged") }
        set { defaults.set(newValue, forKey: "aiscend.activation.logged") }
    }

    var isActivated: Bool {
        assessmentCompleted
            && resultPreviewSeen
            && (paywallViewed || premiumFeatureAttempted)
    }

    private let defaults = UserDefaults.standard
}

/// Times onboarding for analytics. Two totals are kept because they answer different questions:
/// - wall-clock time since onboarding started, which includes days away from the app, and
/// - active time, the sum of foreground time spent on each screen, which is the honest
///   "how long does onboarding take" number.
///
/// Totals persist across launches so a user who resumes onboarding tomorrow still reports the
/// whole journey. The per-screen clock lives in memory and pauses while the app is backgrounded.
@MainActor
final class OnboardingAnalyticsClock {
    static let shared = OnboardingAnalyticsClock()

    private enum Keys {
        static let startedAt = "aiscend.analytics.onboarding_started_at"
        static let activeSeconds = "aiscend.analytics.onboarding_active_seconds"
    }

    private let defaults: UserDefaults
    private let isAppActive: () -> Bool
    private var screen: String?
    private var screenElapsed: TimeInterval = 0
    private var screenResumedAt: Date?
    private var observers: [NSObjectProtocol] = []

    init(defaults: UserDefaults = .standard, isAppActive: (() -> Bool)? = nil) {
        self.defaults = defaults
        self.isAppActive = isAppActive ?? { Self.appIsActive() }
        observeAppLifecycle()
    }

    /// Records the first moment of onboarding. Later calls keep the original start.
    func markStarted(now: Date = Date()) {
        guard defaults.object(forKey: Keys.startedAt) == nil else { return }
        defaults.set(now.timeIntervalSince1970, forKey: Keys.startedAt)
    }

    func secondsSinceStart(now: Date = Date()) -> Double? {
        guard let startedAt = defaults.object(forKey: Keys.startedAt) as? Double else { return nil }
        return Self.rounded(max(now.timeIntervalSince1970 - startedAt, 0))
    }

    var activeSeconds: Double {
        Self.rounded(defaults.double(forKey: Keys.activeSeconds))
    }

    /// Starts timing `name`. A different screen still being timed is ended first, so swiping
    /// between intro slides still counts toward the active total.
    func screenBegan(_ name: String, now: Date = Date()) {
        guard screen != name else { return }
        if let previous = screen {
            screenEnded(previous, now: now)
        }
        screen = name
        screenElapsed = 0
        screenResumedAt = isAppActive() ? now : nil
    }

    /// Stops timing `name`, adds it to the active total and returns its foreground seconds.
    /// Returns nil when `name` was not the screen being timed.
    @discardableResult
    func screenEnded(_ name: String, now: Date = Date()) -> Double? {
        guard screen == name else { return nil }
        let elapsed = screenElapsed + (screenResumedAt.map { now.timeIntervalSince($0) } ?? 0)
        screen = nil
        screenElapsed = 0
        screenResumedAt = nil

        defaults.set(defaults.double(forKey: Keys.activeSeconds) + elapsed, forKey: Keys.activeSeconds)
        return Self.rounded(elapsed)
    }

    /// Clears the totals once onboarding has been reported as completed.
    func reset() {
        screen = nil
        screenElapsed = 0
        screenResumedAt = nil
        defaults.removeObject(forKey: Keys.startedAt)
        defaults.removeObject(forKey: Keys.activeSeconds)
    }

    func pause(now: Date = Date()) {
        guard let resumedAt = screenResumedAt else { return }
        screenElapsed += now.timeIntervalSince(resumedAt)
        screenResumedAt = nil
    }

    func resume(now: Date = Date()) {
        guard screen != nil, screenResumedAt == nil else { return }
        screenResumedAt = now
    }

    private static func appIsActive() -> Bool {
        #if canImport(UIKit)
        UIApplication.shared.applicationState == .active
        #else
        true
        #endif
    }

    private func observeAppLifecycle() {
        #if canImport(UIKit)
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.pause() }
            },
            center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.resume() }
            }
        ]
        #endif
    }

    private static func rounded(_ seconds: TimeInterval) -> Double {
        (seconds * 10).rounded() / 10
    }
}
