//
//  SkinAnalysisServices.swift
//  AIscend
//

import Foundation

struct SkinOverallScoreService: Sendable {
    func overallPositiveScore(for scan: SavedSkinScan) -> Double? {
        let weighted = scan.metrics.compactMap { metric -> (score: Double, weight: Double)? in
            let configuration = SkinMetricCatalog.configuration(for: metric.type)
            guard configuration.contributesToOverallScore,
                  metric.isReliable,
                  let score = metric.positiveDisplayScore
            else { return nil }
            let confidenceWeight = max(metric.confidence ?? 1, 0.35)
            return (score, max(configuration.reliabilityWeight * confidenceWeight, 0.01))
        }

        guard !weighted.isEmpty else { return nil }
        let totalWeight = weighted.reduce(0) { $0 + $1.weight }
        guard totalWeight > 0 else { return nil }
        return weighted.reduce(0) { $0 + ($1.score * $1.weight) } / totalWeight
    }

    func overallPositivePercentage(for scan: SavedSkinScan) -> Double? {
        overallPositiveScore(for: scan).map { $0 * 10 }
    }
}

struct SkinComparisonConfiguration: Hashable, Sendable {
    var unchangedThreshold = 0.15
    var meaningfulPreviousSeverityThreshold = 3.0
    var worstMetricPoolCount = 5
}

struct SkinScanComparisonService: Sendable {
    let configuration: SkinComparisonConfiguration

    init(configuration: SkinComparisonConfiguration = SkinComparisonConfiguration()) {
        self.configuration = configuration
    }

    func comparison(current: SavedSkinScan, previous: SavedSkinScan) -> SkinScanComparison? {
        guard current.scanID != previous.scanID, previous.createdAt < current.createdAt else { return nil }

        let previousByType = Dictionary(uniqueKeysWithValues: previous.metrics.map { ($0.type, $0) })
        let metricComparisons = current.metrics.map { currentMetric -> SkinMetricComparison in
            guard let previousMetric = previousByType[currentMetric.type],
                  currentMetric.isReliable,
                  previousMetric.isReliable,
                  let currentRaw = currentMetric.rawSeverityScore,
                  let previousRaw = previousMetric.rawSeverityScore
            else {
                return SkinMetricComparison(
                    metricType: currentMetric.type,
                    previousRawSeverity: previousByType[currentMetric.type]?.rawSeverityScore,
                    currentRawSeverity: currentMetric.rawSeverityScore,
                    rawChange: nil,
                    improvement: nil,
                    improvementPercentage: nil,
                    status: .notComparable
                )
            }

            let rawChange = currentRaw - previousRaw
            let previousConcern = previousMetric.concernDisplayScore ?? 0
            let currentConcern = currentMetric.concernDisplayScore ?? 0
            let improvement = previousConcern - currentConcern
            let percentage = previousConcern > 0 ? (improvement / previousConcern) * 100 : 0
            let status: SkinMetricComparisonStatus
            if abs(improvement) < configuration.unchangedThreshold {
                status = .unchanged
            } else if improvement > 0 {
                status = .improved
            } else {
                status = .worsened
            }

            return SkinMetricComparison(
                metricType: currentMetric.type,
                previousRawSeverity: previousRaw,
                currentRawSeverity: currentRaw,
                rawChange: rawChange,
                improvement: improvement,
                improvementPercentage: percentage,
                status: status
            )
        }

        return SkinScanComparison(
            currentScanID: current.scanID,
            previousScanID: previous.scanID,
            currentDate: current.createdAt,
            previousDate: previous.createdAt,
            metricComparisons: metricComparisons,
            meaningfulImprovements: meaningfulImprovements(current: current, previous: previous)
        )
    }

