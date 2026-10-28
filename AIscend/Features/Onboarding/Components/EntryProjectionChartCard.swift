//
//  EntryProjectionChartCard.swift
//  AIscend
//

import SwiftUI

/// A hand-drawn before/after comparison curve, generalized from the original
/// `ResultsChartCard` (formerly private to `EntryLongTermResultsPage`) so it can
/// be driven by a caller-supplied set of curves instead of three fixed ones.
struct ProgressCurve {
    let title: String
    let color: Color
    let lineWidth: CGFloat
    let glowRadius: CGFloat
    let glowOpacity: Double
    let endProgress: CGFloat
    let startY: CGFloat
    let endY: CGFloat
    let control1Y: CGFloat
    let control2Y: CGFloat

    init(
        title: String,
        color: Color,
        lineWidth: CGFloat,
        glowRadius: CGFloat,
        glowOpacity: Double,
        endProgress: CGFloat,
        startY: CGFloat,
        endY: CGFloat,
        control1Y: CGFloat,
        control2Y: CGFloat
    ) {
        self.title = title
        self.color = color
        self.lineWidth = lineWidth
        self.glowRadius = glowRadius
        self.glowOpacity = glowOpacity
        self.endProgress = endProgress
        self.startY = startY
        self.endY = endY
        self.control1Y = control1Y
        self.control2Y = control2Y
    }
}

struct ProgressCurvePath: Shape {
    let curve: ProgressCurve

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let start = CGPoint(x: rect.minX + 20, y: rect.height * curve.startY)
        let end = CGPoint(x: rect.maxX - 20, y: rect.height * curve.endY)

        path.move(to: start)
        path.addCurve(
            to: end,
            control1: CGPoint(x: rect.width * 0.32, y: rect.height * curve.control1Y),
            control2: CGPoint(x: rect.width * 0.62, y: rect.height * curve.control2Y)
        )

        return path
    }
}

struct EntryProjectionChartCard: View {
    let title: String
    let curves: [ProgressCurve]

    @State private var drawProgress = false
    @State private var pointPulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 18) {
            Text(title)
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.82)

            GeometryReader { geometry in
                ZStack {
                    VStack(spacing: 0) {
                        ForEach(0..<4, id: \.self) { _ in
                            Rectangle()
                                .fill(Color.white.opacity(0.10))
                                .frame(height: 1)
                                .frame(maxHeight: .infinity)
                        }
                    }
                    .padding(.horizontal, 8)

                    ForEach(Array(curves.enumerated()), id: \.offset) { index, curve in
                        chartLine(curve)
                            .animation(
                                reduceMotion ? nil : .easeInOut(duration: 1.05).delay(Double(index) * 0.10),
                                value: drawProgress
                            )
                    }

                    ForEach(Array(curves.enumerated()), id: \.offset) { _, curve in
                        chartEndpointDots(for: curve, in: geometry.size)
                    }
                }
            }
            .frame(height: 218)

            chartLegend
        }
        .padding(22)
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
                drawProgress = true
                pointPulse = false
                return
            }

            drawProgress = false
            pointPulse = false

            withAnimation(.easeInOut(duration: 0.95)) {
                drawProgress = true
            }

            withAnimation(.easeInOut(duration: 1.35).repeatForever(autoreverses: true).delay(0.7)) {
                pointPulse = true
            }
        }
    }

    private func chartLine(_ curve: ProgressCurve) -> some View {
        ProgressCurvePath(curve: curve)
            .trim(from: 0, to: drawProgress ? curve.endProgress : 0)
            .stroke(curve.color, style: StrokeStyle(lineWidth: curve.lineWidth, lineCap: .round, lineJoin: .round))
            .shadow(color: curve.color.opacity(curve.glowOpacity), radius: curve.glowRadius, x: 0, y: 0)
    }

    private func chartPoint(color: Color, position: CGPoint) -> some View {
        Circle()
            .fill(color)
            .frame(width: 22, height: 22)
            .overlay(Circle().stroke(.white, lineWidth: 4))
            .shadow(color: color.opacity(pointPulse ? 0.75 : 0.34), radius: pointPulse ? 18 : 8, x: 0, y: 0)
            .scaleEffect(pointPulse ? 1.08 : 0.94)
            .position(position)
    }

    private func chartEndpointDots(for curve: ProgressCurve, in size: CGSize) -> some View {
        ZStack {
            chartPoint(
                color: curve.color,
                position: CGPoint(x: 26, y: size.height * curve.startY)
            )

            chartPoint(
                color: curve.color,
                position: CGPoint(x: size.width - 26, y: size.height * curve.endY)
            )
            .opacity(drawProgress ? 1 : 0)
            .scaleEffect(drawProgress ? 1 : 0.72)
            .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.72).delay(0.9), value: drawProgress)
        }
    }

    private var chartLegend: some View {
        VStack(spacing: 8) {
            ForEach(Array(curves.reversed().enumerated()), id: \.offset) { _, curve in
                legend(curve)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private func legend(_ curve: ProgressCurve) -> some View {
        HStack(spacing: 10) {
            Capsule(style: .continuous)
                .fill(curve.color)
                .frame(width: 24, height: 5)

            Text(curve.title)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: .center)
        .frame(height: 32)
        .background(Color.white.opacity(0.06), in: Capsule(style: .continuous))
    }
}

#Preview {
    EntryProjectionChartCard(
        title: "Progress curve",
        curves: [
            ProgressCurve(
                title: "Casual approach",
                color: Color(hex: "FF553E"),
                lineWidth: 4,
                glowRadius: 10,
                glowOpacity: 0.30,
                endProgress: 0.94,
                startY: 0.76,
                endY: 0.62,
                control1Y: 0.70,
                control2Y: 0.66
            ),
            ProgressCurve(
                title: "AIscend Premium",
                color: EntryOnboardingStyle.mint,
                lineWidth: 6,
                glowRadius: 18,
                glowOpacity: 0.56,
                endProgress: 1,
                startY: 0.76,
                endY: 0.14,
                control1Y: 0.55,
                control2Y: 0.24
            )
        ]
    )
    .padding(24)
    .background(Color.black)
}
