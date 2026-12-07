//
//  EntryFaceMeshRatioRead.swift
//  AIscend
//
//  The two beats after the 3D landmark map: a ~2 s Cendi loader that "measures"
//  the three ratios, then Cendi's read. Brief on purpose: the numbers are the
//  hero, tap a ratio to read what it means, how it reads in more masculine vs
//  more feminine faces, and its ideal range with sources. No percentiles: there
//  is no population data for these 3D measurements.
//

import SwiftUI

/// One colour per ratio, shared by the loader chips, the face sketch and the tiles.
private func ratioTint(_ id: String) -> Color {
    switch id {
    case "jaw-cheek": Color(FaceMeshLandmarkMapView.jawColor)
    case "length-width": Color(FaceMeshLandmarkMapView.noseColor)
    default: Color(FaceMeshLandmarkMapView.chinColor)
    }
}

private func ratioShortTitle(_ ratio: FaceMeshRatio) -> String {
    switch ratio.id {
    case "jaw-cheek": "Jaw vs cheeks"
    case "length-width": "Length vs width"
    case "eyes-width": "Eye spacing"
    default: ratio.title
    }
}

// MARK: Cendi's read

struct EntryFaceMeshRatioRead: View {
    let landmarks: FaceMeshLandmarks
    let cheered: Bool
    let onPrimary: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedID: String?
    @State private var appeared = false

    private var ratios: [FaceMeshRatio] { landmarks.ratios }
    private var selected: FaceMeshRatio? { ratios.first(where: { $0.id == selectedID }) ?? ratios.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("WHAT YOUR RATIOS SAY")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(EntryOnboardingStyle.mint)
                Text("My honest read")
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.8)
            }
            .padding(.top, 6)

            HStack(alignment: .bottom, spacing: 0) {
                CendiCharacter(
                    size: 84,
                    cue: cheered
                        ? CendiCue(.celebrate, then: .happiness, id: "mesh-good-job")
                        : CendiCue(.introduce(toward: CGPoint(x: 1, y: 0.35)), then: .reassurance, id: "mesh-explain"),
                    showsHalo: false
                )
                .frame(width: 84, height: 84)
                .accessibilityHidden(true)

                EntryFaceRatioSketch(landmarks: landmarks, highlight: selected?.id, progress: appeared ? 1 : 0)
                    .frame(maxWidth: .infinity)
                    .frame(height: 210)
                    .background(
                        RadialGradient(colors: [EntryOnboardingStyle.purple.opacity(0.3), .clear], center: .center, startRadius: 8, endRadius: 130)
                    )
                    .accessibilityHidden(true)
                Color.clear.frame(width: 40, height: 1)
            }

            VStack(alignment: .leading, spacing: 8) {
                Label("Tap a ratio to read it", systemImage: "hand.tap.fill")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                HStack(alignment: .top, spacing: 10) {
                    ForEach(Array(ratios.enumerated()), id: \.element.id) { index, ratio in
                        tile(ratio, index: index)
                    }
                }
            }

            if let selected { readCard(selected) }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "person.fill.checkmark")
                    .font(.system(size: 12, weight: .bold))
                Text("These 3D ratios have no fair comparison data yet, so I track them against you, not against other people.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(Color.white.opacity(0.45))
            .accessibilityElement(children: .combine)

            if cheered {
                EntryCendiMessageBubble(text: "Good job! Your face is mapped in 3D, and that was the hard part. ⭐ If you’re liking AIscend so far, a quick rating really helps me.")
                    .transition(.scale(scale: 0.7, anchor: .bottomLeading).combined(with: .opacity))
            }

            Button(action: onPrimary) {
                EntryOnboardingPrimaryButtonLabel(title: cheered ? "Continue" : "Got it", isActive: true, progress: 1)
            }
            .buttonStyle(EntryOnboardingTactileButtonStyle())
            .accessibilityIdentifier(cheered ? "face-mesh-continue" : "face-mesh-got-it")
        }
        .padding(.bottom, 8)
        .onAppear {
            withAnimation(reduceMotion ? nil : .smooth(duration: 1.1).delay(0.15)) { appeared = true }
        }
    }

    private func tile(_ ratio: FaceMeshRatio, index: Int) -> some View {
        let isSelected = ratio.id == selected?.id
        let tint = ratioTint(ratio.id)
        return Button {
            EntryOnboardingHaptics.tap()
            withAnimation(.smooth(duration: 0.3)) { selectedID = ratio.id }
        } label: {
            tileLabel(ratio, isSelected: isSelected, tint: tint)
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 14)
        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.75).delay(0.35 + Double(index) * 0.12), value: appeared)
        .accessibilityLabel("\(ratio.title), \(ratio.value)")
        .accessibilityHint("Shows what this ratio means")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func tileLabel(_ ratio: FaceMeshRatio, isSelected: Bool, tint: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let fill: Color = isSelected ? tint.opacity(0.14) : EntryOnboardingStyle.panelStrong
        let stroke: Color = tint.opacity(isSelected ? 0.85 : 0.3)
        return VStack(alignment: .leading, spacing: 6) {
            Text(ratio.value)
                .font(.system(size: 26, weight: .black, design: .rounded))
                .foregroundStyle(tint)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            HStack(alignment: .top, spacing: 4) {
                Text(ratioShortTitle(ratio))
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(isSelected ? Color.white : EntryOnboardingStyle.mutedText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "chevron.down.circle.fill" : "chevron.right.circle")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(isSelected ? tint : EntryOnboardingStyle.mutedText)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 72, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(shape.fill(fill))
        .overlay(shape.stroke(stroke, lineWidth: isSelected ? 1.5 : 1))
        .shadow(color: tint.opacity(isSelected ? 0.35 : 0), radius: 10)
        .contentShape(shape)
    }

    /// The selected ratio: its one-line read, then the full explanation.
    private func readCard(_ ratio: FaceMeshRatio) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Circle().fill(ratioTint(ratio.id)).frame(width: 8, height: 8)
                    Text(ratio.title.uppercased())
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .tracking(1.1)
                        .foregroundStyle(EntryOnboardingStyle.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Text(ratio.value)
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .foregroundStyle(ratioTint(ratio.id))
                        .monospacedDigit()
                        .fixedSize()
                }
                Text(ratio.summary)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
            }
            FaceMeshRatioDetail(ratio: ratio)
        }
        .id(ratio.id)
        .transition(.opacity)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(EntryOnboardingStyle.panelStrong))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(ratioTint(ratio.id).opacity(0.35), lineWidth: 1))
    }
}

