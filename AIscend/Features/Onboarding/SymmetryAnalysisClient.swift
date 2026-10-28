import Foundation

struct SymmetryAnalysisPoint: Codable, Equatable, Sendable {
    let name: String
    let score: Double
}

struct SymmetryAnalysisResult: Codable, Equatable, Sendable {
    let score: Double
    let best_point: SymmetryAnalysisPoint?
    let weakest_point: SymmetryAnalysisPoint?

    private enum CodingKeys: String, CodingKey {
        case score
        case best_point
        case weakest_point
        case legacyScore = "symmetry_score"
    }

    init(score: Double, best_point: SymmetryAnalysisPoint?, weakest_point: SymmetryAnalysisPoint?) {
        self.score = score
        self.best_point = best_point
        self.weakest_point = weakest_point
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        score = try container.decodeIfPresent(Double.self, forKey: .score)
            ?? container.decode(Double.self, forKey: .legacyScore)
        best_point = try container.decodeIfPresent(SymmetryAnalysisPoint.self, forKey: .best_point)
        weakest_point = try container.decodeIfPresent(SymmetryAnalysisPoint.self, forKey: .weakest_point)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(score, forKey: .score)
        try container.encodeIfPresent(best_point, forKey: .best_point)
        try container.encodeIfPresent(weakest_point, forKey: .weakest_point)
    }
}

extension SymmetryAnalysisResult {
    /// The onboarding baseline shows the real API measurement, capped so every new user
    /// has visible room to improve: the overall keeps its measured value up to 80, and the
    /// weakest feature keeps its measured value up to 50. Floors stop a poor photo from
    /// reading as a crushing first impression. Feature names stay the measured ones.
    static let baselineOverallRange: ClosedRange<Double> = 55...80
    static let baselineWeakestRange: ClosedRange<Double> = 30...50
    static let baselineStrongestCap: Double = 95

    func onboardingBaseline() -> SymmetryAnalysisResult {
        let overall = Self.rounded(Self.clamp(score, to: Self.baselineOverallRange))

        return SymmetryAnalysisResult(
            score: overall,
            best_point: best_point.map {
                // Keep the strongest feature above the headline so the cards never contradict it.
                let measured = Self.clamp($0.score, to: 0...Self.baselineStrongestCap)
                return SymmetryAnalysisPoint(
                    name: $0.name,
                    score: Self.rounded(min(Self.baselineStrongestCap, max(measured, overall + 2)))
                )
            },
            weakest_point: weakest_point.map {
                SymmetryAnalysisPoint(name: $0.name, score: Self.rounded(Self.clamp($0.score, to: Self.baselineWeakestRange)))
            }
        )
    }

    private static func clamp(_ value: Double, to range: ClosedRange<Double>) -> Double {
        guard value.isFinite else { return range.lowerBound }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    private static func rounded(_ value: Double) -> Double {
        (value * 10).rounded() / 10
    }
}

enum SymmetryAnalysisError: LocalizedError {
    case notConfigured
    case invalidResult
    case server(Int, String?)

    var errorDescription: String? {
        switch self {
        case .notConfigured: "Symmetry analysis is not available yet. You can continue onboarding. Support code: NOT_CONFIGURED"
        case .invalidResult: "We could not read your symmetry result. Please retry. Support code: SYMMETRY_RESPONSE"
        case .server(429, let retry): "You have reached the analysis limit. Try again \(retry.map { "in \($0) seconds" } ?? "later"). Support code: SYMMETRY_RATE_LIMIT"
        case .server(let status, _): "The analysis could not finish. Please retry. Support code: SYMMETRY_\(status)"
        }
    }
}

protocol SymmetryAnalysisClientProtocol: Sendable {
    func analyze(frontalImageData: Data) async throws -> SymmetryAnalysisResult
}

struct SymmetryAnalysisClient: SymmetryAnalysisClientProtocol {
    var endpoint: URL? = {
        let environment = ProcessInfo.processInfo.environment
        let configured = environment["AISCEND_SYMMETRY_FUNCTION_URL"]
            ?? environment["AISCEND_SYMMETRY_API_URL"]
            ?? Bundle.main.object(forInfoDictionaryKey: "AISCEND_SYMMETRY_FUNCTION_URL") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "AISCEND_SYMMETRY_API_URL") as? String
        return configured.flatMap(URL.init(string:))
    }()
    var session: URLSession = .shared

    func analyze(frontalImageData: Data) async throws -> SymmetryAnalysisResult {
        guard let endpoint, endpoint.scheme == "https" else { throw SymmetryAnalysisError.notConfigured }

        let boundary = "AIScendBoundary-\(UUID().uuidString)"
        var body = Data()
        body.appendUTF8("--\(boundary)\r\n")
        body.appendUTF8("Content-Disposition: form-data; name=\"frontal\"; filename=\"frontal.jpg\"\r\n")
        body.appendUTF8("Content-Type: image/jpeg\r\n\r\n")
        body.append(frontalImageData)
        body.appendUTF8("\r\n--\(boundary)--\r\n")

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        await AppCheckRequestSigner.sign(&request)

        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw SymmetryAnalysisError.invalidResult }
        guard (200..<300).contains(response.statusCode) else {
            throw SymmetryAnalysisError.server(response.statusCode, response.value(forHTTPHeaderField: "Retry-After"))
        }
        guard let result = try? JSONDecoder().decode(SymmetryAnalysisResult.self, from: data),
              let bestPoint = result.best_point,
              let weakestPoint = result.weakest_point,
              result.score.isFinite, (0...100).contains(result.score),
              bestPoint.score.isFinite, (0...100).contains(bestPoint.score),
              weakestPoint.score.isFinite, (0...100).contains(weakestPoint.score),
              !bestPoint.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !weakestPoint.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SymmetryAnalysisError.invalidResult
        }
        return result
    }
}

private extension Data {
    mutating func appendUTF8(_ value: String) {
        append(Data(value.utf8))
    }
}
