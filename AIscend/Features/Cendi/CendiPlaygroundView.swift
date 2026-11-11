//
//  CendiPlaygroundView.swift
//  AIscend
//
//  DEBUG only: every Cendi state and reaction on one screen, for tuning timing.
//  Open it from the Xcode canvas (#Preview below) or launch the app in the
//  simulator with `--cendi-playground`.
//

#if DEBUG
import SwiftUI

struct CendiPlaygroundView: View {
    @State private var state: CendiState = .idle
    @State private var mood: AIscendMascot.Mood = .happy
    @State private var event: CendiEvent?
    @State private var lastPlayed = "—"
    @State private var outfit: AIscendMascot.Outfit = .none
    @State private var confidence: CGFloat = 0
    @State private var jawline: CGFloat = 0
    @State private var acne: CGFloat = 1

    private let faces: [AIscendMascot.Mood] = [
        .happy, .proud, .curious, .thinking, .sleepy, .surprised, .dizzy, .celebrating, .waiting,
        .laughing, .determined, .sheepish, .unimpressed, .excited
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                Text("Cendi playground")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)

                CendiView(mood: mood, size: 170, state: state, outfit: outfit, event: event) {
                    lastPlayed = "tap"
                }
                .frame(height: 230)

                Text("Last: \(lastPlayed)")
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)

                section("Reactions (tap Cendi for the tap reaction)") {
                    ForEach(CendiReaction.allCases, id: \.self) { reaction in
                        chip("\(reaction.rawValue) · \(Int(reaction.duration * 1000))ms") {
                            event = CendiEvent(reaction)
                            lastPlayed = reaction.rawValue
                        }
                    }
                    chip("rapid ×5 small success") {
                        // Should play once: the rest are dropped, nothing queues.
                        for _ in 0..<5 { event = CendiEvent(.smallSuccess) }
                        lastPlayed = "smallSuccess ×5"
                    }
                }

                section("State") {
                    ForEach([CendiState.idle, .curious, .thinking], id: \.self) { value in
                        chip("\(value)", isOn: state == value) { state = value }
                    }
                }

                section("Outfit") {
                    ForEach(AIscendMascot.Outfit.allCases, id: \.self) { value in
                        chip(value.rawValue, isOn: outfit == value) { outfit = value }
                    }
                }

                section("Resting face") {
                    ForEach(faces, id: \.self) { face in
                        chip("\(face)", isOn: mood == face) { mood = face }
                    }
                }

                // Every face at once, for side-by-side review.
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 6) {
                    ForEach(faces, id: \.self) { face in
                        VStack(spacing: 2) {
                            AIscendMascot(mood: face, size: 64)
                            Text("\(face)")
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                        }
                    }
                }

                // The launch glow-up as one continuous face: scrub it to check every in-between.
                VStack(alignment: .leading, spacing: 8) {
                    Text("GLOW-UP STORY (.growing)")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(1)
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                    AIscendMascot(mood: .growing, size: 170, acne: acne, glowUp: confidence * 0.6, frameRate: 60, confidence: confidence, jawline: jawline)
                        .frame(maxWidth: .infinity)
                    LabeledContent("Confidence") { Slider(value: $confidence) }
                    LabeledContent("Jawline") { Slider(value: $jawline) }
                    LabeledContent("Acne") { Slider(value: $acne) }
                    chip("Play story") {
                        confidence = 0; jawline = 0; acne = 1
                        withAnimation(.linear(duration: 1.5).delay(0.2)) { acne = 0 }
                        withAnimation(.easeInOut(duration: 2.3).delay(0.35)) { confidence = 1 }
                        withAnimation(.easeInOut(duration: 1.5).delay(1.0)) { jawline = 1 }
                    }
                }
                .foregroundStyle(AIscendTheme.Colors.textPrimary)

                Text("Turn on Settings › Accessibility › Motion › Reduce Motion to check the static fallbacks.")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .multilineTextAlignment(.center)
            }
            .padding(20)
        }
        .background(AIscendBackdrop())
    }

    private func section(_ title: String, @ViewBuilder content: @escaping () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .tracking(1)
                .foregroundStyle(AIscendTheme.Colors.textMuted)
            FlowChips(content: content)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chip(_ title: String, isOn: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(
                    Capsule().fill(isOn ? AIscendTheme.Colors.accentPrimary.opacity(0.55) : Color.white.opacity(0.08))
                )
        }
        .buttonStyle(.plain)
    }
}

private struct FlowChips<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 8) {
            content()
        }
    }
}

#Preview {
    CendiPlaygroundView()
}
#endif
