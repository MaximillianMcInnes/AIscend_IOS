//
//  EntryFaceMeshOnboardingPage.swift
//  AIscend
//
//  Last step of the "Your face" chapter, Cendi-led: the landmark map from the
//  one combined 3D scan the symmetry step ran (`FaceMeshScan.lastCapture`), with
//  three free ratios, a short Cendi loader, then Cendi's read of what the ratios
//  say and a "good job" beat into the full App Store review page. Never scans again: the flow
//  only lists this page while a mapped capture exists. The mesh stays in memory:
//  never saved or uploaded.
//
//  Honesty: there is no population data for these 3D measurements, so the
//  explainer says so and shows no percentiles or "Top X%".
//

import SwiftUI

struct EntryFaceMeshOnboardingPage: View {
    let onContinue: () -> Void

    private enum Stage { case map, thinking, explain, review }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var capture: FaceMeshCapture?
    @State private var stage: Stage = .map
    @State private var cheered = false
    @State private var cheerTask: Task<Void, Never>?
    /// The ratio row opened on the map page, showing its explanation.
    @State private var openRatioID: String?

    init(onContinue: @escaping () -> Void) {
        self.onContinue = onContinue
        // The symmetry step already ran the 3D scan: go straight to its map.
        _capture = State(initialValue: FaceMeshScan.lastCapture)
        #if DEBUG
        // The sim's demo mesh has no camera frame: borrow the saved baseline photo so the thumbnail shows.
        if FaceMeshScan.isDemo, var demo = FaceMeshScan.lastCapture, demo.frontPhoto == nil {
            demo.frontPhoto = EntrySymmetryOnboardingPage.savedBaselineCapture()?.image
            _capture = State(initialValue: demo)
        }
        // --uitest-face-mesh-demo --uitest-face-mesh-explain previews the read (FaceMeshScan seeds the demo capture).
        if FaceMeshScan.isDemo, ProcessInfo.processInfo.arguments.contains("--uitest-face-mesh-explain") {
            _stage = State(initialValue: .explain)
        }
        #endif
    }

    var body: some View {
        Group {
            if let capture, let landmarks = FaceMeshLandmarks(capture) {
                switch stage {
                case .map:
                    ScrollView(showsIndicators: false) {
                        EntryResultsReveal(
                            title: "Mapping your landmarks",
                            steps: [
                                "Reading \(capture.vertices.count.formatted()) surface points",
                                "Placing your landmarks",
                                "Measuring your proportions"
                            ]
                        ) {
                            mapContent(capture: capture, landmarks: landmarks)
                        }
                        .pageColumn()
                    }
                    .transition(.opacity)
                case .thinking:
                    EntryFaceMeshThinkingView(ratios: landmarks.ratios) {
                        withAnimation(.smooth(duration: 0.35)) { stage = .explain }
                    }
                    .transition(.opacity)
                case .explain:
                    // Loader + read live in EntryFaceMeshRatioRead.swift.
                    ScrollView(showsIndicators: false) {
                        EntryFaceMeshRatioRead(landmarks: landmarks, cheered: cheered) {
                            if cheered {
                                EntryOnboardingHaptics.advance()
                                onContinue()
                            } else {
                                cheer()
                            }
                        }
                        .pageColumn()
                    }
                    .transition(.opacity)
                case .review:
                    ScanReviewAskPage(moment: .onboarding) {
                        EntryOnboardingHaptics.advance()
                        onContinue()
                    }
                    .transition(.opacity)
                }
            } else {
                // Defensive only: the flow lists this page just while a mapped capture exists.
                Color.clear.onAppear { onContinue() }
            }
        }
        .onDisappear {
            cheerTask?.cancel()
            cheerTask = nil
        }
    }

    // MARK: Landmark map + free ratios

