//
//  FirstOpenSequenceView.swift
//  AIscend
//
//  The first launch only (streamlined onboarding): a landmark face scan with a
//  glowing jawline → the typed promise → Cendi's glow-up → Welcome + "What do you
//  want to change first?". Later launches keep InitialAppLoader. Same hand-off
//  contract as that loader: it is an overlay, and the first screen is built
//  underneath (onHandOff) long before it fades out.
//

import SwiftUI

enum FirstOpenSequence {
    static let seenKey = "aiscend.firstOpenSequence.seen.v1"
    static let firstChangeKey = "aiscend.firstOpenSequence.firstChange.v1"

    /// Plays once per install, only before any onboarding has started, only in the streamlined
    /// variant. UI tests skip it unless they ask for it with `--uitest-first-open`.
    static func shouldPlay(
        defaults: UserDefaults = .standard,
        hasStartedOnboarding: Bool,
        isStreamlined: Bool,
        arguments: [String] = ProcessInfo.processInfo.arguments
    ) -> Bool {
        if arguments.contains("--uitest-first-open") { return true }
        if arguments.contains(where: { $0.hasPrefix("--uitest") }) { return false }
        return isStreamlined && !hasStartedOnboarding && !defaults.bool(forKey: seenKey)
    }

    static func markSeen(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: seenKey)
    }

    /// The answer to "What do you want to change first?", pre-selected on the goals page.
    static func firstChange(defaults: UserDefaults = .standard) -> AnalysisGoal? {
        defaults.string(forKey: firstChangeKey).flatMap(AnalysisGoal.init(rawValue:))
    }

    static func saveFirstChange(_ goal: AnalysisGoal, defaults: UserDefaults = .standard) {
        defaults.set(goal.rawValue, forKey: firstChangeKey)
    }
}

struct FirstOpenSequenceView: View {
    var isReady: () -> Bool = { true }
    /// False for an account that is already signed in (e.g. a reinstall): no onboarding question.
    var asksFirstChange: () -> Bool = { true }
    var onHandOff: @MainActor () async -> Void = {}
    var onComplete: () -> Void = {}

    enum Stage: Int, CaseIterable {
        case scan, statement, glowUp, welcome

        /// Seconds before the next stage; the welcome waits for an answer.
        var duration: Double? {
            switch self {
            case .scan: 5.6
            case .statement: 5.4
            case .glowUp: CendiGlowUp.duration + 0.5
            case .welcome: nil
            }
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage: Stage = .scan
    @State private var stageStart = Date()
    @State private var handedOff = false
    @State private var isLeaving = false
    @State private var isFinishing = false
    @State private var didComplete = false

    var body: some View {
        ZStack {
            AIscendBackdrop()

            Group {
                switch stage {
                case .scan:
                    FirstOpenFaceScan(start: stageStart)
                case .statement:
                    FirstOpenStatement()
                case .glowUp:
                    FirstOpenGlowUp(start: stageStart)
                case .welcome:
                    FirstOpenWelcome(asksFirstChange: asksFirstChange(), isWaiting: isLeaving && !handedOff, choose: finish)
                }
            }
            .id(stage)
            .transition(.opacity.combined(with: .scale(scale: 0.98)))

            if stage != .welcome, stage != .scan { // no Skip until the face scan has played
                Button("Skip") { show(.welcome) }
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.trailing, 8)
                    .accessibilityHint("Goes straight to the welcome")
            }
        }
        .opacity(isFinishing ? 0 : 1)
        .scaleEffect(isFinishing ? 1.04 : 1)
        .task(id: stage) {
            guard let duration = stage.duration else { return }
            try? await Task.sleep(for: .seconds(reduceMotion ? min(duration, 2.4) : duration))
            guard !Task.isCancelled, let next = Stage(rawValue: stage.rawValue + 1) else { return }
            show(next)
        }
        .task {
            // Build the first real screen underneath once the scan beat is over,
            // so the heavy work never lands on the scan animation.
            try? await Task.sleep(for: .seconds(5.4))
            while !isReady(), !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard !Task.isCancelled else { return }
            await onHandOff()
            guard !Task.isCancelled else { return }
            handedOff = true
            if isLeaving { await leave() }
        }
    }

    private func show(_ next: Stage) {
        withAnimation(.easeInOut(duration: reduceMotion ? 0.25 : 0.55)) {
            stageStart = .now
            stage = next
        }
    }

    private func finish(_ goal: AnalysisGoal?) {
        guard !isLeaving else { return }
        if let goal {
            FirstOpenSequence.saveFirstChange(goal)
        }
        AIscendHaptics.selection()
        isLeaving = true
        if handedOff {
            Task { await leave() }
        }
    }

