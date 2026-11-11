//
//  PostSignInFeatureVisuals.swift
//  AIscend
//
//  One small illustration per beat of the post-sign-in feature tour, so each thing
//  Cendi talks about has a picture. Illustrative only: no scores or results are shown
//  as if they were the person's own (bars and plan rows are labelled "Example").
//  Animates once on appear; Reduce Motion shows the finished state.
//

import SwiftUI

enum PostSignInFeatureVisual: Equatable {
    case frontSide
    case areas
    case plan
    case skin
    case compare
    case chat
}

struct PostSignInFeatureVisualView: View {
    let visual: PostSignInFeatureVisual
    var height: CGFloat = 132

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        content
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(EntryOnboardingStyle.panelStrong.opacity(0.85)))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(EntryOnboardingStyle.purpleSoft.opacity(0.22), lineWidth: 1))
            .onAppear {
                guard !shown else { return }
                withAnimation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.85).delay(0.15)) { shown = true }
            }
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var content: some View {
        switch visual {
        case .frontSide: frontSide
        case .areas: areas
        case .plan: plan
        case .skin: skin
        case .compare: compare
        case .chat: chat
        }
    }

    // MARK: Front + side

    private var frontSide: some View {
        HStack(spacing: 14) {
            photoFrame(title: "Front", delay: 0) {
                Image(systemName: "faceid")
                    .font(.system(size: 38, weight: .regular))
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)
            }
            Image(systemName: "plus")
                .font(.system(size: 14, weight: .black))
                .foregroundStyle(Color.white.opacity(0.4))
            photoFrame(title: "Side", delay: 0.12) {
                PostSignInSideProfileShape()
                    .stroke(EntryOnboardingStyle.cyan, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                    .frame(width: 40, height: 50)
            }
        }
    }

    private func photoFrame<Icon: View>(title: String, delay: Double, @ViewBuilder icon: () -> Icon) -> some View {
        VStack(spacing: 7) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white.opacity(0.05))
                PostSignInScanCorners()
                    .stroke(EntryOnboardingStyle.mint.opacity(0.8), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .padding(8)
                icon()
            }
            .frame(width: 84, height: 96)
            .scaleEffect(shown ? 1 : 0.85)
            .opacity(shown ? 1 : 0)
            .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.75).delay(0.15 + delay), value: shown)

            Text(title)
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.7))
        }
    }

    // MARK: Scores by area

    private static let areaRows: [(String, Double, Color)] = [
        ("Jaw", 0.62, EntryOnboardingStyle.purpleSoft),
        ("Eyes", 0.84, EntryOnboardingStyle.cyan),
        ("Skin", 0.55, EntryOnboardingStyle.mint),
        ("Side profile", 0.7, Color(hex: "F5B84A")),
        ("Harmony", 0.76, Color(hex: "FF8FC7"))
    ]

    private var areas: some View {
        VStack(alignment: .leading, spacing: 7) {
            exampleTag
            ForEach(Array(Self.areaRows.enumerated()), id: \.offset) { index, row in
                HStack(spacing: 10) {
                    Text(row.0)
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 84, alignment: .leading)
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.08))
                            Capsule()
                                .fill(LinearGradient(colors: [row.2.opacity(0.5), row.2], startPoint: .leading, endPoint: .trailing))
                                .frame(width: geometry.size.width * (shown ? row.1 : 0.04))
                                .animation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.85).delay(0.2 + 0.08 * Double(index)), value: shown)
                        }
                    }
                    .frame(height: 8)
                }
            }
        }
    }

    // MARK: Daily plan

    private var plan: some View {
        VStack(alignment: .leading, spacing: 8) {
            exampleTag
            planRow("sun.max.fill", "Morning skin step", "4 min", done: true, index: 0)
            planRow("mouth.fill", "Tongue posture check", "1 min", done: false, index: 1)
            planRow("moon.stars.fill", "Evening wind-down", "5 min", done: false, index: 2)
        }
    }

    private func planRow(_ symbol: String, _ title: String, _ time: String, done: Bool, index: Int) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(done ? EntryOnboardingStyle.mint : Color.white.opacity(0.08))
                Image(systemName: done ? "checkmark" : symbol)
                    .font(.system(size: 10, weight: .black))
                    .foregroundStyle(done ? Color(hex: "100822") : EntryOnboardingStyle.purpleSoft)
            }
            .frame(width: 24, height: 24)
            Text(title)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(done ? 0.6 : 1))
                .strikethrough(done, color: .white.opacity(0.4))
            Spacer(minLength: 0)
            Text(time)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.5))
        }
        .opacity(shown ? 1 : 0)
        .offset(x: shown || reduceMotion ? 0 : 18)
        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.85).delay(0.15 + 0.1 * Double(index)), value: shown)
    }

    // MARK: Skin Labs

    private var skin: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.08), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: shown ? 0.68 : 0)
                    .stroke(EntryOnboardingStyle.mint, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Image(systemName: "drop.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(EntryOnboardingStyle.cyan)
                    Text("0:40")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 86, height: 86)

            VStack(alignment: .leading, spacing: 8) {
                skinStep("1", "Skin read from a photo", isActive: false)
                skinStep("2", "Cleanse", isActive: false)
                skinStep("3", "Treat · timed for you", isActive: true)
                skinStep("4", "Moisturise", isActive: false)
            }
        }
    }

    private func skinStep(_ number: String, _ title: String, isActive: Bool) -> some View {
        HStack(spacing: 8) {
            Text(number)
                .font(.system(size: 10, weight: .black, design: .rounded))
                .foregroundStyle(isActive ? Color(hex: "100822") : .white.opacity(0.7))
                .frame(width: 18, height: 18)
                .background(Circle().fill(isActive ? EntryOnboardingStyle.mint : Color.white.opacity(0.1)))
            Text(title)
                .font(.system(size: 12, weight: isActive ? .heavy : .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(isActive ? 1 : 0.62))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    // MARK: Rescan to compare

    private var compare: some View {
        HStack(spacing: 10) {
            scanCard(title: "First scan", tint: Color.white.opacity(0.55), offset: 0)
            VStack(spacing: 4) {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 16, weight: .black))
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                Text("Side by side")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .fixedSize()
            }
            scanCard(title: "Rescan", tint: EntryOnboardingStyle.mint, offset: 0.15)
        }
    }

    private func scanCard(title: String, tint: Color, offset: Double) -> some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.05))
                Image(systemName: "person.crop.square")
                    .font(.system(size: 30, weight: .regular))
                    .foregroundStyle(tint)
            }
            .frame(height: 66)
            HStack(spacing: 3) {
                ForEach(0..<5, id: \.self) { bar in
                    Capsule()
                        .fill(tint.opacity(0.75))
                        .frame(width: 6, height: shown ? CGFloat(8 + ((bar * 7 + Int(offset * 40)) % 14)) : 4)
                }
            }
            .frame(height: 24, alignment: .bottom)
            .animation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.8).delay(0.2 + offset), value: shown)
            Text(title)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Chat

    private var chat: some View {
        VStack(spacing: 8) {
            bubble("How do I fit this into a busy day?", fromCendi: false, index: 0)
            bubble("Do the two-minute steps before work and save the rest for the evening. I’ll move them for you.", fromCendi: true, index: 1)
        }
    }

    private func bubble(_ text: String, fromCendi: Bool, index: Int) -> some View {
        Text(text)
            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(fromCendi ? EntryOnboardingStyle.purple.opacity(0.32) : Color.white.opacity(0.1))
            )
            .frame(maxWidth: 260, alignment: fromCendi ? .leading : .trailing)
            .frame(maxWidth: .infinity, alignment: fromCendi ? .leading : .trailing)
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 10)
            .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.85).delay(0.15 + 0.35 * Double(index)), value: shown)
    }

    private var exampleTag: some View {
        Text("EXAMPLE")
            .font(.system(size: 9, weight: .black, design: .rounded))
            .tracking(1.2)
            .foregroundStyle(Color.white.opacity(0.4))
    }
}