/// What a ratio means, how it reads in more masculine vs more feminine faces, and its
/// ideal range with sources. Shared by the map page rows and Cendi's read.
struct FaceMeshRatioDetail: View {
    let ratio: FaceMeshRatio

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            section("info.circle.fill", "What it means", ratio.meaning)
            section("person.2.fill", "More masculine vs more feminine", ratio.dimorphism)
            section("scope", "Ideal range", ratio.ideal)
            VStack(alignment: .leading, spacing: 6) {
                if let source = ratio.source {
                    Label {
                        Text("Sources: \(source)").fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "book.closed.fill")
                    }
                }
                Label {
                    Text("An estimate from Apple’s fitted face template, not an exact measurement of your bones.")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.circle")
                }
            }
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(Color.white.opacity(0.45))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func section(_ symbol: String, _ title: String, _ text: String) -> some View {
        if !text.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                Label(title.uppercased(), systemImage: symbol)
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(0.9)
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                    .fixedSize(horizontal: false, vertical: true)
                Text(text)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.8))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: Face sketch

/// A flat outline drawn through the user's own estimated landmarks (front view),
/// with the measurement lines behind the selected ratio lit up.
private struct EntryFaceRatioSketch: View {
    let landmarks: FaceMeshLandmarks
    let highlight: String?
    let progress: CGFloat

    private struct Line: Identifiable {
        let id: String
        let from: CGPoint
        let to: CGPoint
        let color: Color
        let dashed: Bool
        /// Ratios this line is part of.
        let ratios: Set<String>
    }

    var body: some View {
        GeometryReader { proxy in
            let points = Self.project(landmarks, in: proxy.size)
            ZStack {
                SketchPath(path: Self.outline(points))
                    .fill(LinearGradient(colors: [EntryOnboardingStyle.purple.opacity(0.22), EntryOnboardingStyle.purple.opacity(0.05)], startPoint: .top, endPoint: .bottom))
                    .opacity(Double(progress))
                SketchPath(path: Self.outline(points))
                    .trim(from: 0, to: progress)
                    .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.6), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))

