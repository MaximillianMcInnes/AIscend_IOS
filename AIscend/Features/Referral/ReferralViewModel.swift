//
//  ReferralViewModel.swift
//  AIscend
//

import Foundation
import SwiftUI
import UIKit

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

@MainActor
final class ReferralViewModel: ObservableObject {
    @Published var referralCode: String? {
        didSet { AIscendShareLinks.cachedReferralCode = referralCode }
    }
    @Published var enteredReferralCode: String = ""
    @Published var qualifiedCount: Int = 0
    @Published var unlockedMilestones: [Int] = []
    @Published var badges: [String] = []
    @Published var animatedProfileGlow: Bool = false
    @Published var dashboardTheme: Bool = false
    @Published var betaAccess: Bool = false
    @Published var premiumBoost: Bool = false
    @Published var ambassador: Bool = false
    @Published var hasPremium: Bool = false
    @Published var premiumUntil: String?
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    @Published var successMessage: String?
    @Published var lastRedeemResult: ReferralRedeemResponse?
    @Published var shareItems: [Any]?

    private let service: ReferralService
    private var userListener: ListenerRegistration?
    private var firstChatCompleted = false
    private var hasActivatedReferral = false
    private var referralCodeUsed: String?
    private var subscription: String?
    private var premiumUntilDate: Date?
    private var lifetimePremium = false

    init(service: ReferralService = ReferralService()) {
        self.service = service
    }

    deinit {
        userListener?.remove()
    }

    var nextMilestone: ReferralMilestone? {
        ReferralMilestone.all.first { qualifiedCount < $0.count }
    }

    var currentMilestone: ReferralMilestone? {
        ReferralMilestone.all.last { qualifiedCount >= $0.count }
    }

    var progressTowardNextMilestone: Double {
        guard let nextMilestone else {
            return 1
        }

        let previousCount = currentMilestone?.count ?? 0
        let span = max(nextMilestone.count - previousCount, 1)
        let progress = Double(qualifiedCount - previousCount) / Double(span)
        return min(max(progress, 0), 1)
    }

    var nextRewardText: String {
        guard let nextMilestone else {
            return "All rewards unlocked"
        }

        let remaining = max(nextMilestone.count - qualifiedCount, 0)
        return "\(remaining) more until \(nextMilestone.description)"
    }