    func meaningfulImprovements(
        current: SavedSkinScan,
        previous: SavedSkinScan,
        maximumCount: Int = 3
    ) -> [SkinMetricImprovement] {
        guard maximumCount > 0 else { return [] }

        let worstPrevious = previous.metrics
            .filter { metric in
                metric.isReliable
                    && (metric.concernDisplayScore ?? -.infinity) >= configuration.meaningfulPreviousSeverityThreshold
            }
            .sorted { lhs, rhs in
                let lhsConcern = lhs.concernDisplayScore ?? -.infinity
                let rhsConcern = rhs.concernDisplayScore ?? -.infinity
                if lhsConcern != rhsConcern { return lhsConcern > rhsConcern }
                return SkinMetricCatalog.configuration(for: lhs.type).ordering
                    < SkinMetricCatalog.configuration(for: rhs.type).ordering
            }
            .prefix(configuration.worstMetricPoolCount)

        let currentByType = Dictionary(uniqueKeysWithValues: current.metrics.map { ($0.type, $0) })
        return worstPrevious.compactMap { previousMetric -> SkinMetricImprovement? in
            guard let currentMetric = currentByType[previousMetric.type],
                  currentMetric.isReliable,
                  let previousRaw = previousMetric.rawSeverityScore,
                  let currentRaw = currentMetric.rawSeverityScore
            else { return nil }

            let previousConcern = previousMetric.concernDisplayScore ?? 0
            let currentConcern = currentMetric.concernDisplayScore ?? 0
            let improvement = previousConcern - currentConcern
            guard improvement >= configuration.unchangedThreshold else { return nil }
            let percentage = previousConcern > 0 ? (improvement / previousConcern) * 100 : 0
            return SkinMetricImprovement(
                metricType: previousMetric.type,
                previousRawSeverity: previousRaw,
                currentRawSeverity: currentRaw,
                absoluteImprovement: improvement,
                improvementPercentage: percentage
            )
        }
        .sorted { lhs, rhs in
            if lhs.previousRawSeverity != rhs.previousRawSeverity {
                return lhs.previousRawSeverity > rhs.previousRawSeverity
            }
            if lhs.absoluteImprovement != rhs.absoluteImprovement {
                return lhs.absoluteImprovement > rhs.absoluteImprovement
            }
            return lhs.improvementPercentage > rhs.improvementPercentage
        }
        .prefix(maximumCount)
        .map { $0 }
    }
}

struct SkinConcernRankingService: Sendable {
    func topConcerns(for scan: SavedSkinScan, maximumCount: Int = 3) -> [SkinMetric] {
        scan.metrics
            .filter(\.isReliable)
            .sorted { lhs, rhs in
                let lhsConcern = lhs.concernDisplayScore ?? -.infinity
                let rhsConcern = rhs.concernDisplayScore ?? -.infinity
                if lhsConcern != rhsConcern { return lhsConcern > rhsConcern }
                let lhsConfidence = lhs.confidence ?? 0
                let rhsConfidence = rhs.confidence ?? 0
                if lhsConfidence != rhsConfidence { return lhsConfidence > rhsConfidence }
                return SkinMetricCatalog.configuration(for: lhs.type).ordering
                    < SkinMetricCatalog.configuration(for: rhs.type).ordering
            }
            .prefix(max(maximumCount, 0))
            .map { $0 }
    }
}

enum SkinAgePresentationService {
    static func wording(estimatedSkinAge: Double?, actualAge: Int?) -> String? {
        guard let estimatedSkinAge, estimatedSkinAge.isFinite else { return nil }
        guard let actualAge else {
            return "Estimated skin age: \(Int(estimatedSkinAge.rounded()))"
        }

        let difference = estimatedSkinAge - Double(actualAge)
        if abs(difference) < 1 {
            return "About the same as your age"
        }

        let years = Int(abs(difference).rounded())
        return difference < 0
            ? "\(years) year\(years == 1 ? "" : "s") younger than your age"
            : "\(years) year\(years == 1 ? "" : "s") above your age"
    }
}

enum SkinRegionPresentationService {
    /// Region names always refer to the user's anatomical left and right, independent of selfie mirroring.
    static func visualResults(from results: [FaceRegionResult]) -> [FaceRegionResult] {
        guard let combined = results.first(where: { $0.region == .underEyes }) else { return results }
        var output = results
        if !results.contains(where: { $0.region == .leftUnderEye }) {
            output.append(copy(combined, to: .leftUnderEye))
        }
        if !results.contains(where: { $0.region == .rightUnderEye }) {
            output.append(copy(combined, to: .rightUnderEye))
        }
        return output
    }