    @MainActor
    private func leave() async {
        guard !didComplete else { return }
        didComplete = true
        FirstOpenSequence.markSeen()
        withAnimation(.easeIn(duration: 0.4)) { isFinishing = true }
        try? await Task.sleep(for: .milliseconds(420))
        onComplete()
    }
}

// MARK: - 1. Face scan

/// An illustrative face (not the user's): landmarks light up as the beam passes,
/// a mesh joins them, then the jawline traces out from the chin and glows.
private struct FirstOpenFaceScan: View {
    let start: Date

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let sweep = 2.6
    static let jawTrace = (start: 2.8, end: 4.0)

    var body: some View {
        VStack(spacing: 28) {
            TimelineView(.animation(paused: reduceMotion)) { timeline in
                let t = reduceMotion ? 3.0 : timeline.date.timeIntervalSince(start)
                Canvas { context, size in
                    Self.draw(in: &context, size: size, t: t)
                }
            }
            .frame(width: 230, height: 290)
            .accessibilityHidden(true)

            VStack(spacing: 6) {
                Text("FACE SCAN")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .tracking(2.4)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text("How AIscend reads a face")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    private static func draw(in context: inout GraphicsContext, size: CGSize, t: Double) {
        let scale = CGSize(width: size.width, height: size.height)
        func point(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * scale.width, y: p.y * scale.height) }
        let scanY = CGFloat(CendiEase.smooth.apply(min(max(t / sweep, 0), 1))) * 1.08 - 0.04
        let glow = AIscendTheme.Colors.accentGlow

        // Mesh first, under the dots; a line shows once the beam has passed both ends.
        var mesh = Path()
        for (a, b) in FaceLandmarks.edges {
            let pa = FaceLandmarks.points[a], pb = FaceLandmarks.points[b]
            guard max(pa.y, pb.y) < scanY else { continue }
            mesh.move(to: point(pa))
            mesh.addLine(to: point(pb))
        }
        context.stroke(mesh, with: .color(glow.opacity(0.22)), lineWidth: 0.8)

        for p in FaceLandmarks.points where p.y < scanY {
            let fresh = min(max(Double(scanY - p.y) / 0.08, 0), 1)
            let r: CGFloat = 1.6 + CGFloat(1 - fresh) * 2
            let c = point(p)
            context.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                         with: .color(Color.white.opacity(0.55 + 0.4 * (1 - fresh))))
        }

        // The jawline traces outward from the chin, then glows and breathes.
        let trace = min(max((t - jawTrace.start) / (jawTrace.end - jawTrace.start), 0), 1)
        if trace > 0 {
            let eased = CendiEase.smooth.apply(trace)
            var jaw = Path()
            for (index, p) in FaceLandmarks.jaw.enumerated() {
                index == 0 ? jaw.move(to: point(p)) : jaw.addLine(to: point(p))
            }
            let half = CGFloat(eased) / 2
            let traced = jaw.trimmedPath(from: 0.5 - half, to: 0.5 + half)
            let pulse = 0.8 + 0.2 * sin(t * 3)
            var bloom = context
            bloom.addFilter(.blur(radius: 9))
            bloom.stroke(traced, with: .color(glow.opacity(0.9 * pulse)), style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
            context.stroke(traced, with: .linearGradient(
                Gradient(colors: [glow, Color.white, glow]),
                startPoint: point(CGPoint(x: 0.05, y: 0.6)), endPoint: point(CGPoint(x: 0.95, y: 0.6))
            ), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }

        // The beam.
        if t < sweep + 0.2 {
            let y = scanY * scale.height
            let fade = min(1, max(0, (sweep + 0.2 - t) / 0.2))
            context.fill(Path(CGRect(x: 0, y: y - 34, width: scale.width, height: 34)),
                         with: .linearGradient(Gradient(colors: [.clear, glow.opacity(0.22 * fade)]),
                                               startPoint: CGPoint(x: 0, y: y - 34), endPoint: CGPoint(x: 0, y: y)))
            var line = context
            line.addFilter(.blur(radius: 3))
            line.fill(Path(CGRect(x: -8, y: y - 2, width: scale.width + 16, height: 4)), with: .color(glow.opacity(fade)))
            context.fill(Path(CGRect(x: 0, y: y - 0.75, width: scale.width, height: 1.5)), with: .color(Color.white.opacity(fade)))
        }
    }
}

/// A stylised front-on face in a unit box: outline, brows, eyes, nose and mouth, joined by
/// each point's nearest neighbours so it reads as a mesh.
private enum FaceLandmarks {
    static let jaw: [CGPoint] = (0...16).map { i in
        let a = Double.pi * Double(i) / 16
        // A slightly squared chin: the sine is flattened near the bottom.
        return CGPoint(x: 0.5 - 0.42 * cos(a), y: 0.42 + 0.54 * pow(sin(a), 0.75))
    }
    static let forehead: [CGPoint] = (1...7).map { i in
        let a = Double.pi * Double(i) / 8
        return CGPoint(x: 0.5 - 0.42 * cos(a), y: 0.42 - 0.34 * sin(a))
    }
    static let brows: [CGPoint] = [-1.0, 1.0].flatMap { side in
        (0...4).map { i in
            let u = Double(i) / 4
            return CGPoint(x: 0.5 + side * (0.08 + 0.2 * u), y: 0.36 - 0.03 * sin(.pi * u) + 0.01 * u)
        }
    }
    static let eyes: [CGPoint] = [-1.0, 1.0].flatMap { side in
        (0..<6).map { i in
            let a = 2 * Double.pi * Double(i) / 6
            return CGPoint(x: 0.5 + side * 0.17 + 0.075 * cos(a), y: 0.445 + 0.026 * sin(a))
        }
    }
    static let nose: [CGPoint] = [
        CGPoint(x: 0.5, y: 0.46), CGPoint(x: 0.5, y: 0.53), CGPoint(x: 0.5, y: 0.6),
        CGPoint(x: 0.43, y: 0.63), CGPoint(x: 0.465, y: 0.65), CGPoint(x: 0.5, y: 0.655),
        CGPoint(x: 0.535, y: 0.65), CGPoint(x: 0.57, y: 0.63)
    ]
    static let mouth: [CGPoint] = (0..<8).map { i in
        let a = 2 * Double.pi * Double(i) / 8
        return CGPoint(x: 0.5 + 0.11 * cos(a), y: 0.765 + 0.032 * sin(a))
    }
    static let cheeks: [CGPoint] = [
        CGPoint(x: 0.24, y: 0.58), CGPoint(x: 0.76, y: 0.58), CGPoint(x: 0.3, y: 0.7), CGPoint(x: 0.7, y: 0.7),
        CGPoint(x: 0.5, y: 0.2), CGPoint(x: 0.33, y: 0.25), CGPoint(x: 0.67, y: 0.25), CGPoint(x: 0.5, y: 0.88)
    ]

    static let points: [CGPoint] = jaw + forehead + brows + eyes + nose + mouth + cheeks

    /// Each point to its three nearest neighbours, without duplicates.
    static let edges: [(Int, Int)] = {
        var seen = Set<[Int]>()
        var result: [(Int, Int)] = []
        for (i, p) in points.enumerated() {
            let nearest = points.indices
                .filter { $0 != i }
                .sorted { hypot(points[$0].x - p.x, points[$0].y - p.y) < hypot(points[$1].x - p.x, points[$1].y - p.y) }
                .prefix(3)
            for j in nearest where seen.insert([min(i, j), max(i, j)]).inserted {
                result.append((i, j))
            }
        }
        return result
    }()
}

// MARK: - 2. The promise

private struct FirstOpenStatement: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shownLines = 0
    @State private var brandShown = false

    private static let lines = [
        "Your personal aesthetician…",
        "based on what science tells us.",
        "Available 24/7."
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("AIscend.")
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .foregroundStyle(LinearGradient(colors: [Color.white, AIscendTheme.Colors.accentGlow], startPoint: .leading, endPoint: .trailing))
                .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.5), radius: 18)
                .opacity(brandShown ? 1 : 0)
                .offset(y: brandShown ? 0 : 8)

            ForEach(Array(Self.lines.enumerated()), id: \.offset) { index, line in
                ZStack(alignment: .leading) {
                    // Holds the line's height so later lines never jump.
                    Text(line).opacity(0)
                    if index < shownLines {
                        CendiTypewriterText(
                            text: line,
                            font: .system(size: 22, weight: index == 2 ? .bold : .semibold, design: .rounded),
                            color: index == 2 ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textPrimary,
                            talks: false
                        )
                    }
                }
                .font(.system(size: 22, weight: .semibold, design: .rounded))
            }
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("AIscend. Your personal aesthetician, based on what science tells us. Available 24/7.")
        .task {
            withAnimation(.easeOut(duration: 0.5)) { brandShown = true }
            for (index, line) in Self.lines.enumerated() {
                try? await Task.sleep(for: .milliseconds(index == 0 ? 700 : 450))
                guard !Task.isCancelled else { return }
                shownLines = index + 1
                AIscendHaptics.selectionHapticOnly()
                let typing = reduceMotion ? 0 : Double(line.count) / CendiTypewriterText.defaultSpeed
                try? await Task.sleep(for: .seconds(typing))
            }
        }
    }
}

// MARK: - 3. Cendi's glow-up

private struct FirstOpenGlowUp: View {
    let start: Date

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var cue = CendiCue(.glowUp, id: "first-open-glow-up")

