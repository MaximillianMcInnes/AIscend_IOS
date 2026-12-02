//
//  EntryMomentOnboardingPages.swift
//  AIscend
//
//  Short "moment" pages that break up the questions: the copy types itself out
//  with haptic ticks, then supporting rows slide in one by one.
//

import SwiftUI

// MARK: - Pages

/// Shown right before the first photo upload to celebrate that the user started.
struct EntryFirstStepsOnboardingPage: View {
    let name: String
    /// Bumped by the flow to show the whole page at once.
    var skipRequest = 0
    /// Called once the copy has typed out and every row has landed.
    var onFinished: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var typingFinished = false
    @State private var revealedSteps = 0
    @State private var revealTask: Task<Void, Never>?
    @State private var celebrates = false

    private let steps: [(title: String, isDone: Bool)] = [
        ("Goals", true),
        ("Focus", true),
        ("Pace", true),
        ("Scan", false)
    ]

    private var lines: [EntryMomentLine] {
        let cleanName = EntryOnboardingNameValidator.normalized(name)
        return [
            EntryMomentLine(
                text: cleanName.isEmpty ? "Congratulations." : "Congratulations,\n\(cleanName).",
                highlights: cleanName.isEmpty ? [] : [cleanName],
                role: .headline
            ),
            EntryMomentLine(
                text: "You just took your first step towards a better you, and a better life.",
                highlights: ["first step", "a better you", "a better life"]
            ),
            EntryMomentLine(
                text: "Most people only think about it. You started.",
                highlights: ["You started."]
            )
        ]
    }

