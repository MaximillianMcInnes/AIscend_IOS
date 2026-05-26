//
//  AnalyticsManager.swift
//  AIscend
//

import Foundation

#if canImport(FirebaseAnalytics)
import FirebaseAnalytics
#endif

enum AnalyticsEventName: String, CaseIterable {
    case appInstalledAttributed = "app_installed_attributed"
    case sessionStarted = "session_started"
    case appOpened = "app_opened"
    case appBackgrounded = "app_backgrounded"
    case onboardingStarted = "onboarding_started"
    case onboardingStepCompleted = "onboarding_step_completed"
    case onboardingCompleted = "onboarding_completed"
    case assessmentStarted = "assessment_started"
    case assessmentCompleted = "assessment_completed"
    case resultPreviewSeen = "result_preview_seen"
    case scanCompleted = "scan_completed"
    case scanFailed = "scan_failed"
    case paywallViewed = "paywall_viewed"
    case paywallDismissed = "paywall_dismissed"
    case planSelected = "plan_selected"
    case checkoutStarted = "checkout_started"
    case trialStarted = "trial_started"
    case initialPurchase = "initial_purchase"
    case purchaseFailed = "purchase_failed"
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
    case billingIssueStarted = "billing_issue_started"
    case gracePeriodRecovered = "grace_period_recovered"
    case subscriptionExpired = "subscription_expired"
    case refundIssued = "refund_issued"
    case activationCompleted = "activation_completed"
}

enum AnalyticsPropertyKey: String {
    case placement
    case paywallVariant = "paywall_variant"
    case trigger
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
    case pushOptIn = "push_opt_in"
    case first24hCoreActionCount = "first_24h_core_action_count"
    case sevenDayStreakBucket = "seven_day_streak_bucket"
}

@MainActor
enum AnalyticsManager {
    static func setUserID(_ userID: String?) {
        #if DEBUG
        print("AIScend analytics user_id:", userID ?? "nil")
        #endif

        #if canImport(FirebaseAnalytics)
        guard canUseFirebaseAnalytics else {
            return
        }
        Analytics.setUserID(userID)
        #else
        _ = userID
        #endif
    }

    static func setUserProperty(_ property: AnalyticsUserProperty, value: String?) {
        #if DEBUG
        print("AIScend analytics user_property:", property.rawValue, value ?? "nil")
        #endif

        #if canImport(FirebaseAnalytics)
        guard canUseFirebaseAnalytics else {
            return
        }
        Analytics.setUserProperty(value, forName: property.rawValue)
        #else
        _ = property
        _ = value
        #endif
    }

    static func configureDefaultUserProperties() {
        setUserProperty(.countryBucket, value: countryBucket)
        setUserProperty(.appEnvironment, value: appEnvironment)
        setUserProperty(.paywallVariant, value: RemoteConfigManager.shared.paywallVariant)
    }

    static func updateEntitlementProperties(entitlement: UserEntitlement, plan: SubscriptionPlan) {
        setUserProperty(.entitlement, value: entitlement.rawValue)
        setUserProperty(.planDuration, value: plan.analyticsValue)
    }

    static func log(_ event: AnalyticsEventName, parameters: [String: Any] = [:]) {
        let sanitized = sanitizedParameters(parameters)

        #if DEBUG
        print("AIScend analytics event:", event.rawValue, sanitized)
        #endif

        #if canImport(FirebaseAnalytics)
        guard canUseFirebaseAnalytics else {
            return
        }
        Analytics.logEvent(event.rawValue, parameters: sanitized)
        #else
        _ = event
        _ = sanitized
        #endif
    }

    static func logRaw(_ eventName: String, parameters: [String: Any] = [:]) {
        let sanitized = sanitizedParameters(parameters)
        let normalizedName = normalizedEventName(eventName)

        #if DEBUG
        print("AIScend analytics event:", normalizedName, sanitized)
        #endif

        #if canImport(FirebaseAnalytics)
        guard canUseFirebaseAnalytics else {
            return
        }
        Analytics.logEvent(normalizedName, parameters: sanitized)
        #else
        _ = normalizedName
        _ = sanitized
        #endif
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
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        return [version, build].compactMap { $0 }.joined(separator: ".")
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

    private static var canUseFirebaseAnalytics: Bool {
        FirebaseBootstrapper.configure()
        return FirebaseBootstrapper.isReady && FirebaseBootstrapper.shouldCollectAnalytics
    }

    private static func sanitizedParameters(_ parameters: [String: Any]) -> [String: Any] {
        parameters.reduce(into: [String: Any]()) { result, pair in
            guard !pair.key.hasPrefix("$") else {
                return
            }

            switch pair.value {
            case let value as String:
                result[pair.key] = String(value.prefix(100))
            case let value as Bool:
                result[pair.key] = value
            case let value as Int:
                result[pair.key] = value
            case let value as Int64:
                result[pair.key] = value
            case let value as Double:
                result[pair.key] = value
            case let value as Float:
                result[pair.key] = Double(value)
            case let value as Date:
                result[pair.key] = ISO8601DateFormatter().string(from: value)
            default:
                result[pair.key] = String(describing: pair.value).prefix(100).description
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
