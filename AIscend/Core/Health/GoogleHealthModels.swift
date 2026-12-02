//
//  GoogleHealthModels.swift
//  AIscend
//
//  Keychain store, OAuth tokens and Google Health API v4 reply shapes for the Fitbit link.
//

import Foundation
import Security

struct KeychainStore: Sendable {
    let service: String

    func data(for account: String) -> Data? {
        var query = query(for: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    @discardableResult
    func set(_ data: Data, for account: String) -> Bool {
        let query = query(for: account)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        guard status == errSecItemNotFound else { return status == errSecSuccess }

        let item = query.merging(attributes) { _, attribute in attribute }
        let addStatus = SecItemAdd(item as CFDictionary, nil)
        if addStatus == errSecDuplicateItem {
            return SecItemUpdate(query as CFDictionary, attributes as CFDictionary) == errSecSuccess
        }
        return addStatus == errSecSuccess
    }

    @discardableResult
    func remove(_ account: String) -> Bool {
        let status = SecItemDelete(query(for: account) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    private func query(for account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }
}

struct OAuthTokens: Codable, Equatable, Sendable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date

    func isExpired(now: Date, leeway: TimeInterval = 60) -> Bool {
        expiresAt.timeIntervalSince(now) <= leeway
    }
}

struct GoogleTokenResponse: Decodable, Equatable, Sendable {
    let accessToken: String
    let expiresIn: Int
    let refreshToken: String?
    let scope: String?
    let tokenType: String?

    private enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case expiresIn = "expires_in"
        case refreshToken = "refresh_token"
        case scope
        case tokenType = "token_type"
    }
}

struct GoogleOAuthError: Decodable, Sendable {
    let error: String
    let error_description: String?
}

struct FlexibleDouble: Decodable, Equatable, Sendable {
    let value: Double

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Double.self) {
            value = number
        } else if let string = try? container.decode(String.self), let number = Double(string), number.isFinite {
            value = number
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Expected a number or numeric string.")
        }
    }
}

struct CivilDate: Decodable, Equatable, Sendable {
    let year: Int
    let month: Int
    let day: Int

    func date(in calendar: Calendar) -> Date? {
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) else { return nil }
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        guard components.year == year, components.month == month, components.day == day else { return nil }
        return calendar.startOfDay(for: date)
    }
}

struct CivilDateTime: Decodable, Sendable {
    let date: CivilDate
}

struct GoogleRollupResponse: Decodable, Sendable {
    let rollupDataPoints: [GoogleRollupPoint]?
    let nextPageToken: String?

    private enum CodingKeys: String, CodingKey { case rollupDataPoints, nextPageToken }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        rollupDataPoints = values.optionalArray(.rollupDataPoints)
        nextPageToken = values.optional(.nextPageToken)
    }
}

struct GoogleRollupPoint: Decodable, Sendable {
    let civilStartTime: CivilDateTime
    let steps: StepsRollup?
    let activeMinutes: ActiveMinutesRollup?
    let nutritionLog: NutritionRollup?

    private enum CodingKeys: String, CodingKey { case civilStartTime, steps, activeMinutes, nutritionLog }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        civilStartTime = try values.decode(CivilDateTime.self, forKey: .civilStartTime)
        steps = values.optional(.steps)
        activeMinutes = values.optional(.activeMinutes)
        nutritionLog = values.optional(.nutritionLog)
    }

    struct StepsRollup: Decodable, Sendable {
        let countSum: FlexibleDouble?

        private enum CodingKeys: String, CodingKey { case countSum }

        init(from decoder: Decoder) throws {
            countSum = try decoder.container(keyedBy: CodingKeys.self).optional(.countSum)
        }
    }

    struct ActiveMinutesRollup: Decodable, Sendable {
        let levels: [Level]?

        private enum CodingKeys: String, CodingKey { case levels = "activeMinutesRollupByActivityLevel" }

        init(from decoder: Decoder) throws {
            levels = try decoder.container(keyedBy: CodingKeys.self).optionalArray(.levels)
        }

        struct Level: Decodable, Sendable {
            let activityLevel: String?
            let activeMinutesSum: FlexibleDouble?

            private enum CodingKeys: String, CodingKey { case activityLevel, activeMinutesSum }

            init(from decoder: Decoder) throws {
                let values = try decoder.container(keyedBy: CodingKeys.self)
                activityLevel = values.optional(.activityLevel)
                activeMinutesSum = values.optional(.activeMinutesSum)
            }
        }
    }

    struct NutritionRollup: Decodable, Sendable {
        let energy: KcalSum?
        let totalCarbohydrate: GramsSum?
        let totalFat: GramsSum?
        let nutrients: [Nutrient]?

        var proteinGrams: Double? {
            nutrients?.first { $0.nutrient == "PROTEIN" }?.quantity?.gramsSum?.value
        }

        private enum CodingKeys: String, CodingKey { case energy, totalCarbohydrate, totalFat, nutrients }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            energy = values.optional(.energy)
            totalCarbohydrate = values.optional(.totalCarbohydrate)
            totalFat = values.optional(.totalFat)
            nutrients = values.optionalArray(.nutrients)
        }

        struct KcalSum: Decodable, Sendable {
            let kcalSum: FlexibleDouble?

            private enum CodingKeys: String, CodingKey { case kcalSum }

            init(from decoder: Decoder) throws {
                kcalSum = try decoder.container(keyedBy: CodingKeys.self).optional(.kcalSum)
            }
        }

        struct GramsSum: Decodable, Sendable {
            let gramsSum: FlexibleDouble?

            private enum CodingKeys: String, CodingKey { case gramsSum }

            init(from decoder: Decoder) throws {
                gramsSum = try decoder.container(keyedBy: CodingKeys.self).optional(.gramsSum)
            }
        }

        struct Nutrient: Decodable, Sendable {
            let nutrient: String?
            let quantity: GramsSum?

            private enum CodingKeys: String, CodingKey { case nutrient, quantity }

            init(from decoder: Decoder) throws {
                let values = try decoder.container(keyedBy: CodingKeys.self)
                nutrient = values.optional(.nutrient)
                quantity = values.optional(.quantity)
            }
        }
    }
}