                ForEach(Self.lines(points)) { line in
                    let active = highlight.map { line.ratios.contains($0) } ?? true
                    SketchPath(path: Path { $0.move(to: line.from); $0.addLine(to: line.to) })
                        .trim(from: 0, to: progress)
                        .stroke(line.color, style: StrokeStyle(lineWidth: active ? 2.5 : 1.5, lineCap: .round, dash: line.dashed ? [4, 4] : []))
                        .shadow(color: line.color.opacity(active ? 0.8 : 0), radius: 5)
                        .opacity(active ? 1 : 0.18)
                    ForEach(Array([line.from, line.to].enumerated()), id: \.offset) { _, point in
                        Circle()
                            .fill(line.color)
                            .frame(width: 7, height: 7)
                            .position(point)
                            .opacity((active ? 1 : 0.18) * Double(progress))
                    }
                }
            }
            .animation(.smooth(duration: 0.3), value: highlight)
        }
    }

    private struct Points {
        var top, chin, eyeL, eyeR, cheekL, cheekR, jawL, jawR: CGPoint
    }

    /// Front view of the 3D landmarks (x, -y), fitted into `size` with one uniform scale.
    private static func project(_ l: FaceMeshLandmarks, in size: CGSize) -> Points {
        let raw = [l.foreheadTop, l.chin, l.leftEye, l.rightEye, l.cheekLeft, l.cheekRight, l.jawLeft, l.jawRight]
            .map { CGPoint(x: CGFloat($0.x), y: CGFloat(-$0.y)) }
        let minX = raw.map(\.x).min() ?? 0, maxX = raw.map(\.x).max() ?? 1
        let minY = raw.map(\.y).min() ?? 0, maxY = raw.map(\.y).max() ?? 1
        let scale = min(size.width * 0.8 / max(maxX - minX, 0.001), size.height * 0.86 / max(maxY - minY, 0.001))
        let mid = CGPoint(x: (minX + maxX) / 2, y: (minY + maxY) / 2)
        let p = raw.map { CGPoint(x: size.width / 2 + ($0.x - mid.x) * scale, y: size.height / 2 + ($0.y - mid.y) * scale) }
        return Points(top: p[0], chin: p[1], eyeL: p[2], eyeR: p[3], cheekL: p[4], cheekR: p[5], jawL: p[6], jawR: p[7])
    }

    /// Smooth closed curve (Catmull-Rom) through forehead, cheeks, jaw and chin.
    /// Temple and chin-corner points are interpolated so the outline reads as a face.
    private static func outline(_ p: Points) -> Path {
        func mix(_ a: CGPoint, _ b: CGPoint, x: CGFloat, y: CGFloat) -> CGPoint {
            CGPoint(x: a.x + (b.x - a.x) * x, y: a.y + (b.y - a.y) * y)
        }
        let ring = [
            p.top,
            mix(p.top, p.cheekR, x: 0.82, y: 0.3), p.cheekR, p.jawR, mix(p.chin, p.jawR, x: 0.45, y: 0.2),
            p.chin,
            mix(p.chin, p.jawL, x: 0.45, y: 0.2), p.jawL, p.cheekL, mix(p.top, p.cheekL, x: 0.82, y: 0.3)
        ]
        var path = Path()
        path.move(to: ring[0])
        for i in ring.indices {
            let p0 = ring[(i + ring.count - 1) % ring.count], p1 = ring[i]
            let p2 = ring[(i + 1) % ring.count], p3 = ring[(i + 2) % ring.count]
            path.addCurve(
                to: p2,
                control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6),
                control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            )
        }
        path.closeSubpath()
        return path
    }

    private static func lines(_ p: Points) -> [Line] {
        let cheek = Color(FaceMeshLandmarkMapView.cheekColor)
        return [
            Line(id: "length", from: p.top, to: p.chin, color: ratioTint("length-width"), dashed: true, ratios: ["length-width"]),
            Line(id: "cheek", from: p.cheekL, to: p.cheekR, color: cheek, dashed: false, ratios: ["jaw-cheek", "length-width", "eyes-width"]),
            Line(id: "jaw", from: p.jawL, to: p.jawR, color: ratioTint("jaw-cheek"), dashed: false, ratios: ["jaw-cheek"]),
            Line(id: "eyes", from: p.eyeL, to: p.eyeR, color: ratioTint("eyes-width"), dashed: false, ratios: ["eyes-width"])
        ]
    }
}

