//
//  EyesResultsPage.swift
//  AIscend
//

import SwiftUI

struct EyesResultsPage: View {
    private let result: ScanResult?
    private let isPaid: Bool
    private let step: Int
    private let total: Int
    private let goNext: () -> Void
    private let onUpgrade: () -> Void

    init(result: ScanResult?, isPaid: Bool, step: Int, total: Int, goNext: @escaping () -> Void, onUpgrade: @escaping () -> Void) {
        self.result = result
        self.isPaid = isPaid
        self.step = step
        self.total = total
        self.goNext = goNext
        self.onUpgrade = onUpgrade
    }

    var body: some View {
        ResultsFullscreenShell(
            title: "Eyes & Brows",
            subtitle: "Eye geometry, spacing, and eyebrow traits",
            step: step,
            total: total,
            topRight: { ScanResultsAccessPill(isPaid: isPaid, onUpgrade: onUpgrade) },
            bottomCTA: { ResultsNextButton(title: "Next: Lips", systemImage: "arrow.right", action: goNext) }
        ) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                ResultsAnimatedPageHero(
                    title: "Eye-area analysis",
                    copy: "Landmark geometry and descriptive model traits are paired in one read. Technical values remain available inside each disclosure.",
                    systemImage: "eye.fill",
                    score: result?.scores.eyes
                )

                if let spacing = EyeSpacingReading(result: result) {
                    EyeSpacingRangeCard(reading: spacing)
                        .resultsCardEntrance(index: 1)
                }

                ResultsOwnedMetricSections(
                    sections: ScanResultPagePresentation.sections(for: .eyes, result: result),
                    isPaid: isPaid,
                    freeMetricIDs: ["canthal_tilt", "eye_spacing"],
                    onUpgrade: onUpgrade
                )
            }
        }
    }
}


/// Where the user's eye spacing sits between close-set and wide-set. Uses the measured
/// eye-separation ratio when the scan has it, otherwise the model's spacing class.
struct EyeSpacingReading: Equatable {
    static let idealRange: ClosedRange<Double> = 45...47
    private static let domain: ClosedRange<Double> = 43...49

    enum Zone: Equatable {
        case close, ideal, wide

        var title: String {
            switch self {
            case .close: "Close-set"
            case .ideal: "Ideal"
            case .wide: "Wide-set"
            }
        }
    }

    /// 0 = closest, 1 = widest.
    let position: Double
    let zone: Zone
    let measuredText: String?

    init?(result: ScanResult?) {
        guard let result else { return nil }

        let ratio = result.ratioRankings
            .first { ScanResultPagePresentation.normalizedKey($0.id) == "eyeseparationratio" && $0.supported }?
            .value
            ?? result.facialRatios
                .first { ScanResultPagePresentation.normalizedKey($0.id.components(separatedBy: ".").last ?? $0.id) == "eyeseparationratio" }?
                .value

        if let ratio, ratio.isFinite {
            // Some payloads report the ratio as a fraction rather than a percentage.
            let percent = ratio <= 1 ? ratio * 100 : ratio
            let domain = Self.domain
            position = min(max((percent - domain.lowerBound) / (domain.upperBound - domain.lowerBound), 0), 1)
            if percent < Self.idealRange.lowerBound {
                zone = .close
            } else if percent > Self.idealRange.upperBound {
                zone = .wide
            } else {
                zone = .ideal
            }
            measuredText = String(format: "%.1f%%", percent)
            return
        }

        guard let label = result.frontProfile.eyes
            .first(where: { ScanResultPagePresentation.normalizedKey($0.id) == "eyespacing" })?
            .formattedValue
            .lowercased(),
            !label.isEmpty else { return nil }

        if label.contains("close") || label.contains("narrow") {
            position = 0.17
            zone = .close
        } else if label.contains("wide") || label.contains("far") {
            position = 0.83
            zone = .wide
        } else {
            position = 0.5
            zone = .ideal
        }
        measuredText = nil
    }
}

struct EyeSpacingRangeCard: View {
    let reading: EyeSpacingReading

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    private var tint: Color {
        reading.zone == .ideal ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentAmber
    }

    var body: some View {
        ResultsAuroraPanel(intensity: .standard, cornerRadius: 26) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Eye spacing range")
                            .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                        Text("Ideal: \(Int(EyeSpacingReading.idealRange.lowerBound))–\(Int(EyeSpacingReading.idealRange.upperBound))% of face width")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(reading.zone.title)
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(tint)
                        if let measured = reading.measuredText {
                            Text(measured)
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                                .monospacedDigit()
                        }
                    }
                }

                GeometryReader { proxy in
                    let width = proxy.size.width
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        AIscendTheme.Colors.accentAmber.opacity(0.55),
                                        AIscendTheme.Colors.success.opacity(0.75),
                                        AIscendTheme.Colors.success.opacity(0.75),
                                        AIscendTheme.Colors.accentAmber.opacity(0.55)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(height: 10)

                        // Ideal band, 45–47 inside the 43–49 domain.
                        Capsule()
                            .stroke(Color.white.opacity(0.7), lineWidth: 1.5)
                            .frame(width: width / 3, height: 16)
                            .offset(x: width / 3)

                        Circle()
                            .fill(Color.white)
                            .frame(width: 20, height: 20)
                            .overlay(Circle().stroke(tint, lineWidth: 4))
                            .shadow(color: tint.opacity(0.8), radius: 8)
                            .offset(x: (width - 20) * CGFloat(appeared ? reading.position : 0.5))
                    }
                    .frame(height: 22)
                }
                .frame(height: 22)

                HStack {
                    Text("Close-set")
                    Spacer()
                    Text("Ideal")
                        .foregroundStyle(AIscendTheme.Colors.success)
                    Spacer()
                    Text("Wide-set")
                }
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Eye spacing: \(reading.zone.title)\(reading.measuredText.map { ", \($0)" } ?? ""). Ideal range 45 to 47 percent of face width.")
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.8, dampingFraction: 0.75).delay(0.2)) {
                appeared = true
            }
        }
    }
}
