//
//  CendiChapterBreakView.swift
//  AIscend
//
//  The interstitial between onboarding chapters. Cendi reacts to what the person
//  just told him (name, goals, face), says it back in one typed line, the ring
//  fills, and he cheers when it lands. Only real answers are shown back.
//

import SwiftUI

struct CendiChapterBreakView: View {
    let id: String
    let eyebrow: String
    let title: String
    /// Cendi's line, first person, built from the person's real answers.
    let line: String
    /// What's next, one short sentence.
    let next: String
    /// The answers Cendi took in, shown back as chips. Real values only.
    let learned: [String]
    let symbol: String
    let tint: Color
    let act: CendiJourneyAct
    var onContinue: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cue: CendiCue?
    @State private var revealsContent = false
    @State private var showsLine = false
    @State private var isTalking = false
    @State private var progress: CGFloat = 0.06
    @State private var landed = false
    @State private var canTap = false
    @State private var script: Task<Void, Never>?
    /// How many of their focus areas are marked on Cendi so far (they land with their chips).
    @State private var focusShown = 0

    private var focusMarks: [CendiFocusMark] { CendiFocusMark.marks(forTitles: learned) }

    var body: some View {
        ZStack {
            EntryOnboardingBackdrop()

            RadialGradient(colors: [tint.opacity(landed ? 0.26 : 0.12), .clear], center: .center, startRadius: 10, endRadius: 320)
                .offset(y: -120)
                .ignoresSafeArea()
                .accessibilityHidden(true)

            VStack(spacing: 18) {
                Spacer(minLength: 0)

                ring

                VStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: landed ? "checkmark.circle.fill" : "circle.dotted")
                            .contentTransition(.symbolEffect(.replace))
                        Text(eyebrow)
                    }
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.8)
                    .foregroundStyle(tint)

                    Text(title)
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                .opacity(revealsContent ? 1 : 0)
                .offset(y: revealsContent || reduceMotion ? 0 : 14)

                // Laid out from the start so nothing below jumps when the line pops in.
                CendiBubble(text: line, fontSize: 16, tailEdge: .top, alignment: .center)
                    .opacity(showsLine ? 1 : 0)
                    .id(showsLine)

                if !learned.isEmpty {
                    GlowPlanFlowRow(spacing: 8) {
                        ForEach(Array(learned.enumerated()), id: \.offset) { index, chip in
                            Text(chip)
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .background(tint.opacity(0.16), in: Capsule(style: .continuous))
                                .overlay(Capsule(style: .continuous).stroke(tint.opacity(0.45), lineWidth: 1))
                                .opacity(showsLine ? 1 : 0)
                                .scaleEffect(showsLine || reduceMotion ? 1 : 0.6)
                                .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.62).delay(0.5 + Double(index) * 0.12), value: showsLine)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }

