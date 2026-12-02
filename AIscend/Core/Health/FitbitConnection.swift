//
//  FitbitConnection.swift
//  AIscend
//
//  Fitbit link. Fitbit's own Web API was switched off on 30 Oct 2026; Fitbit trackers
//  now sync into Google Health, so this signs in with Google (OAuth 2.0 + PKCE in
//  ASWebAuthenticationSession, no client secret, no AIscend server) and reads the
//  Google Health API. Tokens live in this iPhone's Keychain and the data stays in
//  memory: it is merged into HealthDataManager and never uploaded or backed up.
//

import AuthenticationServices
import CryptoKit
import Foundation
import UIKit

/// Last read from Google Health. Days are local start-of-day dates.
struct FitbitSnapshot: Equatable, Sendable {
    var steps: [Date: Int] = [:]
    var activeMinutesToday: Int?
    var nutritionToday: NutritionDay?
    var nights: [HealthSleepNight] = []
    var restingHeartRate: Double?
}

enum FitbitConnectionError: Error, Equatable {
    case notConfigured
    case cancelled
    /// Google said the refresh token is no longer valid; the user has to sign in again.
    case revoked
    /// 400 ACCOUNT_NOT_LINKED: the Fitbit account hasn't been moved to Google yet.
    case accountNotLinked
    case server(Int)
    case invalidResponse
}

/// Token exchange and refresh, separate from the UI so tests can drive it.
enum GoogleHealthAuth {
    typealias Send = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    static let authorizeURL = URL(string: "https://accounts.google.com/o/oauth2/v2/auth")!
    static let tokenURL = URL(string: "https://oauth2.googleapis.com/token")!
    static let scopes = [
        "https://www.googleapis.com/auth/googlehealth.activity_and_fitness.readonly",
        "https://www.googleapis.com/auth/googlehealth.sleep.readonly",
        "https://www.googleapis.com/auth/googlehealth.health_metrics_and_measurements.readonly",
        "https://www.googleapis.com/auth/googlehealth.nutrition.readonly"
    ]

    /// "123-abc.apps.googleusercontent.com" → "com.googleusercontent.apps.123-abc".
    static func redirectScheme(clientID: String) -> String {
        clientID.split(separator: ".").reversed().joined(separator: ".")
    }

    static func redirectURI(clientID: String) -> String {
        "\(redirectScheme(clientID: clientID)):/oauth2redirect"
    }

    static func makeVerifier() -> String {
        let allowed = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return String((0..<64).map { _ in allowed.randomElement()! })
    }

    static func challenge(for verifier: String) -> String {
        Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func authorizationURL(clientID: String, verifier: String, state: String) -> URL {
        var components = URLComponents(url: authorizeURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI(clientID: clientID)),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scopes.joined(separator: " ")),
            URLQueryItem(name: "code_challenge", value: challenge(for: verifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "state", value: state)
        ]
        return components.url!
    }

    static func exchange(code: String, verifier: String, clientID: String, now: Date, send: Send) async throws -> OAuthTokens {
        try await requestTokens([
            "client_id": clientID,
            "code": code,
            "code_verifier": verifier,
            "grant_type": "authorization_code",
            "redirect_uri": redirectURI(clientID: clientID)
        ], previousRefreshToken: nil, now: now, send: send)
    }

    /// Google usually leaves `refresh_token` out of a refresh reply; the old one stays valid.
    static func refreshed(_ tokens: OAuthTokens, clientID: String, now: Date, send: Send) async throws -> OAuthTokens {
        try await requestTokens([
            "client_id": clientID,
            "grant_type": "refresh_token",
            "refresh_token": tokens.refreshToken
        ], previousRefreshToken: tokens.refreshToken, now: now, send: send)
    }