struct GoogleDataPointList: Decodable, Sendable {
    let dataPoints: [GoogleDataPoint]?
    let nextPageToken: String?

    private enum CodingKeys: String, CodingKey { case dataPoints, nextPageToken }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        dataPoints = values.optionalArray(.dataPoints)
        nextPageToken = values.optional(.nextPageToken)
    }
}

struct GoogleDataPoint: Decodable, Sendable {
    let sleep: SleepValue?
    let dailyRestingHeartRate: RestingHeartRate?

    private enum CodingKeys: String, CodingKey { case sleep, dailyRestingHeartRate }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        sleep = values.optional(.sleep)
        dailyRestingHeartRate = values.optional(.dailyRestingHeartRate)
    }

    struct SleepValue: Decodable, Sendable {
        let interval: Interval?
        let summary: Summary?

        private enum CodingKeys: String, CodingKey { case interval, summary }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            interval = values.optional(.interval)
            summary = values.optional(.summary)
        }

        struct Interval: Decodable, Sendable {
            let startTime: Date?
            let endTime: Date?

            private enum CodingKeys: String, CodingKey { case startTime, endTime }

            init(from decoder: Decoder) {
                let values = try? decoder.container(keyedBy: CodingKeys.self)
                startTime = Self.timestamp(values?.optional(.startTime))
                endTime = Self.timestamp(values?.optional(.endTime))
            }

            private static func timestamp(_ string: String?) -> Date? {
                // ISO8601DateFormatter accepts trailing junk, so require an RFC 3339 zone at the end.
                guard let string, string.range(of: #"(Z|[+-]\d{2}:\d{2})$"#, options: .regularExpression) != nil else { return nil }
                let formatter = ISO8601DateFormatter()
                formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                if let date = formatter.date(from: string) { return date }
                formatter.formatOptions = [.withInternetDateTime]
                return formatter.date(from: string)
            }
        }

        struct Summary: Decodable, Sendable {
            let minutesAsleep: FlexibleDouble?

            private enum CodingKeys: String, CodingKey { case minutesAsleep }

            init(from decoder: Decoder) throws {
                minutesAsleep = try decoder.container(keyedBy: CodingKeys.self).optional(.minutesAsleep)
            }
        }
    }

    struct RestingHeartRate: Decodable, Sendable {
        let date: CivilDate?
        let beatsPerMinute: FlexibleDouble?

        private enum CodingKeys: String, CodingKey { case date, beatsPerMinute }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            date = values.optional(.date)
            beatsPerMinute = values.optional(.beatsPerMinute)
        }
    }
}

private extension KeyedDecodingContainer {
    func optional<Value: Decodable>(_ key: Key) -> Value? {
        try? decodeIfPresent(Value.self, forKey: key)
    }

    func optionalArray<Value: Decodable>(_ key: Key) -> [Value]? {
        let elements: [FailableElement<Value>]? = optional(key)
        return elements?.compactMap(\.value)
    }
}

private struct FailableElement<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: Decoder) {
        value = try? Value(from: decoder)
    }
}