    var body: some View {
        EntryMomentPageLayout(revealStep: revealedSteps, centersContent: true) {
            VStack(spacing: 26) {
                ZStack {
                    EntryMomentConfetti(isActive: celebrates && !reduceMotion)
                        .frame(width: 320, height: 220)
                        .allowsHitTesting(false)

                    // Thinks along with the lines, then a restrained celebration when they land.
                    CendiCharacter(
                        size: 150,
                        cue: typingFinished ? CendiCue(.celebrate, id: "first-step-done") : CendiCue(.acknowledge, then: .happiness, id: "first-step")
                    )
                }
                .frame(height: 170)

                dayOneChip
                    .momentReveal(typingFinished, reduceMotion: reduceMotion)

                EntryMomentTypedScript(lines: lines, alignment: .center, skipRequest: skipRequest) {
                    guard revealedSteps < steps.count else { return }
                    typingFinished = true
                    celebrates = true
                    EntryOnboardingHaptics.success()
                    revealTask = EntryMomentReveal.run(
                        count: steps.count,
                        reduceMotion: reduceMotion
                    ) { count in
                        revealedSteps = count
                        EntryOnboardingHaptics.stage()
                        if count == steps.count {
                            onFinished()
                        }
                    }
                }

                stepStrip
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("entry-onboarding-first-steps")
        .onDisappear { revealTask?.cancel() }
        .onChange(of: skipRequest) { _, _ in finishNow() }
    }

    private func finishNow() {
        guard revealedSteps < steps.count else { return }
        revealTask?.cancel()
        withAnimation(EntryMomentReveal.animation) {
            typingFinished = true
            celebrates = true
            revealedSteps = steps.count
        }
        EntryOnboardingHaptics.success()
        onFinished()
    }

    private var dayOneChip: some View {
        HStack(spacing: 8) {
            Image(systemName: "flame.fill")
                .foregroundStyle(EntryOnboardingStyle.primaryGradient)
            Text("Day 1 · \(Date.now.formatted(.dateTime.day().month(.abbreviated)))")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Text("Journey started")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Capsule().fill(EntryOnboardingStyle.purple.opacity(0.18)))
        .overlay(Capsule().stroke(EntryOnboardingStyle.purpleSoft.opacity(0.4), lineWidth: 1))
        .shadow(color: EntryOnboardingStyle.purpleSoft.opacity(0.35), radius: 14)
    }

    private var stepStrip: some View {
        HStack(spacing: 6) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                let isRevealed = index < revealedSteps

                if index > 0 {
                    Capsule()
                        .fill(isRevealed ? EntryOnboardingStyle.purpleSoft.opacity(0.8) : Color.white.opacity(0.12))
                        .frame(height: 2)
                        .frame(maxWidth: 28)
                        .padding(.bottom, 20)
                }

                VStack(spacing: 7) {
                    EntryMomentCheckMark(isDone: step.isDone && isRevealed, isPending: !step.isDone && isRevealed)
                        .scaleEffect(isRevealed || reduceMotion ? 1 : 0.6)

                    Text(step.title)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(isRevealed ? 0.86 : 0.4))
                        .lineLimit(1)
                        .fixedSize()
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(EntryOnboardingStyle.panel))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(EntryOnboardingStyle.purpleSoft.opacity(0.22), lineWidth: 1))
        .shadow(color: EntryOnboardingStyle.purple.opacity(0.25), radius: 18, y: 8)
        .momentReveal(revealedSteps > 0, reduceMotion: reduceMotion)
        .id(EntryMomentReveal.scrollID(1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Goals, focus and pace done. Next: your face scan.")
    }
}

/// Follows the selection pages: why the way your face reads matters.
struct EntryHaloEffectOnboardingPage: View {
    /// Bumped by the flow to show the whole page at once.
    var skipRequest = 0
    /// Called once every stat and the closing line have landed.
    var onFinished: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealedCards = 0
    @State private var revealTask: Task<Void, Never>?

    private let stats: [(value: String, detail: String)] = [
        ("0.1s", "All a stranger needs to judge your face."),
        ("~70%", "Of U.S. Senate races went to the more competent-looking face."),
        ("7–9%", "Lower pay for below-average looks, across all kinds of jobs."),
        ("919", "Studies agree: better-looking people are judged and treated more favourably."),
        ("1 night", "Of poor sleep makes your face look less healthy and less attractive."),
        ("6 weeks", "Of eating ~3 extra portions of fruit and veg gives visibly healthier skin.")
    ]

    private let lines: [EntryMomentLine] = [
        EntryMomentLine(text: "The halo effect is real.", highlights: ["halo effect"], role: .headline),
        EntryMomentLine(
            text: "People read your face first, then decide the rest. Look your best and you’re seen as more trustworthy, capable and likeable.",
            highlights: ["read your face first", "trustworthy, capable and likeable"]
        )
    ]

    var body: some View {
        EntryMomentPageLayout(revealStep: revealedCards) {
            EntryMomentTypedScript(lines: lines, skipRequest: skipRequest, whiteBody: true) {
                guard revealedCards <= stats.count else { return }
                revealTask = EntryMomentReveal.run(
                    count: stats.count + 1,
                    reduceMotion: reduceMotion,
                    interval: .milliseconds(900)
                ) { count in
                    revealedCards = count
                    if count <= stats.count {
                        EntryOnboardingHaptics.advance()
                    } else {
                        EntryOnboardingHaptics.success()
                        onFinished()
                    }
                }
            }

            VStack(spacing: 10) {
                ForEach(Array(stats.enumerated()), id: \.offset) { index, stat in
                    EntryMomentStatCard(value: stat.value, detail: stat.detail)
                        .momentReveal(index < revealedCards, reduceMotion: reduceMotion)
                        .id(EntryMomentReveal.scrollID(index + 1))
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text(closingText)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Willis & Todorov (2006) · Todorov et al. (2005) · Hamermesh & Biddle (1994) · Langlois et al. (2000) · Axelsson et al. (2010) · Whitehead et al. (2012)")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.36))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .momentReveal(revealedCards > stats.count, reduceMotion: reduceMotion)
            .id(EntryMomentReveal.scrollID(stats.count + 1))
        }
        .accessibilityIdentifier("entry-onboarding-halo-effect")
        .onDisappear { revealTask?.cancel() }
        .onChange(of: skipRequest) { _, _ in finishNow() }
    }

    private func finishNow() {
        guard revealedCards <= stats.count else { return }
        revealTask?.cancel()
        withAnimation(EntryMomentReveal.animation) {
            revealedCards = stats.count + 1
        }
        EntryOnboardingHaptics.success()
        onFinished()
    }

    private var closingText: AttributedString {
        var text = AttributedString("The upside: skin, grooming, sleep, posture and definition are all trainable.")
        text.foregroundColor = .white
        if let range = text.range(of: "all trainable.") {
            text[range].foregroundColor = EntryOnboardingStyle.purpleSoft
            text[range].inlinePresentationIntent = .stronglyEmphasized
        }
        return text
    }
}

/// Closes the routine questions before the plan is built.
struct EntryEverythingNeededOnboardingPage: View {
    let name: String
    let outcomes: Set<EntryOutcomeGoal>
    let goals: [AnalysisGoal]
    let dedicationMinutes: Double
    let lifestyle: RoutineLifestyleProfile
    /// Bumped by the flow to show the whole page at once.
    var skipRequest = 0
    var onFinished: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var typingFinished = false
    @State private var revealedRows = 0
    @State private var revealTask: Task<Void, Never>?

    private var lines: [EntryMomentLine] {
        let cleanName = EntryOnboardingNameValidator.normalized(name)
        return [
            EntryMomentLine(text: "We have everything we need.", highlights: ["everything"], role: .headline),
            EntryMomentLine(text: "Your goals, your focus, your pace, your day.", highlights: ["goals", "focus", "pace", "day"]),
            EntryMomentLine(
                text: cleanName.isEmpty ? "Now let’s build a better you." : "Now let’s build a better you, \(cleanName).",
                highlights: ["a better you"]
            )
        ]
    }

    private var rows: [(symbol: String, title: String, detail: String)] {
        let outcomeLabel = outcomes.ordered.prefix(2).map(\.shortTitle).joined(separator: " + ")
        let focusLabel = goals.prefix(3).map(\.shortTitle).joined(separator: " + ")
        let minutes = Int(dedicationMinutes.rounded())
        return [
            ("scope", "Goals", outcomeLabel.isEmpty ? "Personal growth" : outcomeLabel),
            ("sparkles", "Focus areas", focusLabel.isEmpty ? "Overall look" : focusLabel),
            ("timer", "Daily pace", minutes >= 60 ? "60+ min a day" : "\(minutes) min a day"),
            ("sun.horizon.fill", "Your day", "\(lifestyle.wakeLabel) wake · \(lifestyle.bedLabel) wind-down")
        ]
    }

    var body: some View {
        EntryMomentPageLayout(revealStep: revealedRows) {
            CendiCharacter(
                size: 96,
                cue: typingFinished ? CendiCue(.acknowledge, then: .happiness, id: "plan-ready") : CendiCue(.settle(.thoughtfulness), id: "plan-thinking")
            )
            .frame(maxWidth: .infinity, alignment: .leading)

            EntryMomentTypedScript(lines: lines, skipRequest: skipRequest) {
                guard revealedRows < rows.count else { return }
                typingFinished = true
                revealTask = EntryMomentReveal.run(count: rows.count, reduceMotion: reduceMotion) { count in
                    revealedRows = count
                    if count == rows.count {
                        EntryOnboardingHaptics.success()
                        onFinished()
                    } else {
                        EntryOnboardingHaptics.stage()
                    }
                }
            }

            VStack(spacing: 10) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    EntryMomentCheckRow(symbol: row.symbol, title: row.title, detail: row.detail)
                        .momentReveal(index < revealedRows, reduceMotion: reduceMotion)
                        .id(EntryMomentReveal.scrollID(index + 1))
                }
            }
        }
        .accessibilityIdentifier("entry-onboarding-everything-needed")
        .onDisappear { revealTask?.cancel() }
        .onChange(of: skipRequest) { _, _ in finishNow() }
    }

    private func finishNow() {
        guard revealedRows < rows.count else { return }
        revealTask?.cancel()
        withAnimation(EntryMomentReveal.animation) {
            typingFinished = true
            revealedRows = rows.count
        }
        EntryOnboardingHaptics.success()
        onFinished()
    }
}

// MARK: - Ambient backdrop

extension EntryOnboardingPage {
    /// Moment pages get a stronger purple wash over the standard backdrop.
    var showsMomentGlow: Bool {
        switch self {
        case .firstSteps, .haloEffect, .everythingNeeded:
            true
        default:
            false
        }
    }
}

struct EntryMomentAmbientGlow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drifts = false

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size

            ZStack {
                Ellipse()
                    .fill(EntryOnboardingStyle.purpleDeep.opacity(0.42))
                    .frame(width: size.width * 1.2, height: size.height * 0.46)
                    .blur(radius: 90)
                    .offset(x: drifts ? 30 : -24, y: -size.height * 0.14)

                Ellipse()
                    .fill(EntryOnboardingStyle.purple.opacity(0.22))
                    .frame(width: size.width * 0.9, height: size.height * 0.3)
                    .blur(radius: 80)
                    .offset(x: size.width * 0.26, y: size.height * 0.16 + (drifts ? -20 : 16))
            }
            .frame(width: size.width, height: size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 6).repeatForever(autoreverses: true)) {
                drifts = true
            }
        }
    }
}