    private static func requestTokens(_ form: [String: String], previousRefreshToken: String?, now: Date, send: Send) async throws -> OAuthTokens {
        var request = URLRequest(url: tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var body = URLComponents()
        body.queryItems = form.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        // URLComponents leaves "+" alone, which a form body would read as a space.
        request.httpBody = Data((body.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").utf8)

        let (data, response) = try await send(request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            if let error = try? JSONDecoder().decode(GoogleOAuthError.self, from: data), error.error == "invalid_grant" {
                throw FitbitConnectionError.revoked
            }
            throw FitbitConnectionError.server(status)
        }
        let reply = try JSONDecoder().decode(GoogleTokenResponse.self, from: data)
        guard let refresh = reply.refreshToken ?? previousRefreshToken else { throw FitbitConnectionError.invalidResponse }
        return OAuthTokens(accessToken: reply.accessToken, refreshToken: refresh, expiresAt: now.addingTimeInterval(TimeInterval(reply.expiresIn)))
    }
}

@MainActor
final class FitbitConnection: NSObject, ObservableObject {
    static let shared = FitbitConnection()

    /// Set `GoogleHealthClientID` in Info.plist (an iOS OAuth client from Google Cloud).
    /// Empty means the Fitbit row stays hidden.
    nonisolated static var clientID: String? {
        let value = (Bundle.main.object(forInfoDictionaryKey: "GoogleHealthClientID") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return value?.isEmpty == false ? value : nil
    }

    static var isConfigured: Bool { clientID != nil }

    @Published private(set) var isLinked: Bool
    @Published private(set) var isBusy = false
    @Published private(set) var lastSynced: Date?
    @Published private(set) var errorMessage: String?
    @Published private(set) var snapshot: FitbitSnapshot?

    private static let keychain = KeychainStore(service: "uk.co.aiscend.googlehealth")
    private static let tokensAccount = "fitbit-tokens"
    private var authSession: ASWebAuthenticationSession?
    private var syncTask: Task<Void, Never>?
    private let send: GoogleHealthAuth.Send = { try await URLSession.shared.data(for: $0) }

    override private init() {
        isLinked = Self.isConfigured && Self.keychain.data(for: Self.tokensAccount) != nil
        super.init()
    }

    // MARK: - Linking

    func connect() async {
        guard let clientID = Self.clientID else { return }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        let verifier = GoogleHealthAuth.makeVerifier()
        let state = UUID().uuidString
        do {
            let callback = try await authorize(
                url: GoogleHealthAuth.authorizationURL(clientID: clientID, verifier: verifier, state: state),
                scheme: GoogleHealthAuth.redirectScheme(clientID: clientID)
            )
            let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
            guard items.first(where: { $0.name == "state" })?.value == state,
                  let code = items.first(where: { $0.name == "code" })?.value else {
                throw items.contains(where: { $0.name == "error" }) ? FitbitConnectionError.cancelled : FitbitConnectionError.invalidResponse
            }
            let tokens = try await GoogleHealthAuth.exchange(code: code, verifier: verifier, clientID: clientID, now: .now, send: send)
            save(tokens)
            isLinked = true
            AnalyticsManager.shared.logEvent("fitbit_connected")
            await sync(force: true)
        } catch FitbitConnectionError.cancelled {
            return
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    /// Forgets the tokens and the data read. Access itself is removed in the Google account.
    func disconnect() {
        Self.keychain.remove(Self.tokensAccount)
        isLinked = false
        snapshot = nil
        lastSynced = nil
        errorMessage = nil
        HealthDataManager.shared.fitbitDidChange()
        AnalyticsManager.shared.logEvent("fitbit_disconnected")
    }

    private func authorize(url: URL, scheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) { callback, error in
                if let callback {
                    continuation.resume(returning: callback)
                } else if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
                    continuation.resume(throwing: FitbitConnectionError.cancelled)
                } else {
                    continuation.resume(throwing: error ?? FitbitConnectionError.invalidResponse)
                }
            }
            session.presentationContextProvider = self
            authSession = session
            session.start()
        }
    }

    // MARK: - Tokens

    private func save(_ tokens: OAuthTokens) {
        if let data = try? JSONEncoder().encode(tokens) {
            Self.keychain.set(data, for: Self.tokensAccount)
        }
    }

    private func validTokens(forceRefresh: Bool = false) async throws -> OAuthTokens {
        guard let clientID = Self.clientID else { throw FitbitConnectionError.notConfigured }
        guard let data = Self.keychain.data(for: Self.tokensAccount),
              let tokens = try? JSONDecoder().decode(OAuthTokens.self, from: data) else { throw FitbitConnectionError.revoked }
        guard forceRefresh || tokens.isExpired(now: .now) else { return tokens }
        let fresh = try await GoogleHealthAuth.refreshed(tokens, clientID: clientID, now: .now, send: send)
        save(fresh)
        return fresh
    }

    // MARK: - Reading

    /// Re-reads at most every 15 minutes unless forced; HealthDataManager.refresh calls this.
    func sync(force: Bool = false) async {
        guard isLinked else { return }
        if let syncTask { return await syncTask.value }
        if !force, let lastSynced, Date.now.timeIntervalSince(lastSynced) < 15 * 60 { return }
        let task = Task { await performSync() }
        syncTask = task
        await task.value
        syncTask = nil
    }

    private func performSync() async {
        do {
            snapshot = try await GoogleHealthReader(fetch: authorizedFetch).read(now: .now)
            lastSynced = .now
            errorMessage = nil
        } catch FitbitConnectionError.revoked {
            Self.keychain.remove(Self.tokensAccount)
            isLinked = false
            snapshot = nil
            errorMessage = "Fitbit was signed out. Connect again to keep importing."
        } catch {
            errorMessage = Self.message(for: error)
        }
        HealthDataManager.shared.fitbitDidChange()
    }

    /// Sends a Google Health request, refreshing the token once on 401.
    private func authorizedFetch(_ request: URLRequest) async throws -> Data {
        var tokens = try await validTokens()
        for attempt in 0..<2 {
            var signed = request
            signed.setValue("Bearer \(tokens.accessToken)", forHTTPHeaderField: "Authorization")
            signed.setValue("application/json", forHTTPHeaderField: "Accept")
            let (data, response) = try await send(signed)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 401, attempt == 0 {
                tokens = try await validTokens(forceRefresh: true)
                continue
            }
            if status == 400, String(decoding: data, as: UTF8.self).contains("ACCOUNT_NOT_LINKED") {
                throw FitbitConnectionError.accountNotLinked
            }
            guard (200..<300).contains(status) else { throw FitbitConnectionError.server(status) }
            return data
        }
        throw FitbitConnectionError.revoked
    }

    private static func message(for error: Error) -> String {
        switch error as? FitbitConnectionError {
        case .accountNotLinked:
            "Your Fitbit account isn't on Google yet. Open the Fitbit app, move your account to Google, then try again."
        case .revoked:
            "Fitbit was signed out. Connect again to keep importing."
        default:
            "Couldn't reach Fitbit right now. Try again in a bit."
        }
    }
}

extension FitbitConnection: ASWebAuthenticationPresentationContextProviding {
    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
    }
}

/// Builds the Google Health API v4 requests and turns the replies into a FitbitSnapshot.
struct GoogleHealthReader {
    let fetch: (URLRequest) async throws -> Data
    var calendar = Calendar.current

    private static let base = "https://health.googleapis.com/v4/users/me/dataTypes/"

    func read(now: Date) async throws -> FitbitSnapshot {
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? now
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: today) ?? today
        let twoWeeksAgo = calendar.date(byAdding: .day, value: -14, to: today) ?? today

        let steps = try await rollup("steps", from: weekAgo, to: tomorrow)
        let active = try await rollup("active-minutes", from: today, to: tomorrow)
        let food = try await rollup("nutrition-log", from: today, to: tomorrow)
        let sleep = try await list("sleep", filter: "sleep.interval.end_time >= \"\(Self.rfc3339(twoWeeksAgo))\"", pageSize: 25)
        let heart = try await list("daily-resting-heart-rate", filter: "daily_resting_heart_rate.date >= \"\(civil(weekAgo))\"", pageSize: 14)

        var snapshot = FitbitSnapshot()
        for point in steps {
            if let day = point.civilStartTime.date.date(in: calendar), let count = point.steps?.countSum?.value {
                snapshot.steps[day] = Int(count)
            }
        }
        // "Active minutes" elsewhere in AIscend means brisk movement, so light activity is left out.
        snapshot.activeMinutesToday = (active.first?.activeMinutes?.levels).map { levels in
            Int(levels.filter { $0.activityLevel == "MODERATE" || $0.activityLevel == "VIGOROUS" }
                .compactMap { $0.activeMinutesSum?.value }.reduce(0, +))
        }
        if let log = food.first?.nutritionLog, let kcal = log.energy?.kcalSum?.value, kcal > 0 {
            snapshot.nutritionToday = NutritionDay(
                kcal: kcal,
                proteinGrams: log.proteinGrams,
                carbsGrams: log.totalCarbohydrate?.gramsSum?.value,
                fatGrams: log.totalFat?.gramsSum?.value
            )
        }
        snapshot.nights = FitnessMerge.nights(fromSessions: sleep.compactMap { point -> (start: Date, end: Date, asleepSeconds: TimeInterval)? in
            guard let interval = point.sleep?.interval, let start = interval.startTime, let end = interval.endTime else { return nil }
            let asleep = (point.sleep?.summary?.minutesAsleep?.value).map { $0 * 60 } ?? end.timeIntervalSince(start)
            return (start, end, asleep)
        }, calendar: calendar)
        // List results are newest first.
        snapshot.restingHeartRate = heart.lazy.compactMap { $0.dailyRestingHeartRate?.beatsPerMinute?.value }.first
        return snapshot
    }

    private func rollup(_ type: String, from start: Date, to end: Date) async throws -> [GoogleRollupPoint] {
        var request = URLRequest(url: URL(string: Self.base + type + "/dataPoints:dailyRollUp")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        func civilTime(_ date: Date) -> [String: Any] {
            let parts = calendar.dateComponents([.year, .month, .day], from: date)
            return ["date": ["year": parts.year ?? 0, "month": parts.month ?? 0, "day": parts.day ?? 0],
                    "time": ["hours": 0, "minutes": 0, "seconds": 0, "nanos": 0]]
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "range": ["start": civilTime(start), "end": civilTime(end)],
            "windowSizeDays": 1
        ])
        return try JSONDecoder().decode(GoogleRollupResponse.self, from: await fetch(request)).rollupDataPoints ?? []
    }

    private func list(_ type: String, filter: String, pageSize: Int) async throws -> [GoogleDataPoint] {
        var components = URLComponents(string: Self.base + type + "/dataPoints")!
        components.queryItems = [URLQueryItem(name: "filter", value: filter), URLQueryItem(name: "pageSize", value: String(pageSize))]
        return try JSONDecoder().decode(GoogleDataPointList.self, from: await fetch(URLRequest(url: components.url!))).dataPoints ?? []
    }

    static func rfc3339(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }

    private func civil(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
