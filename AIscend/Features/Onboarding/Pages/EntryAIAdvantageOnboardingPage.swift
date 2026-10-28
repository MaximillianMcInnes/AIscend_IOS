//
//  EntryAIAdvantageOnboardingPage.swift
//  AIscend
//
//  Cendi explains why AIscend reads faces better than generic apps: Cendi scans
//  inside a 3D orbit, then a generic-vs-AIscend comparison fills in row by row.
//

import SwiftUI

struct EntryAIAdvantageOnboardingPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let onReady: () -> Void

    @State private var revealedRows = 0

    private let rows: [EntryAIComparisonRow] = [
        EntryAIComparisonRow(generic: "One flat 2D guess", aiscend: "3D structure read", symbol: "cube.transparent", tint: EntryOnboardingStyle.cyan),
        EntryAIComparisonRow(generic: "Breaks on tilted photos", aiscend: "Angle aware", symbol: "viewfinder", tint: EntryOnboardingStyle.purpleSoft),
        EntryAIComparisonRow(generic: "Trained on studio shots", aiscend: "Real-world lighting", symbol: "sun.max.fill", tint: Color(hex: "FFD166")),
        EntryAIComparisonRow(generic: "Recycled generic scoring", aiscend: "Built for looks", symbol: "brain.head.profile", tint: EntryOnboardingStyle.mint)
    ]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Why I beat generic face apps")
                            .font(.system(size: 30, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)

                        Text("I run on AIscend’s in-house models, so I read your face in 3D, from any angle, in real lighting.")
                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                            .foregroundStyle(EntryOnboardingStyle.mutedText)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 10)

                    EntryAICendiScanCard()

                    EntryAIComparisonCard(rows: rows, revealedRows: revealedRows)

                    Color.clear.frame(height: 1).id("ai-advantage-bottom")
                }
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.horizontal, 22)
                .padding(.bottom, 22)
            }
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityIdentifier("entry-onboarding-ai-advantage")
            .task {
                guard !reduceMotion else {
                    revealedRows = rows.count
                    try? await Task.sleep(for: .seconds(1.2))
                    guard !Task.isCancelled else { return }
                    onReady()
                    return
                }

                try? await Task.sleep(for: .milliseconds(700))
                for index in rows.indices {
                    guard !Task.isCancelled else { return }
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.8)) {
                        revealedRows = index + 1
                    }
                    EntryOnboardingHaptics.stage()
                    if index == 1 {
                        withAnimation(.easeInOut(duration: 1.2)) {
                            proxy.scrollTo("ai-advantage-bottom", anchor: .bottom)
                        }
                    }
                    try? await Task.sleep(for: .milliseconds(480))
                }
                guard !Task.isCancelled else { return }
                onReady()
            }
        }
    }
}

private struct EntryAIComparisonRow: Identifiable {
    let generic: String
    let aiscend: String
    let symbol: String
    let tint: Color

    var id: String { aiscend }
}