    private static let size: CGFloat = 220

    var body: some View {
        VStack(spacing: 34) {
            TimelineView(.animation(paused: reduceMotion || scenePhase != .active)) { timeline in
                let t = reduceMotion ? CendiGlowUp.duration : timeline.date.timeIntervalSince(start)
                ZStack(alignment: .top) {
                    CendiCharacter(size: Self.size, cue: cue, expression: .happiness, look: CendiGlowUp.look(at: t))
                    beam(at: t)
                }
                .frame(width: Self.size, height: Self.size)
            }

            TimelineView(.periodic(from: start, by: 0.25)) { timeline in
                let caption = Self.caption(at: reduceMotion ? CendiGlowUp.duration : timeline.date.timeIntervalSince(start))
                Text(caption)
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.center)
                    .id(caption)
                    // Out first, then in, so two captions never overlap.
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 6)).animation(.easeOut(duration: 0.3).delay(0.18)),
                        removal: .opacity.animation(.easeIn(duration: 0.15))
                    ))
                    .frame(height: 60)
            }
            .padding(.horizontal, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            // A soft tick when the beam lands, a success tap on the cheer.
            try? await Task.sleep(for: .seconds(CendiGlowUp.scanStart))
            guard !Task.isCancelled, !reduceMotion else { return }
            AIscendHaptics.softImpact()
            try? await Task.sleep(for: .seconds(CendiGlowUp.cheerAt - CendiGlowUp.scanStart))
            guard !Task.isCancelled else { return }
            AIscendHaptics.successHapticOnly()
        }
    }

    /// The beam rides at the same depth the acne clears, across the head (6%…94% of the frame).
    @ViewBuilder
    private func beam(at t: Double) -> some View {
        let visible = t > CendiGlowUp.scanStart - 0.15 && t < CendiGlowUp.scanEnd + 0.25
        if visible, !reduceMotion {
            let fade = min(1, (t - CendiGlowUp.scanStart + 0.15) / 0.15, (CendiGlowUp.scanEnd + 0.25 - t) / 0.25)
            let y = Self.size * (0.06 + 0.88 * CendiGlowUp.scanProgress(at: t))
            let glow = AIscendTheme.Colors.accentGlow
            ZStack(alignment: .bottom) {
                LinearGradient(colors: [.clear, glow.opacity(0.25)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 40)
                Capsule().fill(glow).frame(height: 4).blur(radius: 4)
                Capsule().fill(Color.white).frame(height: 1.5)
            }
            .frame(width: Self.size * 1.25, height: 40)
            .offset(y: y - 40)
            .opacity(fade)
            .allowsHitTesting(false)
        }
    }

    private static func caption(at t: Double) -> String {
        switch t {
        case ..<CendiGlowUp.scanStart: "Everyone starts somewhere."
        case ..<CendiGlowUp.jawStart: "Finding what to work on first…"
        case ..<CendiGlowUp.cheerAt: "Clearer skin. A sharper jaw."
        default: "Now let's find yours."
        }
    }
}

