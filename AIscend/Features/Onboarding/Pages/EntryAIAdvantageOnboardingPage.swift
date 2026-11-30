//
//  EntryAIAdvantageOnboardingPage.swift
//  AIscend
//
//  Opens the "Your face" chapter in one stage (~1.5 s, Next is live from the start):
//  a generic face app's tilted-selfie score gets stamped out next to Cendi in nerd mode
//  (researcher outfit, glasses), then five "them vs me" rows land. Every AIscend line is a
//  feature the app really has (lessons with sources, photo + 3D scan, angle check, the
//  daily plan, caveats on photo scores).
//  The "photo" is an illustrated face, never a real person: a stranger's looks are not
//  ours to score, even as a joke.
//

import SwiftUI

struct EntryAIAdvantageOnboardingPage: View {
    /// Bumped by the flow to show everything at once.
    var skipRequest = 0
    let onReady: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Row: Identifiable {
        let them: String
        let me: String
        let symbol: String
        let tint: Color
        var id: String { me }
    }

    /// Optional photo from Assets.xcassets; the illustrated selfie shows until one is added.
    private static let genericPhoto = "AdvantageSelfie1"

    private static let rows: [Row] = [
        Row(them: "Scores tilted selfies", me: "Checks your angle first", symbol: "viewfinder", tint: EntryOnboardingStyle.purpleSoft),
        Row(them: "One flat photo", me: FaceMeshScan.isSupported ? "Photo + 3D face scan" : "Aligned photo scan", symbol: "cube.transparent", tint: EntryOnboardingStyle.cyan),
        Row(them: "A number, then nothing", me: "A daily plan built for you", symbol: "calendar.badge.checkmark", tint: Color(hex: "FFD166")),
        Row(them: "Guesswork", me: "Built on published research", symbol: "book.closed.fill", tint: EntryOnboardingStyle.mint),
        Row(them: "“Top 1%” from one pic", me: "Honest caveats, always", symbol: "checkmark.shield.fill", tint: EntryOnboardingStyle.mint)
    ]

    @State private var cue: CendiCue? = CendiCue(.pushGlasses, then: .happiness, id: "advantage-open")
    @State private var rejected = false
    @State private var shake = 0
    @State private var shownRows = 0
    @State private var story: Task<Void, Never>?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                header
                stage
                compareList
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 22)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(alignment: .center) {
            RadialGradient(colors: [EntryOnboardingStyle.mint.opacity(0.14), .clear], center: UnitPoint(x: 0.5, y: 0.3), startRadius: 10, endRadius: 360)
                // The page starts under the progress row: fade the glow in from its top edge
                // so it never stops at a hard line under the heading.
                .mask(LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.3)))
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("entry-onboarding-ai-advantage")
        .onAppear {
            // One stage: nothing to wait for, so Next is live straight away.
            onReady()
            guard story == nil else { return }
            story = Task { await perform() }
        }
        .onDisappear {
            story?.cancel()
            story = nil
        }
        .onChange(of: skipRequest) { _, _ in showAll() }
    }

    // MARK: Layout

    private var header: some View {
        VStack(spacing: 6) {
            Label("NERD MODE", systemImage: "graduationcap.fill")
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .tracking(1.6)
                .foregroundStyle(EntryOnboardingStyle.mint)

            Text("Why I beat generic face apps")
                .font(.system(size: 25, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.top, 6)
    }

    /// The generic app's score on the left gets stamped out; Cendi in nerd mode on the right.
    private var stage: some View {
        HStack(alignment: .center, spacing: 18) {
            genericCard
                .frame(width: 118)
                .rotationEffect(.degrees(rejected ? -6 : -3))
                .modifier(EntryShakeEffect(shakes: CGFloat(shake)))

            Text("vs")
                .font(.system(size: 15, weight: .black, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.4))

            CendiCharacter(size: 118, cue: cue, expression: .happiness, showsHalo: false, outfit: .peptide)
                .frame(width: 130, height: 140)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }

    /// A stand-in for "some other face app": deliberately plain, never a real brand.
    private var genericCard: some View {
        VStack(spacing: 6) {
            Text("GENERIC APP")
                .font(.system(size: 9, weight: .black, design: .rounded))
                .tracking(1)
                .foregroundStyle(Color.white.opacity(0.45))
            Group {
                if let photo = UIImage(named: Self.genericPhoto) {
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFill()
                        .rotationEffect(.degrees(-14))
                        .scaleEffect(1 + 14.0 / 60)
                } else {
                    EntrySelfiePhoto(tilt: -14)
                }
            }
            .aspectRatio(0.82, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .frame(maxHeight: 74)
            Text("8.9?!")
                .font(.system(size: 22, weight: .black, design: .rounded))
                .foregroundStyle(.white)
            Text("tilted selfie")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.5))
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 10)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(hex: "241B33")))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
        .overlay {
            // The "nope" stamp.
            Image(systemName: "xmark")
                .font(.system(size: 50, weight: .black))
                .foregroundStyle(Color(hex: "FF7A90"))
                .shadow(color: Color(hex: "FF7A90").opacity(0.6), radius: 10)
                .scaleEffect(rejected ? 1 : 1.8)
                .opacity(rejected ? 0.95 : 0)
                .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.55), value: rejected)
        }
        .saturation(rejected ? 0.3 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("A generic app scoring a tilted selfie 8.9.")
    }

    private var compareList: some View {
        VStack(spacing: 6) {
            HStack {
                Text("THEM")
                    .foregroundStyle(Color(hex: "FF7A90").opacity(0.8))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("ME")
                    .foregroundStyle(EntryOnboardingStyle.mint)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.system(size: 11, weight: .black, design: .rounded))
            .tracking(1.4)
            .padding(.horizontal, 12)
            .accessibilityHidden(true)

            ForEach(Array(Self.rows.enumerated()), id: \.element.id) { index, row in
                let shown = index < shownRows
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .black))
                            .foregroundStyle(Color(hex: "FF7A90"))
                        Text(row.them)
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.45))
                            .strikethrough(shown, color: Color.white.opacity(0.3))
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity)

                    HStack(spacing: 6) {
                        Image(systemName: row.symbol)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(row.tint)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(row.tint.opacity(0.16)))
                        Text(row.me)
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: [Color.white.opacity(0.03), row.tint.opacity(0.12)], startPoint: .leading, endPoint: .trailing))
                )
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(row.tint.opacity(0.22), lineWidth: 1))
                .opacity(shown ? 1 : 0)
                .offset(x: shown || reduceMotion ? 0 : 24)
                .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.78), value: shown)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Them: \(row.them). Me: \(row.me).")
                .accessibilityHidden(!shown)
            }
        }
    }

    // MARK: Performance

    @MainActor
    private func perform() async {
        guard !reduceMotion else {
            showAll()
            return
        }
        guard await hold(0.35) else { return }
        rejected = true
        withAnimation(.linear(duration: 0.3)) { shake += 1 }
        cue = CendiCue(.shakeNo, then: .happiness)
        EntryOnboardingHaptics.warning()

        guard await hold(0.3) else { return }
        for _ in Self.rows.indices {
            withAnimation { shownRows += 1 }
            EntryOnboardingHaptics.selection()
            guard await hold(0.14) else { return }
        }
        cue = CendiCue(.pushGlasses, then: .happiness)
        EntryOnboardingHaptics.success()
    }

    private func showAll() {
        story?.cancel()
        story = nil
        rejected = true
        withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.8)) { shownRows = Self.rows.count }
    }

    @MainActor
    private func hold(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled
    }
}

