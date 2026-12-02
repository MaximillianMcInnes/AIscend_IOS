import Foundation
import Testing

@testable import AIscend

struct FitnessMergeTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        return calendar
    }()

    private func day(_ d: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: d))!
    }

    private func time(_ d: Int, _ h: Int, _ m: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))!
    }

    @Test func stepsTakeTheLargerDeviceNotTheSum() {
        let merged = FitnessMerge.stepDays(health: [day(1): 4_000, day(2): 9_000], fitbit: [day(1): 7_500, day(3): 3_000])
        #expect(merged == [day(1): 7_500, day(2): 9_000, day(3): 3_000])
        #expect(FitnessMerge.larger(health: 4_000, fitbit: 7_500)?.source == .fitbit)
        #expect(FitnessMerge.larger(health: 9_000, fitbit: 9_000)?.source == .appleHealth)
        #expect(FitnessMerge.larger(health: nil, fitbit: nil) == nil)
    }

    @Test func foodComesFromHealthFirstAndFitbitOnlyFillsAGap() {
        let mfp = NutritionDay(kcal: 1_900, proteinGrams: 140, carbsGrams: nil, fatGrams: nil)
        let fitbit = NutritionDay(kcal: 1_850, proteinGrams: 120, carbsGrams: 200, fatGrams: 60)
        let both = FitnessMerge.healthFirst(health: mfp, fitbit: fitbit)
        #expect(both?.value == mfp)
        #expect(both?.source == .appleHealth)
        #expect(FitnessMerge.healthFirst(health: nil, fitbit: fitbit)?.source == .fitbit)
        #expect(FitnessMerge.healthFirst(health: Double?.none, fitbit: nil) == nil)
    }

    @Test func emptyHealthNightsAreFilledFromFitbitWithoutDoubling() {
        let health = [
            HealthSleepNight(wakeDay: day(3), asleepSeconds: 0, inBedOrAsleep: []),
            HealthSleepNight(wakeDay: day(2), asleepSeconds: 7 * 3600, inBedOrAsleep: [])
        ]
        let fitbit = [
            HealthSleepNight(wakeDay: day(3), asleepSeconds: 6 * 3600, inBedOrAsleep: []),
            HealthSleepNight(wakeDay: day(2), asleepSeconds: 8 * 3600, inBedOrAsleep: []),
            HealthSleepNight(wakeDay: day(1), asleepSeconds: 5 * 3600, inBedOrAsleep: [])
        ]
        let merged = FitnessMerge.sleepNights(health: health, fitbit: fitbit)
        #expect(merged.map(\.wakeDay) == [day(3), day(2), day(1)])
        let expectedSeconds: [TimeInterval] = [21_600, 25_200, 18_000] // 6 h, 7 h, 5 h
        #expect(merged.map(\.asleepSeconds) == expectedSeconds)
    }

    @Test func fitbitSessionsUseTheSixPmNightWindow() {
        let nights = FitnessMerge.nights(fromSessions: [
            (time(1, 23), time(2, 7), 7 * 3600),      // night → wakes on the 2nd
            (time(2, 14), time(2, 14, 30), 25 * 60),   // nap before 18:00 → same wake day
            (time(2, 18, 30), time(2, 19), 20 * 60),   // evening doze after 18:00 → the 3rd
            (time(2, 10), time(2, 9), 3600)            // end before start is dropped
        ], calendar: calendar)
        #expect(nights.map(\.wakeDay) == [day(3), day(2)])
        #expect(nights.last?.asleepSeconds == TimeInterval(7 * 3600 + 25 * 60))
        #expect(nights.last?.inBedOrAsleep.count == 2)
    }

    @Test func guidesMatchHealthSourcesByBundleOrName() {
        let mfp = ConnectedAppGuide.all.first { $0.id == "myfitnesspal" }!
        let garmin = ConnectedAppGuide.all.first { $0.id == "garmin" }!
        #expect(mfp.matches(HealthSourceInfo(name: "MyFitnessPal", bundleIdentifier: "com.myfitnesspal.mfp")))
        #expect(garmin.matches(HealthSourceInfo(name: "Connect", bundleIdentifier: "com.garmin.connect.mobile")))
        #expect(!garmin.matches(HealthSourceInfo(name: "iPhone", bundleIdentifier: "com.apple.health.81C3")))
    }
}

struct GoogleHealthAuthTests {
    private final class Recorder: @unchecked Sendable {
        var requests: [URLRequest] = []
    }