                Text(next)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.62))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(landed ? 1 : 0)

                Spacer(minLength: 0)

                Text("Tap to continue")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.4))
                    .opacity(landed ? 1 : 0)
                    .padding(.bottom, 12)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: 420)
            .padding(.horizontal, 28)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard canTap else { return }
            EntryOnboardingHaptics.tap()
            onContinue()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title). Cendi says: \(line). \(next)")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("entry-milestone-\(id)")
        .onAppear(perform: perform)
        .task(id: showsLine) {
            // Each focus area lights up on Cendi's face as its chip pops in below.
            guard showsLine, !focusMarks.isEmpty else { return }
            guard !reduceMotion else {
                focusShown = focusMarks.count
                return
            }
            for index in focusMarks.indices {
                try? await Task.sleep(for: .seconds(index == 0 ? 0.5 : 0.12))
                guard !Task.isCancelled else { return }
                focusShown = index + 1
                AIscendHaptics.selectionHapticOnly()
            }
        }
        .onDisappear {
            script?.cancel()
            script = nil
        }
    }

    private var ring: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 10)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    AngularGradient(colors: [tint.opacity(0.35), tint, .white, tint], center: .center),
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: tint.opacity(landed ? 0.75 : 0.4), radius: landed ? 24 : 14)

            CendiCharacter(
                size: 128,
                cue: cue,
                expression: .happiness,
                showsHalo: false,
                look: CendiLook(focus: Array(focusMarks.prefix(focusShown))),
                isTalking: isTalking
            )
            .offset(y: 4)

            Image(systemName: symbol)
                .font(.system(size: 15, weight: .black))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(Circle().fill(tint))
                .overlay(Circle().stroke(Color.black.opacity(0.5), lineWidth: 3))
                .offset(x: 66, y: 66)
                .scaleEffect(landed ? 1 : 0.01)
                .accessibilityHidden(true)

            ActivationBurst(trigger: landed, colors: [tint, .white, EntryOnboardingStyle.purpleSoft])
        }
        .frame(width: 184, height: 184)
        .scaleEffect(revealsContent || reduceMotion ? (landed && !reduceMotion ? 1.03 : 1) : 0.8)
        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.6), value: landed)
    }

    /// The beat sheet: entrance and the chapter's reaction, the line, the ring lands, a cheer.
    /// One act at a time; the cheer starts once the reaction has finished its gesture.
    private func perform() {
        guard script == nil else { return }
        if reduceMotion {
            revealsContent = true
            showsLine = true
            progress = 1
            landed = true
            canTap = true
            cue = CendiCue(.acknowledge, id: "\(id).still")
            return
        }

        cue = CendiCue(.journey(act), id: "\(id).act")
        withAnimation(.spring(response: 0.5, dampingFraction: 0.72)) { revealsContent = true }
        withAnimation(.easeInOut(duration: 1.5).delay(0.25)) { progress = 1 }

        script = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            showsLine = true
            isTalking = true
            canTap = true

            let talk = Double(line.count) / CendiTypewriterText.defaultSpeed
            try? await Task.sleep(for: .seconds(min(talk, 2.2)))
            guard !Task.isCancelled else { return }
            isTalking = false

            let cheerAt = max(1.8, act.performance.duration - 0.2)
            let waited = 0.35 + min(talk, 2.2)
            if cheerAt > waited {
                try? await Task.sleep(for: .seconds(cheerAt - waited))
                guard !Task.isCancelled else { return }
            }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.55)) { landed = true }
            cue = CendiCue(.acknowledge, id: "\(id).cheer")
            AIscendHaptics.success()
            script = nil
        }
    }
}

/// What Cendi took in during onboarding that has no other home after sign-in,
/// so the post-sign-in tour and pitch can quote it back. Real values only.
enum CendiJourneyMemory {
    struct Snapshot: Codable, Equatable {
        var dailyMinutes: Int?
        var symmetryScore: Int?
        var strongest: String?
        var weakest: String?
    }

    private static let key = "aiscend.cendiJourneyMemory.v1"

    static func load(defaults: UserDefaults = .standard) -> Snapshot {
        guard let data = defaults.data(forKey: key),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data)
        else { return Snapshot() }
        return snapshot
    }

    static func remember(dailyMinutes: Int, defaults: UserDefaults = .standard) {
        update(defaults: defaults) { $0.dailyMinutes = dailyMinutes }
    }

    /// `nil` (symmetry skipped) clears an older run's result so it's never quoted as this one's.
    static func remember(symmetry: SymmetryAnalysisResult?, defaults: UserDefaults = .standard) {
        update(defaults: defaults) {
            $0.symmetryScore = symmetry.map { Int($0.score.rounded()) }
            $0.strongest = symmetry?.best_point?.name
            $0.weakest = symmetry?.weakest_point?.name
        }
    }

    private static func update(defaults: UserDefaults, _ change: (inout Snapshot) -> Void) {
        var snapshot = load(defaults: defaults)
        change(&snapshot)
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: key)
        }
    }
}