/// An illustrated selfie for the "generic app" cards: soft studio backdrop, a simple
/// face and shoulders. Drawn, so it never shows (or scores) a real person.
private struct EntrySelfiePhoto: View {
    var tilt: Double

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let skin = LinearGradient(colors: [Color(hex: "E9B99A"), Color(hex: "C98D6E")], startPoint: .topLeading, endPoint: .bottomTrailing)
            ZStack {
                LinearGradient(colors: [Color(hex: "5B6C8F"), Color(hex: "2E2A44")], startPoint: .top, endPoint: .bottom)
                Circle().fill(Color.white.opacity(0.16)).frame(width: w * 0.5).blur(radius: 10).offset(x: -w * 0.28, y: -h * 0.3)
                // Shoulders and neck.
                Ellipse().fill(Color(hex: "3F7DD8")).frame(width: w * 1.0, height: h * 0.55).offset(y: h * 0.48)
                Capsule().fill(skin).frame(width: w * 0.2, height: h * 0.28).offset(y: h * 0.2)
                // Head, hair, ears.
                Group {
                    Ellipse().fill(skin).frame(width: w * 0.12, height: h * 0.16).offset(x: -w * 0.24, y: -h * 0.04)
                    Ellipse().fill(skin).frame(width: w * 0.12, height: h * 0.16).offset(x: w * 0.24, y: -h * 0.04)
                    Ellipse().fill(skin).frame(width: w * 0.48, height: h * 0.56).offset(y: -h * 0.04)
                    Ellipse().fill(Color(hex: "3A2418")).frame(width: w * 0.54, height: h * 0.3).offset(y: -h * 0.26)
                        .mask(Rectangle().frame(height: h * 0.2).offset(y: -h * 0.31))
                    // Brows, eyes, mouth.
                    HStack(spacing: w * 0.13) {
                        Capsule().fill(Color(hex: "3A2418")).frame(width: w * 0.09, height: h * 0.02)
                        Capsule().fill(Color(hex: "3A2418")).frame(width: w * 0.09, height: h * 0.02)
                    }
                    .offset(y: -h * 0.1)
                    HStack(spacing: w * 0.15) {
                        Circle().fill(Color(hex: "2A1C14")).frame(width: w * 0.055)
                        Circle().fill(Color(hex: "2A1C14")).frame(width: w * 0.055)
                    }
                    .offset(y: -h * 0.04)
                    Capsule().fill(Color(hex: "A65F55")).frame(width: w * 0.12, height: h * 0.025).offset(y: h * 0.1)
                }
                .rotationEffect(.degrees(tilt))
            }
            .frame(width: w, height: h)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 1))
        }
        .accessibilityHidden(true)
    }
}

/// Side-to-side "nope" wobble; each +1 plays one shake.
private struct EntryShakeEffect: GeometryEffect {
    var shakes: CGFloat
    var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(shakes * .pi * 4), y: 0))
    }
}

#Preview {
    EntryAIAdvantageOnboardingPage(onReady: {})
        .background(AIscendTheme.Colors.appBackground)
}