// MARK: - Typed script

struct EntryMomentLine {
    enum Role {
        case headline
        case body
    }

    let text: String
    var highlights: [String] = []
    var role: Role = .body
}

/// Types each line out in order with haptic ticks. The full text is laid out up
/// front with the untyped tail made clear, so nothing reflows while it types.
struct EntryMomentTypedScript: View {
    let lines: [EntryMomentLine]
    var alignment: HorizontalAlignment = .leading
    /// Bumped to show every line in full straight away. The page that owns the
    /// script finishes its own reveals, so `onFinished` is not called for a skip.
    var skipRequest = 0
    /// Multiplies every typing delay: below 1 types faster.
    var pace: Double = 1
    /// White body text with bold brand-purple highlights (the halo page), instead of muted text with white highlights.
    var whiteBody = false
    var onFinished: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visibleCounts: [Int] = []
    @State private var typingTask: Task<Void, Never>?

    private var textAlignment: TextAlignment {
        alignment == .center ? .center : .leading
    }

    var body: some View {
        VStack(alignment: alignment, spacing: 14) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                Text(attributed(line, visible: index < visibleCounts.count ? visibleCounts[index] : 0))
                    .font(
                        line.role == .headline
                            ? .system(size: 34, weight: .black, design: .rounded)
                            : .system(size: 18, weight: .semibold, design: .rounded)
                    )
                    .lineSpacing(line.role == .headline ? 2 : 4)
                    .multilineTextAlignment(textAlignment)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lines.map { $0.text.replacingOccurrences(of: "\n", with: " ") }.joined(separator: " "))
        .onAppear(perform: startTyping)
        .onDisappear {
            typingTask?.cancel()
            typingTask = nil
        }
        .onChange(of: skipRequest) { _, _ in
            typingTask?.cancel()
            typingTask = nil
            visibleCounts = lines.map(\.text.count)
        }
    }

    private func attributed(_ line: EntryMomentLine, visible: Int) -> AttributedString {
        let isHeadline = line.role == .headline
        var text = AttributedString(line.text)
        text.foregroundColor = isHeadline || whiteBody ? .white : EntryOnboardingStyle.mutedText

        for highlight in line.highlights {
            if let range = text.range(of: highlight) {
                text[range].foregroundColor = isHeadline || whiteBody ? EntryOnboardingStyle.purpleSoft : .white
                if whiteBody { text[range].inlinePresentationIntent = .stronglyEmphasized }
            }
        }

        let clamped = min(max(visible, 0), text.characters.count)
        let hiddenStart = text.characters.index(text.startIndex, offsetBy: clamped)
        if hiddenStart < text.endIndex {
            text[hiddenStart..<text.endIndex].foregroundColor = .clear
        }
        return text
    }

    private func startTyping() {
        typingTask?.cancel()

        guard !reduceMotion else {
            visibleCounts = lines.map(\.text.count)
            onFinished()
            return
        }

        visibleCounts = Array(repeating: 0, count: lines.count)
        typingTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120 * pace))

            for (lineIndex, line) in lines.enumerated() {
                let isHeadline = line.role == .headline
                let characters = Array(line.text)

                for index in characters.indices {
                    guard !Task.isCancelled else { return }
                    visibleCounts[lineIndex] = index + 1

                    let character = characters[index]
                    if !character.isWhitespace && index.isMultiple(of: isHeadline ? 2 : 3) {
                        if isHeadline {
                            EntryOnboardingHaptics.typewriterStrongTick()
                        } else {
                            EntryOnboardingHaptics.typewriterTick()
                        }
                    }

                    // Between the 28 Nov speed-up and the original: 30 Nov walkthrough read too fast.
                    let pauses = ".,!?"
                    let delay = pauses.contains(character)
                        ? (isHeadline ? 110 : 80)
                        : (isHeadline ? 30 : 16)
                    try? await Task.sleep(for: .milliseconds(Double(delay) * pace))
                }

                guard !Task.isCancelled else { return }
                try? await Task.sleep(for: .milliseconds(140 * pace))
            }

            guard !Task.isCancelled else { return }
            onFinished()
        }
    }
}

