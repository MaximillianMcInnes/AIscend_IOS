//
//  EntryAIAdvantageOnboardingPage.swift
//  AIscend
//

import SwiftUI

struct EntryAIAdvantageOnboardingPage: View {
    var body: some View {
        EntryOnboardingPageContainer(
            title: "Why we beat generic face apps",
            subtitle: "AIscend uses our best in-house models to read 3D facial structure, angled faces, and real-world photo conditions.",
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 18) {
                EntryAIModelCoreCard()

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 12),
                        GridItem(.flexible(), spacing: 12)
                    ],
                    spacing: 12
                ) {
                    EntryAISignalTile(
                        symbol: "cube.transparent",
                        title: "3D analysis",
                        caption: "Depth, balance, and structure instead of flat guesses.",
                        tint: EntryOnboardingStyle.cyan,
                        delay: 0.02
                    )

                    EntryAISignalTile(
                        symbol: "camera.metering.matrix",
                        title: "Angled-face detection",
                        caption: "Better reads when your photo is not perfectly straight on.",
                        tint: EntryOnboardingStyle.purpleSoft,
                        delay: 0.10
                    )

                    EntryAISignalTile(
                        symbol: "brain.head.profile",
                        title: "In-house models",
                        caption: "Built for looks analysis, not recycled generic scoring.",
                        tint: EntryOnboardingStyle.mint,
                        delay: 0.18
                    )

                    EntryAISignalTile(
                        symbol: "person.3.sequence.fill",
                        title: "Real-world datasets",
                        caption: "Trained around messy lighting, poses, and phone cameras.",
                        tint: Color(hex: "FFD166"),
                        delay: 0.26
                    )
                }
            }
        }
    }
}

private struct EntryAIModelCoreCard: View {
    @State private var scanSweep = false
    @State private var pulse = false
    @State private var rotate = false

    private let landmarks: [CGPoint] = [
        CGPoint(x: 0.50, y: 0.14),
        CGPoint(x: 0.32, y: 0.26),
        CGPoint(x: 0.68, y: 0.26),
        CGPoint(x: 0.28, y: 0.44),
        CGPoint(x: 0.72, y: 0.44),
        CGPoint(x: 0.50, y: 0.49),
        CGPoint(x: 0.38, y: 0.66),
        CGPoint(x: 0.62, y: 0.66),
        CGPoint(x: 0.50, y: 0.82)
    ]

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                EntryOnboardingStyle.panelStrong,
                                EntryOnboardingStyle.purple.opacity(0.16),
                                EntryOnboardingStyle.mint.opacity(0.10)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                GeometryReader { proxy in
                    let size = proxy.size

                    ZStack {
                        EntryAIGridShape()
                            .stroke(Color.white.opacity(0.075), lineWidth: 1)
                            .rotation3DEffect(.degrees(rotate ? 9 : -9), axis: (x: 0, y: 1, z: 0))
                            .offset(y: 12)

                        EntryAIFaceMesh(points: landmarks)
                            .trim(from: 0, to: pulse ? 1 : 0.04)
                            .stroke(EntryOnboardingStyle.mint.opacity(0.82), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                            .shadow(color: EntryOnboardingStyle.mint.opacity(0.44), radius: 12, x: 0, y: 0)

                        ForEach(Array(landmarks.enumerated()), id: \.offset) { index, point in
                            Circle()
                                .fill(index == 5 ? EntryOnboardingStyle.cyan : EntryOnboardingStyle.mint)
                                .frame(width: index == 5 ? 10 : 7, height: index == 5 ? 10 : 7)
                                .shadow(color: EntryOnboardingStyle.mint.opacity(0.62), radius: pulse ? 11 : 4, x: 0, y: 0)
                                .position(CGPoint(x: point.x * size.width, y: point.y * size.height))
                                .scaleEffect(pulse ? 1.12 : 0.82)
                                .animation(.spring(response: 0.46, dampingFraction: 0.76).delay(Double(index) * 0.045), value: pulse)
                        }

                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        .clear,
                                        EntryOnboardingStyle.cyan.opacity(0.18),
                                        EntryOnboardingStyle.mint.opacity(0.35),
                                        .clear
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(height: 42)
                            .offset(y: scanSweep ? size.height * 0.38 : -size.height * 0.42)
                            .blur(radius: 0.5)
                    }
                    .padding(.horizontal, 34)
                    .padding(.vertical, 18)
                }

                VStack {
                    HStack {
                        EntryAIStatusPill(title: "In-house model stack", symbol: "bolt.fill")
                        Spacer()
                        EntryAIStatusPill(title: "3D read", symbol: "cube.fill")
                    }

                    Spacer()

                    HStack {
                        EntryAIStatusPill(title: "Angle aware", symbol: "viewfinder")
                        Spacer()
                        EntryAIStatusPill(title: "Real-world data", symbol: "sparkles")
                    }
                }
                .padding(16)
            }
            .frame(height: 300)
            .overlay(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.12),
                                EntryOnboardingStyle.mint.opacity(0.36),
                                EntryOnboardingStyle.purple.opacity(0.24)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: EntryOnboardingStyle.mint.opacity(pulse ? 0.20 : 0.08), radius: pulse ? 30 : 14, x: 0, y: 16)

            HStack(spacing: 10) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(EntryOnboardingStyle.mint)

                Text("Better inputs, better model reads, clearer next steps.")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(Capsule(style: .continuous).fill(EntryOnboardingStyle.mint.opacity(0.12)))
        }
        .onAppear {
            scanSweep = false
            pulse = false
            rotate = false

            withAnimation(.linear(duration: 1.55).repeatForever(autoreverses: false)) {
                scanSweep = true
            }

            withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) {
                pulse = true
            }

            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) {
                rotate = true
            }
        }
    }
}