private struct SketchPath: Shape {
    let path: Path
    func path(in rect: CGRect) -> Path { path }
}

// MARK: Loader

/// Cendi measuring the three ratios: each value pops out around the ring as it
/// "lands", then a nod and on to the read. About 2 seconds; tap to skip.
struct EntryFaceMeshThinkingView: View {
    let ratios: [FaceMeshRatio]
    let onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0
    @State private var revealed = 0
    @State private var task: Task<Void, Never>?

    private static let lines = [
        "Comparing your jaw to your cheekbones",
        "Checking length against width",
        "Anchoring your eye spacing",
        "Got it"
    ]
    /// Chip positions around the ring, in degrees (0 = right, clockwise).
    private static let angles: [Double] = [-145, -35, 90]

    private var done: Bool { revealed >= min(ratios.count, Self.angles.count) }

    var body: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 0)
            ZStack {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
                    let t = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                    Circle()
                        .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.3), style: StrokeStyle(lineWidth: 1.4, dash: [2, 7]))
                        .frame(width: 236, height: 236)
                        .rotationEffect(.degrees(t * 24))
                }
                Circle()
                    .fill(RadialGradient(colors: [EntryOnboardingStyle.purple.opacity(0.35), .clear], center: .center, startRadius: 4, endRadius: 110))
                    .frame(width: 220, height: 220)
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 7)
                    .frame(width: 192, height: 192)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        AngularGradient(colors: [EntryOnboardingStyle.purpleSoft, EntryOnboardingStyle.mint, EntryOnboardingStyle.purpleSoft], center: .center),
                        style: StrokeStyle(lineWidth: 7, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .shadow(color: EntryOnboardingStyle.mint.opacity(0.45), radius: 10)
                    .frame(width: 192, height: 192)
                CendiCharacter(
                    size: 124,
                    cue: done
                        ? CendiCue(.nodYes, then: .happiness, id: "mesh-thinking-done")
                        : CendiCue(.thinkThenHappy, then: .thoughtfulness, id: "mesh-thinking"),
                    showsHalo: false
                )
                ForEach(Array(ratios.prefix(Self.angles.count).enumerated()), id: \.element.id) { index, ratio in
                    if index < revealed {
                        chip(ratio)
                            .offset(x: cos(Self.angles[index] * .pi / 180) * 122, y: sin(Self.angles[index] * .pi / 180) * 122)
                            .transition(.scale(scale: 0.3).combined(with: .opacity))
                    }
                }
            }
            .frame(width: 280, height: 270)
            .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text("Reading your ratios")
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Text(Self.lines[min(revealed, Self.lines.count - 1)])
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .id(revealed)
                    .transition(.opacity)
            }
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)

            Spacer(minLength: 0)
            Text("Tap to skip")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.35))
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 1.5)) { progress = 1 }
            task = Task { @MainActor in
                for _ in 0..<min(ratios.count, Self.angles.count) {
                    try? await Task.sleep(for: .seconds(reduceMotion ? 0.1 : 0.4))
                    guard !Task.isCancelled else { return }
                    EntryOnboardingHaptics.tap()
                    withAnimation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.62)) { revealed += 1 }
                }
                try? await Task.sleep(for: .seconds(0.7))
                guard !Task.isCancelled else { return }
                finish()
            }
        }
        .onDisappear { task?.cancel() }
    }

    private func chip(_ ratio: FaceMeshRatio) -> some View {
        let tint = ratioTint(ratio.id)
        return HStack(spacing: 4) {
            Image(systemName: "checkmark")
                .font(.system(size: 10, weight: .black))
            Text(ratio.value)
                .font(.system(size: 16, weight: .black, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(Capsule().fill(EntryOnboardingStyle.panelStrong))
        .overlay(Capsule().stroke(tint.opacity(0.7), lineWidth: 1))
        .shadow(color: tint.opacity(0.5), radius: 8)
    }

    private func finish() {
        guard task != nil else { return }
        task?.cancel()
        task = nil
        EntryOnboardingHaptics.stage()
        onFinished()
    }
}
