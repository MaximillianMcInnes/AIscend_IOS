//
//  EntryMetricBarMeterCard.swift
//  AIscend
//

import SwiftUI

/// A headline capsule bar plus supporting metric rows, animated on appear.
/// Generalized from the original `HabitImpactCard` (formerly private to
/// `EntryHabitImpactOnboardingPage`) so the same visual language can drive
/// the real-data "Your Score"/"Your Potential" onboarding pages.
struct MetricBarHeadline {
    let symbol: String
    let title: String
    let valueText: String
    let value: Double
    let barLabel: String?
    let accentColor: Color
    let gradient: LinearGradient

    init(
        symbol: String,
        title: String,
        valueText: String,
        value: Double,
        barLabel: String? = nil,
        accentColor: Color,
        gradient: LinearGradient
    ) {
        self.symbol = symbol
        self.title = title
        self.valueText = valueText
        self.value = value
        self.barLabel = barLabel
        self.accentColor = accentColor
        self.gradient = gradient
    }
}

struct MetricBarRow: Identifiable {
    let id = UUID()
    let symbol: String
    let title: String
    let value: Double
}

struct EntryMetricBarMeterCard: View {
    let headline: MetricBarHeadline
    let rows: [MetricBarRow]

    @State private var animate = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                Label(headline.title, systemImage: headline.symbol)
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)

                Spacer()

                Text(headline.valueText)
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(headline.accentColor)
                    .contentTransition(.numericText())
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.08))

                    Capsule(style: .continuous)
                        .fill(headline.gradient)
                        .frame(width: geometry.size.width * (animate ? headline.value : 0.04))
                        .shadow(color: headline.accentColor.opacity(0.50), radius: 18, x: 0, y: 0)

                    if let barLabel = headline.barLabel {
                        Text(barLabel)
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.leading, 18)
                    }
                }
            }
            .frame(height: 50)

            VStack(spacing: 12) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    metricRow(row, delay: 0.12 + 0.15 * Double(index + 1))
                }
            }
        }
        .padding(24)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color.white.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
        .onAppear {
            guard !reduceMotion else {
                animate = true
                return
            }

            animate = false
            withAnimation(.spring(response: 0.72, dampingFraction: 0.78).delay(0.12)) {
                animate = true
            }
        }
    }

    /// `delay` staggers each row's number and bar in one after another, instead of every
    /// row (and the headline above them) snapping to their final value in one shared spring.
    private func metricRow(_ row: MetricBarRow, delay: Double) -> some View {
        HStack(spacing: 12) {
            Image(systemName: row.symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(headline.accentColor)
                .frame(width: 30, height: 30)
                .background(Circle().fill(headline.accentColor.opacity(0.14)))

            // Title sits above the bar so long feature names never truncate.
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline) {
                    Text(row.title)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Text("\(Int((row.value * 100).rounded()))")
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .foregroundStyle(headline.accentColor)
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                        .opacity(animate ? 1 : 0)
                }

                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.08))

                        Capsule(style: .continuous)
                            .fill(headline.gradient)
                            .frame(width: geometry.size.width * (animate ? row.value : 0.10))
                            .shadow(color: headline.accentColor.opacity(0.45), radius: 6)
                    }
                }
                .frame(height: 8)
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.8).delay(delay), value: animate)
    }
}

#Preview {
    EntryMetricBarMeterCard(
        headline: MetricBarHeadline(
            symbol: "faceid",
            title: "Overall",
            valueText: "81",
            value: 0.813,
            accentColor: EntryOnboardingStyle.purpleSoft,
            gradient: EntryOnboardingStyle.primaryGradient
        ),
        rows: [
            MetricBarRow(symbol: "sparkles", title: "Eyes", value: 0.95),
            MetricBarRow(symbol: "scope", title: "Nose", value: 0.55)
        ]
    )
    .padding(24)
    .background(Color.black)
}
