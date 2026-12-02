import Foundation
import Testing
@testable import AIscend

@Suite struct GoogleHealthModelsTests {
    @Test(arguments: [#""8430""#, "8430"])
    func dailyRollup(countSum: String) throws {
        let json = #"""
        {
          "rollupDataPoints": [{
            "civilStartTime": {"date": {"year": 2026, "month": 12, "day": 2}, "time": {"hours": 14}},
            "steps": {"countSum": \#(countSum)},
            "activeMinutes": {"activeMinutesRollupByActivityLevel": [{"activityLevel": "MODERATE", "activeMinutesSum": "12"}]},
            "nutritionLog": {
              "energy": {"kcalSum": 1840.5},
              "totalCarbohydrate": {"gramsSum": 200},
              "totalFat": {"gramsSum": 60},
              "nutrients": [{"nutrient": "PROTEIN", "quantity": {"gramsSum": 120}}]
            }
          }],
          "nextPageToken": "rollup-page",
          "unknown": true
        }
        """#
        let response = try JSONDecoder().decode(GoogleRollupResponse.self, from: Data(json.utf8))
        let point = try #require(response.rollupDataPoints?.first)
        #expect(response.nextPageToken == "rollup-page")
        #expect(point.civilStartTime.date == CivilDate(year: 2026, month: 12, day: 2))
        #expect(point.steps?.countSum?.value == 8430)
        #expect(point.activeMinutes?.levels?.first?.activityLevel == "MODERATE")
        #expect(point.activeMinutes?.levels?.first?.activeMinutesSum?.value == 12)
        #expect(point.nutritionLog?.energy?.kcalSum?.value == 1840.5)
        #expect(point.nutritionLog?.totalCarbohydrate?.gramsSum?.value == 200)
        #expect(point.nutritionLog?.totalFat?.gramsSum?.value == 60)
        #expect(point.nutritionLog?.proteinGrams == 120)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 3600))
        let start = try #require(point.civilStartTime.date.date(in: calendar))
        let expectedStart = calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 0))
        #expect(start == expectedStart)
    }

    @Test(arguments: ["", ".500"])
    func dataPointList(fraction: String) throws {
        let json = #"""
        {
          "dataPoints": [{
            "sleep": {
              "interval": {"startTime": "2026-12-01T23:10:00Z", "endTime": "2026-12-02T06:50:00\#(fraction)Z"},
              "summary": {"minutesAsleep": "407"}
            }
          }, {
            "dailyRestingHeartRate": {"date": {"year": 2026, "month": 12, "day": 2}, "beatsPerMinute": "58"}
          }],
          "nextPageToken": "list-page"
        }
        """#
        let response = try JSONDecoder().decode(GoogleDataPointList.self, from: Data(json.utf8))
        let points = try #require(response.dataPoints)
        #expect(points.count == 2)
        #expect(response.nextPageToken == "list-page")
        let sleep = try #require(points.first?.sleep)
        let start = try #require(sleep.interval?.startTime)
        let end = try #require(sleep.interval?.endTime)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let expectedStart = utc.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 23, minute: 10))
        #expect(start == expectedStart)
        #expect(end.timeIntervalSince(start) == 27_600 + (fraction.isEmpty ? 0 : 0.5))
        #expect(sleep.summary?.minutesAsleep?.value == 407)
        #expect(points.last?.dailyRestingHeartRate?.date == CivilDate(year: 2026, month: 12, day: 2))
        #expect(points.last?.dailyRestingHeartRate?.beatsPerMinute?.value == 58)
    }

    @Test(arguments: ["invalid", "2026-12-02T06:50:00Zjunk"])
    func malformedOptionalFieldsPreserveValidValues(invalidTimestamp: String) throws {
        let json = #"""
        {"dataPoints": [null, {"sleep": {
          "interval": {"startTime": "\#(invalidTimestamp)", "endTime": 12},
          "summary": {"minutesAsleep": "unavailable"}
        }, "dailyRestingHeartRate": {"beatsPerMinute": 58}}]}
        """#
        let response = try JSONDecoder().decode(GoogleDataPointList.self, from: Data(json.utf8))
        let point = try #require(response.dataPoints?.first)
        #expect(response.dataPoints?.count == 1)
        let interval = try #require(point.sleep?.interval)
        #expect(interval.startTime == nil)
        #expect(interval.endTime == nil)
        #expect(point.sleep?.summary?.minutesAsleep == nil)
        #expect(point.dailyRestingHeartRate?.date == nil)
        #expect(point.dailyRestingHeartRate?.beatsPerMinute?.value == 58)
        #expect(response.nextPageToken == nil)
    }

    @Test func oauthResponsesAndTokenExpiry() throws {
        let decoder = JSONDecoder()
        let success = #"{"access_token":"access","expires_in":3600,"refresh_token":"refresh","scope":"health","token_type":"Bearer"}"#
        let response = try decoder.decode(GoogleTokenResponse.self, from: Data(success.utf8))
        #expect(response.accessToken == "access")
        #expect(response.expiresIn == 3600)
        #expect(response.refreshToken == "refresh")
        #expect(response.scope == "health")
        #expect(response.tokenType == "Bearer")

        let failure = #"{"error":"invalid_grant","error_description":"Expired grant"}"#
        let error = try decoder.decode(GoogleOAuthError.self, from: Data(failure.utf8))
        #expect(error.error == "invalid_grant")
        #expect(error.error_description == "Expired grant")

        let now = Date(timeIntervalSince1970: 0)
        let tokens = OAuthTokens(accessToken: "access", refreshToken: "refresh", expiresAt: now.addingTimeInterval(60))
        #expect(tokens.isExpired(now: now))
        #expect(!tokens.isExpired(now: now, leeway: 59))
        #expect(try decoder.decode(OAuthTokens.self, from: JSONEncoder().encode(tokens)) == tokens)
    }
}