/// Viewfinder corners for the photo frames.
private struct PostSignInScanCorners: Shape {
    func path(in rect: CGRect) -> Path {
        let arm = min(rect.width, rect.height) * 0.22
        var path = Path()
        for (corner, dx, dy) in [(CGPoint(x: rect.minX, y: rect.minY), 1.0, 1.0),
                                  (CGPoint(x: rect.maxX, y: rect.minY), -1.0, 1.0),
                                  (CGPoint(x: rect.minX, y: rect.maxY), 1.0, -1.0),
                                  (CGPoint(x: rect.maxX, y: rect.maxY), -1.0, -1.0)] {
            path.move(to: CGPoint(x: corner.x, y: corner.y + dy * arm))
            path.addLine(to: corner)
            path.addLine(to: CGPoint(x: corner.x + dx * arm, y: corner.y))
        }
        return path
    }
}

/// A simple face profile looking right: forehead, brow, nose, lips, chin, jaw.
private struct PostSignInSideProfileShape: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        path.move(to: p(0.15, 0.0))
        path.addQuadCurve(to: p(0.62, 0.30), control: p(0.6, 0.02))
        path.addQuadCurve(to: p(0.9, 0.52), control: p(0.7, 0.42))
        path.addQuadCurve(to: p(0.66, 0.6), control: p(0.86, 0.6))
        path.addQuadCurve(to: p(0.74, 0.7), control: p(0.76, 0.64))
        path.addQuadCurve(to: p(0.66, 0.78), control: p(0.72, 0.76))
        path.addQuadCurve(to: p(0.6, 0.94), control: p(0.7, 0.9))
        path.addQuadCurve(to: p(0.12, 0.86), control: p(0.3, 1.0))
        return path
    }
}

#Preview {
    ScrollView {
        VStack(spacing: 14) {
            ForEach([PostSignInFeatureVisual.frontSide, .areas, .plan, .skin, .compare, .chat], id: \.self) { visual in
                PostSignInFeatureVisualView(visual: visual)
            }
        }
        .padding()
    }
    .background(EntryOnboardingBackdrop())
}