/// Cendi scanning inside a tilted 3D orbit, with the four things it reads pinned to the corners.
private struct EntryAICendiScanCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spin = false
    @State private var pulse = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(
                    RadialGradient(
                        colors: [
                            EntryOnboardingStyle.purple.opacity(0.30),
                            EntryOnboardingStyle.panelStrong.opacity(0.92),
                            EntryOnboardingStyle.panelStrong
                        ],
                        center: .center,
                        startRadius: 10,
                        endRadius: 220
                    )
                )

            EntryAIDotGrid()
                .fill(Color.white.opacity(0.07))
                .mask(RadialGradient(colors: [.white, .clear], center: .center, startRadius: 40, endRadius: 190))
                .allowsHitTesting(false)

            ZStack {
                orbit(width: 250, height: 74, tint: EntryOnboardingStyle.cyan, tilt: -14)
                orbit(width: 222, height: 96, tint: EntryOnboardingStyle.mint, tilt: 22)

                Circle()
                    .fill(EntryOnboardingStyle.purple.opacity(pulse ? 0.34 : 0.18))
                    .frame(width: 170, height: 170)
                    .blur(radius: 34)

                CendiView(mood: .scanning, size: 124)
            }
            .allowsHitTesting(true)

            VStack {
                HStack {
                    EntryAIStatusPill(title: "3D depth", symbol: "cube.fill", tint: EntryOnboardingStyle.cyan)
                    Spacer()
                    EntryAIStatusPill(title: "Angle aware", symbol: "viewfinder", tint: EntryOnboardingStyle.purpleSoft)
                }
                Spacer()
                HStack {
                    EntryAIStatusPill(title: "Real-world light", symbol: "sun.max.fill", tint: Color(hex: "FFD166"))
                    Spacer()
                    EntryAIStatusPill(title: "In-house model", symbol: "bolt.fill", tint: EntryOnboardingStyle.mint)
                }
            }
            .padding(14)
        }
        .frame(height: 240)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.14),
                            EntryOnboardingStyle.purple.opacity(0.36),
                            EntryOnboardingStyle.mint.opacity(0.22)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: EntryOnboardingStyle.purple.opacity(0.22), radius: 26, x: 0, y: 14)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 4.5).repeatForever(autoreverses: false)) {
                spin = true
            }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }

    /// A ring seen at an angle: a dashed ellipse with a bright bead travelling along it.
    private func orbit(width: CGFloat, height: CGFloat, tint: Color, tilt: Double) -> some View {
        // Ramanujan's ellipse perimeter, so one dash cycle is exactly one lap.
        let a = width / 2, b = height / 2
        let perimeter = .pi * (3 * (a + b) - ((3 * a + b) * (a + 3 * b)).squareRoot())
        let bead: CGFloat = 56
        return ZStack {
            Ellipse()
                .stroke(tint.opacity(0.22), style: StrokeStyle(lineWidth: 1.2, dash: [3, 6]))
            Ellipse()
                .stroke(
                    tint.opacity(0.9),
                    style: StrokeStyle(lineWidth: 2.4, lineCap: .round, dash: [bead, perimeter - bead], dashPhase: spin ? -perimeter : 0)
                )
        }
        .frame(width: width, height: height)
        .rotationEffect(.degrees(tilt))
        .shadow(color: tint.opacity(0.5), radius: 6)
    }
}

private struct EntryAIComparisonCard: View {
    let rows: [EntryAIComparisonRow]
    let revealedRows: Int

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("Generic apps")
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 6) {
                    CendiView(mood: .happy, size: 18, showsHalo: false, isInteractive: false)
                    Text("AIscend")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.system(size: 12, weight: .heavy, design: .rounded))
            .textCase(.uppercase)
            .tracking(1.2)
            .foregroundStyle(Color.white.opacity(0.5))
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                let shown = index < revealedRows
                HStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .black))
                            .foregroundStyle(Color(hex: "FF7A90").opacity(0.8))
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(Color(hex: "FF7A90").opacity(0.12)))
                        Text(row.generic)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.42))
                            .strikethrough(shown, color: Color.white.opacity(0.28))
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 8) {
                        Image(systemName: row.symbol)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(row.tint)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(row.tint.opacity(0.16)))
                            .shadow(color: row.tint.opacity(shown ? 0.5 : 0), radius: 8)
                        Text(row.aiscend)
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .opacity(shown ? 1 : 0)
                    .offset(x: shown ? 0 : 14)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(alignment: .trailing) {
                    // The winning column glows a little as its row lands.
                    GeometryReader { geo in
                        LinearGradient(colors: [row.tint.opacity(0), row.tint.opacity(shown ? 0.10 : 0)], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width / 2)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                .overlay(alignment: .top) {
                    Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Generic apps: \(row.generic). AIscend: \(row.aiscend).")
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(EntryOnboardingStyle.panelStroke, lineWidth: 1)
        )
    }
}

private struct EntryAIStatusPill: View {
    let title: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .heavy))
                .foregroundStyle(tint)

            Text(title)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Capsule(style: .continuous).fill(Color(hex: "120A26").opacity(0.82)))
        .overlay(Capsule(style: .continuous).stroke(tint.opacity(0.30), lineWidth: 1))
    }
}

private struct EntryAIDotGrid: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let step: CGFloat = 18
        var y = rect.minY + step / 2
        while y < rect.maxY {
            var x = rect.minX + step / 2
            while x < rect.maxX {
                path.addEllipse(in: CGRect(x: x - 1, y: y - 1, width: 2, height: 2))
                x += step
            }
            y += step
        }
        return path
    }
}

#Preview {
    EntryAIAdvantageOnboardingPage(onReady: {})
        .background(AIscendTheme.Colors.appBackground)
}
