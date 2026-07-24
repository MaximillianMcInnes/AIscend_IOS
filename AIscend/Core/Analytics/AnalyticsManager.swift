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
    case onboardingStepCompleted = "onboarding_step_completed"
    case onboardingCompleted = "onboarding_completed"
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
    case paywallCtaClicked = "paywall_cta_clicked"
    case paywallDismissed = "paywall_dismissed"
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

enum AnalyticsUserProperty: String, CaseIterable {
    case entitlement
    case planDuration = "plan_duration"
    case onboardingGoal = "onboarding_goal"
    case acquisitionSource = "acquisition_source"
    case paywallVariant = "paywall_variant"
    case trialEligible = "trial_eligible"
    case countryBucket = "country_bucket"
    case appEnvironment = "app_environment"
    case anonymousID = "anonymous_id"
    case pushOptIn = "push_opt_in"
    case first24hCoreActionCount = "first_24h_core_action_count"
    case sevenDayStreakBucket = "seven_day_streak_bucket"
}

@MainActor
final class AnalyticsManager {
    static let shared = AnalyticsManager()

    private static let anonymousIDDefaultsKey = "aiscend.analytics.anonymous_id"
    private static let sessionID = UUID().uuidString
    private static var identifiedUserID: String?
    private static var providers: [AnalyticsProvider] = [FirebaseAnalyticsProvider()]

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
        print("AIScend analytics clear_user")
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
        print("AIScend analytics user_id:", normalizedUserID ?? "nil")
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
        print("AIScend analytics user_property:", normalizedName, safeValue ?? "nil")
        #endif

        enabledProviders.forEach { $0.setUserProperty(name: normalizedName, value: safeValue) }
    }

    static func configureDefaultUserProperties() {
        setUserProperty(.anonymousID, value: anonymousID)
        setUserProperty(.countryBucket, value: countryBucket)
        setUserProperty(.appEnvironment, value: appEnvironment)
        setUserProperty(.paywallVariant, value: RemoteConfigManager.shared.paywallVariant)
    }

    static func updateEntitlementProperties(entitlement: UserEntitlement, plan: SubscriptionPlan) {
        setUserProperty(.entitlement, value: entitlement.rawValue)
        setUserProperty(.planDuration, value: plan.analyticsValue)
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

    static func trackOnboardingStarted() {
        logRaw("onboarding_started", parameters: [
            AnalyticsPropertyKey.appArea.rawValue: "onboarding",
            AnalyticsPropertyKey.sourceScreen.rawValue: "onboarding"
        ])
    }

    static func trackOnboardingCompleted() {
        logRaw("onboarding_completed", parameters: [
            AnalyticsPropertyKey.appArea.rawValue: "onboarding",
            AnalyticsPropertyKey.sourceScreen.rawValue: "onboarding"
        ])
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
        let sanitized = eventParameters(parameters)

        #if DEBUG
        print("AIScend analytics event:", eventName, sanitized)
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
        log(event, parameters: params)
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
        params.merge(extra) { _, new in new }
        log(event, parameters: params)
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
        log(.premiumFeatureAttempted, parameters: params)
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
        let entitlement = EntitlementManager.shared.currentEntitlement.rawValue
        let plan = product?.plan.analyticsValue ?? EntitlementManager.shared.currentPlan.analyticsValue

        return [
            AnalyticsPropertyKey.placement.rawValue: placement.rawValue,
            AnalyticsPropertyKey.paywallVariant.rawValue: RemoteConfigManager.shared.paywallVariant,
            AnalyticsPropertyKey.trigger.rawValue: placement.trigger,
            AnalyticsPropertyKey.trialEligible.rawValue: RemoteConfigManager.shared.trialLengthDays > 0,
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
            AnalyticsPropertyKey.userID.rawValue: currentUserID ?? "",
            AnalyticsPropertyKey.planID.rawValue: planID ?? "",
            AnalyticsPropertyKey.price.rawValue: price ?? "",
            AnalyticsPropertyKey.currency.rawValue: currency ?? "",
            AnalyticsPropertyKey.billingPeriod.rawValue: billingPeriod ?? "",
            AnalyticsPropertyKey.sourceScreen.rawValue: sourceScreen ?? "",
            AnalyticsPropertyKey.experimentVariant.rawValue: experimentVariant ?? RemoteConfigManager.shared.paywallVariant
        ]
    }

    static func retentionParameters(_ snapshot: RetentionAnalyticsSnapshot) -> [String: Any] {
        [
            AnalyticsPropertyKey.installDate.rawValue: snapshot.installDateString,
            AnalyticsPropertyKey.daysSinceInstall.rawValue: snapshot.daysSinceInstall,
            AnalyticsPropertyKey.sessionsCount.rawValue: snapshot.sessionCount,
            AnalyticsPropertyKey.scansCount.rawValue: snapshot.scanCompletions,
            AnalyticsPropertyKey.routineCompletionCount.rawValue: snapshot.routineCompletions,
            AnalyticsPropertyKey.currentStreak.rawValue: snapshot.streakCount,
            AnalyticsPropertyKey.entitlement.rawValue: EntitlementManager.shared.currentEntitlement.rawValue,
            AnalyticsPropertyKey.pushOptIn.rawValue: snapshot.pushOptIn,
            AnalyticsPropertyKey.onboardingGoal.rawValue: snapshot.onboardingGoal
        ]
    }

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
    }

    static var appBuild: String {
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

    private static func eventParameters(_ parameters: [String: Any]) -> [String: Any] {
        var merged = sanitizedParameters(parameters)

        for pair in baseParameters() {
            if merged[pair.key] == nil {
                merged[pair.key] = pair.value
            }
        }

        return merged
    }

    private static func baseParameters() -> [String: Any] {
        let timestamp = ISO8601DateFormatter().string(from: Date())

        return [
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
        ].merging(identityParameters) { _, new in new }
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

    private static func isAllowedParameterKey(_ key: String) -> Bool {
        let blockedFragments = [
            "address",
            "age_estimate",
            "appearance_label",
            "authorization",
            "birthdate",
            "condition",
            "conversation",
            "diagnosis",
            "display_name",
            "email",
            "ethnicity",
            "face_image",
            "face_photo",
            "full_name",
            "gender",
            "health",
            "image",
            "image_data",
            "image_url",
            "last_name",
            "medical",
            "message",
            "name",
            "nonce",
            "password",
            "phone",
            "photo_url",
            "prompt",
            "race",
            "raw_text",
            "selfie",
            "selfie_url",
            "sensitive",
            "symptom",
            "token",
            "transcript",
            "user_text"
        ]

        return !blockedFragments.contains { key.localizedCaseInsensitiveContains($0) }
    }

    private static func privacySafeString(_ value: String) -> String {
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

    private static func containsSensitiveFreeText(_ value: String) -> Bool {
        let sensitiveFragments = [
            "acne",
            "age",
            "asymmetry",
            "attractive",
            "birthmark",
            "condition",
            "diagnosis",
            "disorder",
            "ethnicity",
            "face shape",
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

        return sensitiveFragments.contains { value.localizedCaseInsensitiveContains($0) }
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
