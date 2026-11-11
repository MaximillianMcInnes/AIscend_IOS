//
//  EntryPotentialProjectionOnboardingPage.swift
//  AIscend
//

import Charts
import SwiftUI

struct EntryPotentialProjectionOnboardingPage: View {
    let result: SymmetryAnalysisResult?

    var body: some View {
        EntryOnboardingPageContainer(
            title: "AIscend Premium vs casual",
            subtitle: "Three paths from the same starting score. The structured one pulls away fast."
        ) {
            content
                .padding(.top, 2)
        }
    }

    @ViewBuilder
    private var content: some View {
        if let result {
            VStack(spacing: 14) {
                EntryProjectionPathsChart(score: result.score)

                Text("Projected paths for consistent use—illustrative, not guaranteed. Only future scans measure real change.")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.48))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text("Retake this baseline to see your projection here.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }
}

/// Three projected paths over 12 weeks, from the user's real measured score. Axis labels sit
/// inside padded plot space and the legend is its own stack, so nothing clips.
private struct EntryProjectionPathsChart: View {
    let score: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var reveal: Double = 0

    private struct Track: Identifiable {
        let id: String
        let name: String
        let end: Double
        let color: Color
        let lineWidth: CGFloat
        let dashed: Bool
        /// Shape of the climb: higher = faster early gains.
        let ease: Double
    }

    private struct Point: Identifiable {
        let id: String
        let path: String
        let week: Int
        let value: Double
    }

    private static let weeks = 12

    private var paths: [Track] {
        [
            Track(id: "premium", name: "AIscend Premium", end: EntrySymmetryPotential.projectedScore(from: score), color: EntryOnboardingStyle.purpleSoft, lineWidth: 4.5, dashed: false, ease: 1.9),
            Track(id: "casual", name: "Casual / free", end: EntrySymmetryPotential.casualScore(from: score), color: Color(hex: "FF765F"), lineWidth: 3, dashed: false, ease: 1.2),
            Track(id: "nothing", name: "Doing nothing", end: max(score - 3, 0), color: Color.white.opacity(0.5), lineWidth: 2, dashed: true, ease: 1)
        ]
    }

    private func points(for path: Track) -> [Point] {
        (0...Self.weeks).map { week in
            let t = Double(week) / Double(Self.weeks)
            let shaped = 1 - pow(1 - t, path.ease)
            return Point(id: "\(path.id)-\(week)", path: path.id, week: week, value: score + (path.end - score) * shaped * reveal)
        }
    }

    private var yDomain: ClosedRange<Double> {
        let low = max(floor((score - 3 - 3) / 5) * 5, 0)
        let high = min(ceil((EntrySymmetryPotential.projectedScore(from: score) + 2) / 5) * 5, 100)
        return low...max(high, low + 10)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your next 12 weeks")
                    .font(.system(size: 19, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Spacer(minLength: 8)
                Text("PROJECTED")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(Color.white.opacity(0.45))
            }

            chart
                .frame(height: 188)

            VStack(spacing: 6) {
                ForEach(paths) { path in
                    legendRow(path)
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.white.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .onAppear {
            guard !reduceMotion else {
                reveal = 1
                return
            }
            reveal = 0
            withAnimation(.easeInOut(duration: 1.3).delay(0.3)) { reveal = 1 }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "Projected over 12 weeks from your score of \(Int(score.rounded())): "
                + paths.map { "\($0.name) \(Int($0.end.rounded()))" }.joined(separator: ", ")
                + ". Illustrative, not guaranteed."
        )
    }

    private var chart: some View {
        let premium = paths[0]
        let low = yDomain.lowerBound

        return Chart {
            ForEach(points(for: premium)) { point in
                AreaMark(
                    x: .value("Week", point.week),
                    yStart: .value("Floor", low),
                    yEnd: .value("Score", point.value)
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(LinearGradient(colors: [premium.color.opacity(0.32), premium.color.opacity(0)], startPoint: .top, endPoint: .bottom))
            }

            ForEach(paths.reversed()) { path in
                ForEach(points(for: path)) { point in
                    LineMark(
                        x: .value("Week", point.week),
                        y: .value("Score", point.value),
                        series: .value("Path", path.id)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(path.color)
                    .lineStyle(StrokeStyle(lineWidth: path.lineWidth, lineCap: .round, lineJoin: .round, dash: path.dashed ? [4, 5] : []))
                }

                PointMark(x: .value("Week", Self.weeks), y: .value("Score", score + (path.end - score) * reveal))
                    .symbolSize(path.id == "premium" ? 110 : 60)
                    .foregroundStyle(path.color)
                    .opacity(reveal)
            }

            PointMark(x: .value("Week", 0), y: .value("Score", score))
                .symbolSize(90)
                .foregroundStyle(.white)
                .annotation(position: .top, alignment: .leading, spacing: 6) {
                    Text("You · \(Int(score.rounded()))")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                        .fixedSize()
                }
        }
        .chartXScale(domain: 0...Self.weeks, range: .plotDimension(startPadding: 10, endPadding: 14))
        .chartYScale(domain: yDomain)
        .chartXAxis {
            AxisMarks(values: [0, 4, 8, 12]) { value in
                AxisGridLine().foregroundStyle(Color.white.opacity(0.06))
                AxisValueLabel(centered: false, anchor: value.index == 0 ? .topLeading : (value.index == 3 ? .topTrailing : .top)) {
                    if let week = value.as(Int.self) {
                        Text(week == 0 ? "Now" : "Wk \(week)")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.55))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(Color.white.opacity(0.08))
                AxisValueLabel {
                    if let v = value.as(Double.self) {
                        Text("\(Int(v))")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.45))
                    }
                }
            }
        }
        .chartLegend(.hidden)
    }

    private func legendRow(_ path: Track) -> some View {
        let isHero = path.id == "premium"
        let delta = Int((path.end - score).rounded())

        return HStack(spacing: 10) {
            Capsule()
                .fill(path.color)
                .frame(width: 22, height: path.dashed ? 3 : 5)
            Text(path.name)
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            Text(delta >= 0 ? "+\(delta)" : "\(delta)")
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(path.color)
                .monospacedDigit()
            Text("\(Int(path.end.rounded()))")
                .font(.system(size: 17, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
                .frame(minWidth: 30, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .frame(height: 36)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isHero ? path.color.opacity(0.14) : Color.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isHero ? path.color.opacity(0.5) : Color.clear, lineWidth: 1)
        )
    }
}

#Preview {
    EntryPotentialProjectionOnboardingPage(
        result: SymmetryAnalysisResult(
            score: 81.3,
            best_point: SymmetryAnalysisPoint(name: "eyes", score: 95),
            weakest_point: SymmetryAnalysisPoint(name: "nose", score: 55)
        )
    )
    .background(Color.black)
}