    func loadReferralDashboard() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            try startListeningToCurrentUser()
            async let codeTask: Void = createCodeIfNeeded()
            async let statusTask: Void = refreshAccessStatus()
            _ = try await (codeTask, statusTask)
        } catch {
            errorMessage = userFacingMessage(for: error)
        }
    }

    func createCodeIfNeeded() async throws {
        if let referralCode, !referralCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return
        }

        let response = try await service.createReferralCode()
        if response.success {
            if let code = response.referralCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty {
                referralCode = code.uppercased()
            }
            successMessage = response.message
        } else {
            throw ReferralViewModelError.backend(response.error ?? response.message ?? "Referral code could not be created.")
        }
    }

    func submitReferralCode() async {
        let cleanedCode = normalizeReferralCode(enteredReferralCode)
        guard !cleanedCode.isEmpty else {
            errorMessage = "Enter a referral code first."
            return
        }

        if let ownCode = referralCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
           !ownCode.isEmpty,
           ownCode == cleanedCode
        {
            errorMessage = "You cannot use your own referral code."
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            return
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let reference = try currentUserReference()
            try await setData(
                [
                    "referralCodeUsed": cleanedCode,
                    "updatedAt": FieldValue.serverTimestamp()
                ],
                on: reference,
                merge: true
            )

            referralCodeUsed = cleanedCode
            enteredReferralCode = cleanedCode

            if firstChatCompleted {
                let response = try await service.activateReferral(referralCodeUsed: cleanedCode)
                handleActivation(response)
            } else {
                successMessage = "Code saved. Complete your first chat to activate it."
            }

            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        } catch {
            errorMessage = userFacingMessage(for: error)
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
    }

    func activateAfterFirstChatIfNeeded() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let reference = try currentUserReference()
            try await setData(
                [
                    "firstChatCompleted": true,
                    "updatedAt": FieldValue.serverTimestamp()
                ],
                on: reference,
                merge: true
            )

            let snapshot = try await getDocument(reference)
            applyUserData(snapshot.data() ?? [:])

            let cleanedCode = normalizeReferralCode(referralCodeUsed ?? "")
            guard !cleanedCode.isEmpty else {
                return
            }

            if let ownCode = referralCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
               !ownCode.isEmpty,
               ownCode == cleanedCode
            {
                errorMessage = "You cannot use your own referral code."
                return
            }

            guard !hasActivatedReferral else {
                return
            }

            let response = try await service.activateReferral(referralCodeUsed: cleanedCode)
            handleActivation(response)
        } catch {
            errorMessage = userFacingMessage(for: error)
        }
    }

    func redeemRewards() async {
        isLoading = true
        errorMessage = nil
        successMessage = nil
        defer { isLoading = false }

        do {
            let response = try await service.redeemRewards()
            lastRedeemResult = response

            if response.success {
                if let count = response.qualifiedCount {
                    qualifiedCount = count
                }

                let newMilestones = response.newMilestones ?? []
                if !newMilestones.isEmpty {
                    unlockedMilestones = Array(Set(unlockedMilestones).union(newMilestones)).sorted()
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } else {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                }

                successMessage = response.message
                    ?? (response.redeemed == true ? "Rewards redeemed." : "No new rewards to redeem yet.")
                await refreshAccessStatus()
            } else {
                throw ReferralViewModelError.backend(response.error ?? response.message ?? "Rewards could not be redeemed.")
            }
        } catch {
            errorMessage = userFacingMessage(for: error)
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
    }

    func refreshAccessStatus() async {
        do {
            let response = try await service.fetchAccessStatus()
            hasPremium = response.hasPremium
            subscription = response.subscription
            premiumUntil = response.premiumUntil
            lifetimePremium = response.lifetimePremium ?? lifetimePremium
        } catch {
            errorMessage = userFacingMessage(for: error)
        }
    }

    func copyReferralCode() {
        guard let code = referralCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty else {
            errorMessage = "Create your referral code first."
            return
        }

        UIPasteboard.general.string = code
        UserDefaults.standard.set(code, forKey: "aiscend.referrals.lastCopiedReferralCode")
        successMessage = "Code copied."
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func shareReferralCode() {
        guard let code = referralCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty else {
            errorMessage = "Create your referral code first."
            return
        }

        shareItems = ["Join me on AIscend and unlock your glow-up plan. Use my code \(code) when you sign up.\n\n\(AIscendShareLinks.appStoreURL.absoluteString)"]
        successMessage = "Share invite ready."
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func clearToast() {
        errorMessage = nil
        successMessage = nil
    }
}

extension ReferralViewModel {
    enum ReferralViewModelError: LocalizedError {
        case missingFirebaseUser
        case firestoreUnavailable
        case backend(String)

        var errorDescription: String? {
            switch self {
            case .missingFirebaseUser:
                return "Sign in before using referrals."
            case .firestoreUnavailable:
                return "Referral sync is unavailable in this build."
            case .backend(let message):
                return message
            }
        }
    }
}

private extension ReferralViewModel {
    func startListeningToCurrentUser() throws {
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        guard let uid = Auth.auth().currentUser?.uid else {
            throw ReferralViewModelError.missingFirebaseUser
        }

        userListener?.remove()
        userListener = Firestore.firestore()
            .collection("Users")
            .document(uid)
            .addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor in
                    guard let self else {
                        return
                    }

                    if let error {
                        self.errorMessage = self.userFacingMessage(for: error)
                        return
                    }

                    self.applyUserData(snapshot?.data() ?? [:])
                }
            }
        #else
        throw ReferralViewModelError.firestoreUnavailable
        #endif
    }

    func currentUserReference() throws -> DocumentReference {
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        guard let uid = Auth.auth().currentUser?.uid else {
            throw ReferralViewModelError.missingFirebaseUser
        }

        return Firestore.firestore().collection("Users").document(uid)
        #else
        throw ReferralViewModelError.firestoreUnavailable
        #endif
    }

    func applyUserData(_ data: [String: Any]) {
        if let value = stringValue(for: "referralCode", in: data) {
            referralCode = value.uppercased()
        }

        if let value = stringValue(for: "referralCodeUsed", in: data) {
            referralCodeUsed = value.uppercased()
            enteredReferralCode = enteredReferralCode.isEmpty ? value.uppercased() : enteredReferralCode
        }

        hasActivatedReferral = boolValue(for: "hasActivatedReferral", in: data) ?? false
        firstChatCompleted = boolValue(for: "firstChatCompleted", in: data) ?? false
        subscription = stringValue(for: "subscription", in: data)
        lifetimePremium = boolValue(for: "lifetimePremium", in: data) ?? false
        premiumUntilDate = dateValue(for: "premiumUntil", in: data)
        premiumUntil = premiumUntilDate?.formatted(date: .abbreviated, time: .omitted)

        if let stats = data["referralStats"] as? [String: Any] {
            qualifiedCount = intValue(for: "qualifiedCount", in: stats) ?? 0
        } else {
            qualifiedCount = intValue(for: "qualifiedCount", in: data) ?? qualifiedCount
        }

        if let rewards = data["referralRewards"] as? [String: Any] {
            unlockedMilestones = intArrayValue(for: "unlockedMilestones", in: rewards).sorted()
            badges = stringArrayValue(for: "badges", in: rewards)
            animatedProfileGlow = boolValue(for: "animatedProfileGlow", in: rewards) ?? false
            dashboardTheme = boolValue(for: "dashboardTheme", in: rewards) ?? false
            betaAccess = boolValue(for: "betaAccess", in: rewards) ?? false
            premiumBoost = boolValue(for: "premiumBoost", in: rewards) ?? false
            ambassador = boolValue(for: "ambassador", in: rewards) ?? false
        }

        hasPremium = PremiumAccessResolver.hasPremium(
            subscription: subscription,
            premiumUntil: premiumUntilDate,
            lifetimePremium: lifetimePremium
        )
    }

    func handleActivation(_ response: ReferralActivationResponse) {
        if response.success || response.alreadyProcessed == true {
            if let count = response.newReferralCount {
                qualifiedCount = count
            }

            successMessage = response.alreadyProcessed == true
                ? "This referral was already activated."
                : response.message ?? "Referral activated."
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            errorMessage = response.error ?? response.message ?? "Referral activation could not be completed."
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
    }

    func normalizeReferralCode(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
            .filter { $0.isLetter || $0.isNumber || $0 == "-" }
    }

    func userFacingMessage(for error: Error) -> String {
        if let localizedError = error as? LocalizedError,
           let description = localizedError.errorDescription,
           !description.isEmpty
        {
            return description
        }

        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            return "Check your connection and try again."
        }

        return "Something went wrong with referrals. Please try again."
    }

    func stringValue(for key: String, in data: [String: Any]) -> String? {
        guard let value = data[key] as? String else {
            return nil
        }

        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    func boolValue(for key: String, in data: [String: Any]) -> Bool? {
        if let value = data[key] as? Bool {
            return value
        }

        if let value = data[key] as? NSNumber {
            return value.boolValue
        }

        if let value = data[key] as? String {
            switch value.lowercased() {
            case "true", "1", "yes":
                return true
            case "false", "0", "no":
                return false
            default:
                return nil
            }
        }

        return nil
    }

    func intValue(for key: String, in data: [String: Any]) -> Int? {
        if let value = data[key] as? Int {
            return value
        }

        if let value = data[key] as? NSNumber {
            return value.intValue
        }

        if let value = data[key] as? String {
            return Int(value)
        }

        return nil
    }

    func stringArrayValue(for key: String, in data: [String: Any]) -> [String] {
        if let values = data[key] as? [String] {
            return values
        }

        if let values = data[key] as? [Any] {
            return values.compactMap { $0 as? String }
        }

        return []
    }

    func intArrayValue(for key: String, in data: [String: Any]) -> [Int] {
        if let values = data[key] as? [Int] {
            return values
        }

        if let values = data[key] as? [NSNumber] {
            return values.map(\.intValue)
        }

        if let values = data[key] as? [Any] {
            return values.compactMap { value in
                if let int = value as? Int {
                    return int
                }

                if let number = value as? NSNumber {
                    return number.intValue
                }

                if let string = value as? String {
                    return Int(string)
                }

                return nil
            }
        }

        return []
    }

    func dateValue(for key: String, in data: [String: Any]) -> Date? {
        guard let rawValue = data[key] else {
            return nil
        }

        switch rawValue {
        case let timestamp as Timestamp:
            return timestamp.dateValue()
        case let date as Date:
            return date
        case let number as NSNumber:
            return Date(timeIntervalSince1970: number.doubleValue)
        case let string as String:
            if let interval = TimeInterval(string) {
                return Date(timeIntervalSince1970: interval)
            }

            return ISO8601DateFormatter().date(from: string)
        default:
            return nil
        }
    }

    func getDocument(_ reference: DocumentReference) async throws -> DocumentSnapshot {
        try await withCheckedThrowingContinuation { continuation in
            reference.getDocument { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let snapshot {
                    continuation.resume(returning: snapshot)
                } else {
                    continuation.resume(throwing: ReferralViewModelError.firestoreUnavailable)
                }
            }
        }
    }

    func setData(_ data: [String: Any], on reference: DocumentReference, merge: Bool) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.setData(data, merge: merge) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }
}