    private static func copy(_ result: FaceRegionResult, to region: FaceSkinRegion) -> FaceRegionResult {
        FaceRegionResult(
            region: region,
            primaryConcern: result.primaryConcern,
            rawSeverityScore: result.rawSeverityScore,
            severity: result.severity,
            confidence: result.confidence
        )
    }
}

enum SkinAnalysisResponseMapper {
    static func response(from record: PersistedScanRecord) -> SkinAnalysisResponse? {
        let root = record.payload.rootRaw.isEmpty ? record.payload.raw : record.payload.rootRaw
        guard !root.isEmpty,
              let data = try? JSONEncoder().encode(ScanJSONValue.object(root)),
              let response = try? JSONDecoder().decode(SkinAnalysisResponse.self, from: data),
              !response.metrics.isEmpty
        else { return nil }
        return response
    }

    static func savedScan(
        from record: PersistedScanRecord,
        authenticatedUserUID: String
    ) -> SavedSkinScan? {
        guard let response = response(from: record) else { return nil }
        return savedScan(
            from: response,
            authenticatedUserUID: authenticatedUserUID,
            fallbackScanID: record.meta.scanId,
            fallbackDate: record.savedAt,
            fallbackOriginalURL: url(from: record.meta.frontUrl),
            source: record.meta.source,
            captureType: record.meta.type
        )
    }

    static func savedScan(
        from response: SkinAnalysisResponse,
        authenticatedUserUID: String,
        fallbackScanID: String? = nil,
        fallbackDate: Date? = nil,
        fallbackOriginalURL: URL? = nil,
        source: String? = "scan-flow",
        captureType: String? = nil
    ) -> SavedSkinScan? {
        guard !authenticatedUserUID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !response.metrics.isEmpty
        else { return nil }

        let createdAt = response.createdAt ?? fallbackDate ?? .now
        let originalURL = preferredDisplayURL(response.originalImageURL, fallbackOriginalURL)
        let scanID = stableScanID(
            response.scanID ?? fallbackScanID,
            date: createdAt,
            imageURL: originalURL
        )
        return SavedSkinScan(
            scanID: scanID,
            userUID: authenticatedUserUID,
            createdAt: createdAt,
            originalImageURL: originalURL,
            improvedImageURL: response.improvedImageURL,
            metrics: response.metrics,
            skinType: response.skinType,
            estimatedSkinAge: response.estimatedSkinAge,
            faceRegionResults: response.faceRegionResults,
            warnings: response.warnings,
            modelVersions: response.modelVersions,
            processingVersion: response.processingVersion,
            processingTimeMilliseconds: response.processingTimeMilliseconds,
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
            source: source,
            captureType: captureType
        )
    }

    private static func preferredDisplayURL(_ first: URL?, _ second: URL?) -> URL? {
        [first, second]
            .compactMap { $0 }
            .max { displayURLPriority($0) < displayURLPriority($1) }
    }

    private static func displayURLPriority(_ url: URL) -> Int {
        if url.isFileURL {
            return FileManager.default.fileExists(atPath: url.path) ? 4 : 0
        }
        if ["https", "http"].contains(url.scheme?.lowercased()) {
            return 3
        }
        return url.scheme == nil ? 1 : 2
    }

    private static func stableScanID(_ candidate: String?, date: Date, imageURL: URL?) -> String {
        if let candidate = candidate?.trimmingCharacters(in: .whitespacesAndNewlines),
           !candidate.isEmpty,
           !candidate.contains("/") {
            return candidate
        }

        let milliseconds = Int64((date.timeIntervalSince1970 * 1_000).rounded())
        let imageComponent = imageURL?.deletingPathExtension().lastPathComponent
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
        return ["skin", String(milliseconds), imageComponent]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: "-")
    }

    private static func url(from rawValue: String?) -> URL? {
        guard let rawValue = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines), !rawValue.isEmpty else { return nil }
        if rawValue.hasPrefix("/") { return URL(fileURLWithPath: rawValue) }
        return URL(string: rawValue)
    }
}

extension PersistedScanRecord {
    var containsSkinAnalysis: Bool {
        SkinAnalysisResponseMapper.response(from: self) != nil
    }
}
