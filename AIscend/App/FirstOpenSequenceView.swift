//
//  FirstOpenSequenceView.swift
//  AIscend
//
//  The first launch only (streamlined onboarding): the typed AIscend promise →
//  Welcome + "What do you want to change first?". (The face-scan and Cendi glow-up
//  intro beats were cut after TestFlight feedback, 2026-11-19.) Later launches keep InitialAppLoader. Same hand-off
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
        case statement, welcome

        /// Seconds before the next stage; the welcome waits for an answer.
        var duration: Double? {
            switch self {
            case .statement: 0.45
            case .welcome: nil
            }
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage: Stage = .statement
    @State private var handedOff = false
    @State private var isLeaving = false
    @State private var isFinishing = false
    @State private var didComplete = false

    var body: some View {
        ZStack {
            AIscendBackdrop()

            Group {
                switch stage {
                case .statement:
                    FirstOpenStatement()
                case .welcome:
                    FirstOpenWelcome(asksFirstChange: asksFirstChange(), isWaiting: isLeaving && !handedOff, choose: finish)
                }
            }
            .id(stage)
            .transition(.opacity.combined(with: .scale(scale: 0.98)))

            if stage != .welcome {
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
            // Build the first real screen underneath once the promise has typed,
            // so the heavy work never lands on the opening animation.
            try? await Task.sleep(for: .seconds(3.4))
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
            stage = next
        }
    }

    private func finish(_ goal: AnalysisGoal?) {
        guard !isLeaving else { return }
        if let goal {
            FirstOpenSequence.saveFirstChange(goal)
        }
        if !reduceMotion { AIscendHaptics.selection() }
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

// MARK: - 1. The promise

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
                if !reduceMotion { AIscendHaptics.selectionHapticOnly() }
                let typing = reduceMotion ? 0 : Double(line.count) / CendiTypewriterText.defaultSpeed
                try? await Task.sleep(for: .seconds(typing))
            }
        }
    }
}

// MARK: - 2. Welcome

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