// MARK: - Building blocks

private enum EntryMomentReveal {
    /// Shared by each row's entrance and the page's follow-scroll, so they move together.
    static let animation = Animation.easeInOut(duration: 0.7)

    /// Tags the row that lands on reveal step `step`, so the page can follow it.
    static func scrollID(_ step: Int) -> String {
        "moment-reveal-\(step)"
    }

    /// Calls `step` with 1...count, spaced out so each row lands with its own haptic.
    @MainActor
    static func run(
        count: Int,
        reduceMotion: Bool,
        interval: Duration = .milliseconds(550),
        step: @escaping @MainActor (Int) -> Void
    ) -> Task<Void, Never> {
        Task { @MainActor in
            guard !reduceMotion else {
                step(count)
                return
            }

            for index in 1...max(count, 1) {
                guard !Task.isCancelled else { return }
                withAnimation(animation) {
                    step(index)
                }
                try? await Task.sleep(for: interval)
            }
        }
    }
}

private struct EntryMomentPageLayout<Content: View>: View {
    /// Bumped as rows reveal so the page follows them past the fold. Each row is
    /// tagged with `EntryMomentReveal.scrollID(step)`.
    let revealStep: Int
    var centersContent = false
    @ViewBuilder let content: Content

    init(revealStep: Int, centersContent: Bool = false, @ViewBuilder content: () -> Content) {
        self.revealStep = revealStep
        self.centersContent = centersContent
        self.content = content()
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 24) {
                        content
                    }
                    .frame(maxWidth: 560, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.horizontal, 24)
                    .padding(.top, 18)
                    .padding(.bottom, 24)
                    .frame(
                        minHeight: centersContent ? geometry.size.height : nil,
                        alignment: centersContent ? .center : .top
                    )
                }
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: revealStep) { _, step in
                    guard step > 0 else { return }
                    // Follow the row that just landed. Scrolling to the page bottom
                    // jumped past every hidden row on the very first reveal; this only
                    // moves once a new row is actually below the fold.
                    withAnimation(EntryMomentReveal.animation) {
                        proxy.scrollTo(EntryMomentReveal.scrollID(step), anchor: .bottom)
                    }
                }
            }
        }
    }
}