private struct EntryAISignalTile: View {
    let symbol: String
    let title: String
    let caption: String
    let tint: Color
    let delay: Double

    @State private var appeared = false
    @State private var glow = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 46, height: 46)
                .background(Circle().fill(tint.opacity(0.14)))
                .overlay(Circle().stroke(tint.opacity(0.24), lineWidth: 1))
                .shadow(color: tint.opacity(glow ? 0.40 : 0.10), radius: glow ? 16 : 6, x: 0, y: 0)

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.80)

                Text(caption)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 174, alignment: .topLeading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.white.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(tint.opacity(appeared ? 0.24 : 0.06), lineWidth: 1)
        )
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 16)
        .scaleEffect(appeared ? 1 : 0.96)
        .onAppear {
            appeared = false
            glow = false

            withAnimation(.spring(response: 0.48, dampingFraction: 0.82).delay(delay)) {
                appeared = true
            }

            withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true).delay(delay + 0.2)) {
                glow = true
            }
        }
    }
}

private struct EntryAIStatusPill: View {
    let title: String
    let symbol: String

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .heavy))

            Text(title)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Capsule(style: .continuous).fill(Color.black.opacity(0.34)))
        .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
    }
}

private struct EntryAIFaceMesh: Shape {
    let points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard points.count >= 9 else {
            return path
        }

        func point(_ index: Int) -> CGPoint {
            CGPoint(x: rect.minX + points[index].x * rect.width, y: rect.minY + points[index].y * rect.height)
        }

        path.move(to: point(0))
        path.addLine(to: point(1))
        path.addLine(to: point(3))
        path.addLine(to: point(6))
        path.addLine(to: point(8))
        path.addLine(to: point(7))
        path.addLine(to: point(4))
        path.addLine(to: point(2))
        path.closeSubpath()

        path.move(to: point(1))
        path.addLine(to: point(2))
        path.move(to: point(3))
        path.addLine(to: point(4))
        path.move(to: point(1))
        path.addLine(to: point(5))
        path.addLine(to: point(8))
        path.move(to: point(2))
        path.addLine(to: point(5))
        path.move(to: point(6))
        path.addQuadCurve(to: point(7), control: point(8))

        return path
    }
}

private struct EntryAIGridShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()

        for column in 0...5 {
            let x = rect.width * CGFloat(column) / 5
            path.move(to: CGPoint(x: rect.minX + x, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX + x, y: rect.maxY))
        }

        for row in 0...5 {
            let y = rect.height * CGFloat(row) / 5
            path.move(to: CGPoint(x: rect.minX, y: rect.minY + y))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + y))
        }

        return path
    }
}

#Preview {
    EntryAIAdvantageOnboardingPage()
        .background(Color.black)
}