// MARK: - 4. Welcome

private struct FirstOpenWelcome: View {
    let asksFirstChange: Bool
    let isWaiting: Bool
    let choose: (AnalysisGoal?) -> Void

    @State private var picked: AnalysisGoal?
    @State private var cue = CendiCue(.wave, then: .happiness)

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        VStack(spacing: 22) {
            CendiCharacter(size: 110, cue: cue, expression: .happiness, look: CendiLook(jawline: 1))
                .padding(.top, 36)

            VStack(spacing: 8) {
                Text("Welcome to AIscend")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                if asksFirstChange {
                    Text("What do you want to change first?")
                        .font(.system(size: 18, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                }
            }
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            if asksFirstChange {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(AnalysisGoal.allCases) { goal in
                        Button {
                            picked = goal
                            choose(goal)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: goal.symbol)
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                    .frame(width: 22)
                                Text(goal.shortTitle)
                                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 14)
                            .frame(minHeight: 56)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(picked == goal ? AIscendTheme.Colors.accentPrimary.opacity(0.45) : Color.white.opacity(0.06))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(picked == goal ? AIscendTheme.Colors.accentGlow : Color.white.opacity(0.1), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(picked != nil)
                        .accessibilityAddTraits(picked == goal ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 22)

                Button("Not sure yet") { choose(nil) }
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .padding(12)
                    .disabled(picked != nil)
            } else {
                Button("Continue") { choose(nil) }
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(Capsule().fill(AIscendTheme.Colors.accentPrimary))
                    .padding(.horizontal, 32)
            }

            if isWaiting {
                SwiftUI.ProgressView()
                    .tint(AIscendTheme.Colors.accentGlow)
                    .accessibilityLabel("Opening AIscend")
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