/// Purple orb in the app's button gradient; swaps its symbol and bursts when the
/// typed copy finishes.
private struct EntryMomentOrb: View {
    let startSymbol: String
    let finishedSymbol: String
    let isComplete: Bool
    var size: CGFloat = 104

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulses = false

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [EntryOnboardingStyle.purple.opacity(isComplete ? 0.45 : 0.26), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: size
                    )
                )
                .frame(width: size * 2, height: size * 2)

            ForEach(0..<2, id: \.self) { ring in
                Circle()
                    .stroke(EntryOnboardingStyle.purpleSoft.opacity(pulses ? 0 : 0.45), lineWidth: 2)
                    .frame(width: size, height: size)
                    .scaleEffect(pulses ? 1.7 : 1)
                    .animation(
                        reduceMotion ? nil : .easeOut(duration: 2.2).repeatForever(autoreverses: false).delay(Double(ring) * 1.1),
                        value: pulses
                    )
            }

            PremiumParticleBurst(isActive: isComplete && !reduceMotion, color: EntryOnboardingStyle.purpleSoft)
                .scaleEffect(size / 104)

            Circle()
                .fill(EntryOnboardingStyle.primaryGradient)
                .frame(width: size, height: size)
                .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 1))
                .shadow(color: EntryOnboardingStyle.purpleSoft.opacity(0.55), radius: 26)
                .scaleEffect(isComplete && !reduceMotion ? 1.06 : 1)

            Image(systemName: isComplete ? finishedSymbol : startSymbol)
                .font(.system(size: size * 0.4, weight: .black))
                .foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace))
        }
        .frame(width: size * 1.3, height: size * 1.3)
        .animation(.spring(response: 0.45, dampingFraction: 0.6), value: isComplete)
        .accessibilityHidden(true)
        .onAppear { pulses = true }
    }
}