    private func send(status: Int, json: String, recorder: Recorder) -> GoogleHealthAuth.Send {
        { request in
            recorder.requests.append(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (Data(json.utf8), response)
        }
    }

    private func form(_ request: URLRequest) -> [String: String] {
        let body = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
        let items = URLComponents(string: "?" + body)?.queryItems ?? []
        return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { $1 })
    }

    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let clientID = "1234-abc.apps.googleusercontent.com"

    @Test func refreshKeepsTheOldRefreshTokenWhenGoogleOmitsIt() async throws {
        let recorder = Recorder()
        let old = OAuthTokens(accessToken: "old", refreshToken: "refresh-1", expiresAt: now.addingTimeInterval(-10))
        let fresh = try await GoogleHealthAuth.refreshed(
            old, clientID: clientID, now: now,
            send: send(status: 200, json: #"{"access_token":"new","expires_in":3599,"token_type":"Bearer"}"#, recorder: recorder)
        )
        #expect(fresh == OAuthTokens(accessToken: "new", refreshToken: "refresh-1", expiresAt: now.addingTimeInterval(3599)))
        let sent = form(recorder.requests[0])
        #expect(sent == ["client_id": clientID, "grant_type": "refresh_token", "refresh_token": "refresh-1"])
        #expect(sent["client_secret"] == nil)
    }

    @Test func refreshUsesARotatedRefreshToken() async throws {
        let old = OAuthTokens(accessToken: "old", refreshToken: "refresh-1", expiresAt: now)
        let fresh = try await GoogleHealthAuth.refreshed(
            old, clientID: clientID, now: now,
            send: send(status: 200, json: #"{"access_token":"new","expires_in":60,"refresh_token":"refresh-2"}"#, recorder: Recorder())
        )
        #expect(fresh.refreshToken == "refresh-2")
    }

    @Test func invalidGrantMeansSignedOut() async {
        let old = OAuthTokens(accessToken: "old", refreshToken: "dead", expiresAt: now)
        await #expect(throws: FitbitConnectionError.revoked) {
            try await GoogleHealthAuth.refreshed(
                old, clientID: clientID, now: now,
                send: send(status: 400, json: #"{"error":"invalid_grant","error_description":"Token has been expired or revoked."}"#, recorder: Recorder())
            )
        }
        await #expect(throws: FitbitConnectionError.server(503)) {
            try await GoogleHealthAuth.refreshed(old, clientID: clientID, now: now, send: send(status: 503, json: "{}", recorder: Recorder()))
        }
    }

    @Test func exchangeSendsVerifierAndReversedClientRedirect() async throws {
        let recorder = Recorder()
        let tokens = try await GoogleHealthAuth.exchange(
            code: "4/abc+def", verifier: "v", clientID: clientID, now: now,
            send: send(status: 200, json: #"{"access_token":"a","expires_in":3599,"refresh_token":"r"}"#, recorder: recorder)
        )
        #expect(tokens.refreshToken == "r")
        let sent = form(recorder.requests[0])
        #expect(sent["code"] == "4/abc+def")
        #expect(sent["code_verifier"] == "v")
        #expect(sent["redirect_uri"] == "com.googleusercontent.apps.1234-abc:/oauth2redirect")
        #expect(GoogleHealthAuth.redirectScheme(clientID: clientID) == "com.googleusercontent.apps.1234-abc")
    }

    @Test func exchangeWithoutRefreshTokenFails() async {
        await #expect(throws: FitbitConnectionError.invalidResponse) {
            try await GoogleHealthAuth.exchange(
                code: "c", verifier: "v", clientID: clientID, now: now,
                send: send(status: 200, json: #"{"access_token":"a","expires_in":3599}"#, recorder: Recorder())
            )
        }
    }

    @Test func pkceChallengeMatchesRFC7636Example() {
        // RFC 7636 appendix B.
        #expect(GoogleHealthAuth.challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk") == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        let verifier = GoogleHealthAuth.makeVerifier()
        #expect((43...128).contains(verifier.count))
    }

    @Test func expiryLeeway() {
        let tokens = OAuthTokens(accessToken: "a", refreshToken: "r", expiresAt: now.addingTimeInterval(30))
        #expect(tokens.isExpired(now: now))
        #expect(!tokens.isExpired(now: now.addingTimeInterval(-120)))
    }
}