    private func mapContent(capture: FaceMeshCapture, landmarks: FaceMeshLandmarks) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("YOUR 3D MAP")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(EntryOnboardingStyle.mint)
                Text("Mapped in 3D")
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
            }
            .padding(.top, 8)

            // Straight on the canvas: a glow behind the mesh, no card.
            FaceMeshLandmarkMapView(capture: capture, landmarks: landmarks)
                .frame(height: 300)
                .background(
                    RadialGradient(colors: [EntryOnboardingStyle.purple.opacity(0.32), .clear], center: .center, startRadius: 10, endRadius: 170)
                        .allowsHitTesting(false)
                )
                .overlay(alignment: .bottom) {
                    Label("Drag to turn it", systemImage: "hand.draw")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)
                        .allowsHitTesting(false)
                }
                .overlay(alignment: .topTrailing) {
                    if let photo = capture.frontPhoto { frontFrame(photo) }
                }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                measurement("Eye spacing", landmarks.eyeSpacing, FaceMeshLandmarkMapView.eyeColor)
                measurement("Face width", landmarks.cheekWidth, FaceMeshLandmarkMapView.cheekColor)
                measurement("Jaw width", landmarks.jawWidth, FaceMeshLandmarkMapView.jawColor)
                measurement("Face length", landmarks.faceLength, FaceMeshLandmarkMapView.noseColor)
            }

            let ratios = landmarks.ratios
            if !ratios.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Text("YOUR RATIOS")
                            .font(.system(size: 12, weight: .black, design: .rounded))
                            .tracking(1.4)
                            .foregroundStyle(EntryOnboardingStyle.mutedText)
                        Text("FREE")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .tracking(1)
                            .foregroundStyle(.black)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(EntryOnboardingStyle.mint))
                    }
                    .accessibilityElement(children: .combine)
                    Label("Tap a ratio to see why", systemImage: "hand.tap.fill")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                    ForEach(ratios) { ratio in ratioRow(ratio) }
                }

                HStack(alignment: .center, spacing: 10) {
                    CendiCharacter(size: 54, cue: CendiCue(.journey(.studyFace), then: .curiosity, id: "mesh-ratios"), showsHalo: false)
                        .frame(width: 54, height: 54)
                        .accessibilityHidden(true)
                    Text("Want to know what these say about your face? I’ll explain.")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button {
                    EntryOnboardingHaptics.advance()
                    withAnimation(.smooth(duration: 0.3)) { stage = .thinking }
                } label: {
                    EntryOnboardingPrimaryButtonLabel(title: "What do they mean?", isActive: true, progress: 1)
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())
                .accessibilityIdentifier("face-mesh-explain")
            } else {
                Button {
                    EntryOnboardingHaptics.advance()
                    onContinue()
                } label: {
                    EntryOnboardingPrimaryButtonLabel(title: "Continue", isActive: true, progress: 1)
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())
                .accessibilityIdentifier("face-mesh-continue")
            }

            Text("Points are estimated from the shape of Apple’s fitted face mesh, so treat measurements as approximate. The mesh stays on this phone and is discarded when you leave.")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.42))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func ratioRow(_ ratio: FaceMeshRatio) -> some View {
        let isOpen = openRatioID == ratio.id
        return Button {
            EntryOnboardingHaptics.tap()
            withAnimation(.smooth(duration: 0.3)) { openRatioID = isOpen ? nil : ratio.id }
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(ratio.title)
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(ratio.summary)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(EntryOnboardingStyle.mutedText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Text(ratio.value)
                        .font(.system(size: 24, weight: .black, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mint)
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                }
                if !ratio.bars.isEmpty {
                    EntryFaceMeshRatioBars(bars: ratio.bars)
                }
                if isOpen {
                    FaceMeshRatioDetail(ratio: ratio)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                HStack(spacing: 5) {
                    Text(isOpen ? "Show less" : "Tap to see why")
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(EntryOnboardingStyle.panelStrong))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(EntryOnboardingStyle.purpleSoft.opacity(isOpen ? 0.55 : 0.3), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(isOpen ? "Hides the explanation" : "Shows what this ratio means")
    }

    /// The front frame the same scan captured, so the map sits beside the user's own face.
    private func frontFrame(_ photo: UIImage) -> some View {
        VStack(spacing: 4) {
            Image(uiImage: photo)
                .resizable()
                .scaledToFill()
                .frame(width: 66, height: 88)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(EntryOnboardingStyle.mint.opacity(0.5), lineWidth: 1))
                .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
            Text("Your scan")
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(EntryOnboardingStyle.mutedText)
                .fixedSize()
        }
        .padding(.top, 4)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Front photo from your scan")
    }

    private func measurement(_ title: String, _ metres: Float, _ color: UIColor) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle().fill(Color(color)).frame(width: 8, height: 8)
                    .shadow(color: Color(color), radius: 4)
                Text(title)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .lineLimit(1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(Int((metres * 1000).rounded()))")
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                Text("mm")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(EntryOnboardingStyle.panelStrong))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color(color).opacity(0.25), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    /// The "good job" beat once the explainer is read: Cendi celebrates, then the
    /// full review page (`ScanReviewAskPage`) when the caps allow it.
    private func cheer() {
        EntryOnboardingHaptics.success()
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.8)) { cheered = true }
        guard ReviewMoments.shared.policy.canAsk(.onboarding) else { return }
        cheerTask?.cancel()
        cheerTask = Task { @MainActor in
            // Let the bubble land before the page replaces it.
            try? await Task.sleep(for: .seconds(1.4))
            guard !Task.isCancelled, ReviewMoments.shared.claimPage(.onboarding, appArea: "onboarding") else { return }
            withAnimation(.smooth(duration: 0.35)) { stage = .review }
        }
    }
}

private extension View {
    /// The readable centre column every stage of this page uses.
    func pageColumn() -> some View {
        frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 22)
            .padding(.bottom, 20)
    }
}


/// The two measurements behind a ratio, side by side in millimetres, filling in on appear.
private struct EntryFaceMeshRatioBars: View {
    let bars: [(label: String, metres: Float)]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var filled = false

    var body: some View {
        let longest = bars.map(\.metres).max() ?? 1
        VStack(spacing: 6) {
            ForEach(Array(bars.enumerated()), id: \.offset) { index, bar in
                HStack(spacing: 8) {
                    Text(bar.label)
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)
                        .frame(width: 48, alignment: .leading)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.07))
                            Capsule()
                                .fill(index == 0
                                      ? AnyShapeStyle(Color.white.opacity(0.35))
                                      : AnyShapeStyle(EntryOnboardingStyle.primaryGradient))
                                .frame(width: geo.size.width * CGFloat(longest > 0 ? bar.metres / longest : 0) * (filled ? 1 : 0))
                        }
                    }
                    .frame(height: 7)
                    Text("\(Int((bar.metres * 1000).rounded())) mm")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                        .monospacedDigit()
                        .frame(width: 48, alignment: .trailing)
                }
            }
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.9, dampingFraction: 0.85).delay(0.2)) { filled = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(bars.map { "\($0.label) \(Int(($0.metres * 1000).rounded())) millimetres" }.joined(separator: ", "))
    }
}