private struct EntryMomentCheckMark: View {
    let isDone: Bool
    var isPending = false

    var body: some View {
        ZStack {
            if isDone {
                Circle()
                    .fill(EntryOnboardingStyle.primaryGradient)
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .black))
                    .foregroundStyle(.white)
            } else if isPending {
                Circle()
                    .stroke(EntryOnboardingStyle.purpleSoft, style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
            } else {
                Circle()
                    .fill(Color.white.opacity(0.10))
            }
        }
        .frame(width: 28, height: 28)
    }
}

private struct EntryMomentCheckRow: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                .frame(width: 38, height: 38)
                .background(Circle().fill(EntryOnboardingStyle.purple.opacity(0.18)))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)

                Text(detail)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Spacer(minLength: 0)

            EntryMomentCheckMark(isDone: true)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(EntryOnboardingStyle.panel))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(detail), done")
    }
}

private struct EntryMomentStatCard: View {
    let value: String
    let detail: String

    var body: some View {
        HStack(spacing: 18) {
            Text(value)
                .font(.system(size: 28, weight: .black, design: .rounded))
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: 96, alignment: .leading)

            Rectangle()
                .fill(Color.white.opacity(0.12))
                .frame(width: 1, height: 40)

            Text(detail)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.86))
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(EntryOnboardingStyle.panel))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

/// A single burst of confetti from the centre, used when a moment completes.
private struct EntryMomentConfetti: View {
    let isActive: Bool

    var body: some View {
        GeometryReader { proxy in
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
            ForEach(0..<26, id: \.self) { index in
                let angle = Double(index) / 26 * 2 * .pi + Double(index % 3) * 0.2
                let distance = CGFloat(110 + (index * 37) % 60)
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(color(index))
                    .frame(width: index.isMultiple(of: 2) ? 6 : 4, height: index.isMultiple(of: 3) ? 12 : 8)
                    .rotationEffect(.degrees(isActive ? Double(index * 53) : 0))
                    .position(
                        x: center.x + (isActive ? CGFloat(cos(angle)) * distance : 0),
                        y: center.y + (isActive ? CGFloat(sin(angle)) * distance * 0.7 + 30 : 0)
                    )
                    .opacity(isActive ? 0 : 1)
                    .animation(.easeOut(duration: 1.3 + Double(index % 5) * 0.08), value: isActive)
            }
            .opacity(isActive ? 1 : 0)
        }
        .accessibilityHidden(true)
    }

    private func color(_ index: Int) -> Color {
        switch index % 4 {
        case 0: EntryOnboardingStyle.purpleSoft
        case 1: EntryOnboardingStyle.cyan
        case 2: EntryOnboardingStyle.mint
        default: .white
        }
    }
}

private extension View {
    /// Rows slide in from the trailing edge, one after another.
    func momentReveal(_ isVisible: Bool, reduceMotion: Bool) -> some View {
        self
            .opacity(isVisible ? 1 : 0)
            .offset(y: isVisible || reduceMotion ? 0 : 24)
    }
}

#Preview("First steps") {
    ZStack {
        EntryOnboardingBackdrop()
        EntryMomentAmbientGlow()
        EntryFirstStepsOnboardingPage(name: "Alex")
    }
    .preferredColorScheme(.dark)
}

#Preview("Halo effect") {
    ZStack {
        EntryOnboardingBackdrop()
        EntryMomentAmbientGlow()
        EntryHaloEffectOnboardingPage()
    }
    .preferredColorScheme(.dark)
}
