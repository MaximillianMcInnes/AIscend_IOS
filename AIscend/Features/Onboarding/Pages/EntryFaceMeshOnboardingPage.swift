//
//  EntryFaceMeshOnboardingPage.swift
//  AIscend
//
//  Last step of the "Your face" chapter, Cendi-led: a guided TrueDepth /
//  front-camera 3D scan (ARKit face tracking), the landmark map with three free
//  ratios, a short Cendi loader, then Cendi's read of what the ratios say and a
//  "good job" App Store review request. Only in the page list where ARKit
//  supports face tracking. Skippable. The mesh lives in this view's state only:
//  never saved or uploaded.
//
//  Honesty: there is no population data for these 3D measurements, so the
//  explainer says so and shows no percentiles or "Top X%".
//

import StoreKit
import SwiftUI

struct EntryFaceMeshOnboardingPage: View {
    let onContinue: () -> Void

    private enum Stage { case map, thinking, explain }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.requestReview) private var requestReview
    @State private var capture: FaceMeshCapture?
    @State private var captureID = UUID()
    @State private var showingScan = false
    @State private var stage: Stage = .map
    @State private var cheered = false
    @State private var cheerTask: Task<Void, Never>?

    private static let reviewAskedKey = "aiscend.onboarding.faceMeshReviewAsked"

    init(onContinue: @escaping () -> Void) {
        self.onContinue = onContinue
        #if DEBUG
        // Simulator previews of the result stages: --uitest-face-mesh-demo plus one of these.
        let arguments = ProcessInfo.processInfo.arguments
        if FaceMeshScan.isDemo, arguments.contains("--uitest-face-mesh-result") || arguments.contains("--uitest-face-mesh-explain") {
            _capture = State(initialValue: .demo)
            _stage = State(initialValue: arguments.contains("--uitest-face-mesh-explain") ? .explain : .map)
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
                        .id(captureID)
                        .pageColumn()
                    }
                    .transition(.opacity)
                case .thinking:
                    EntryFaceMeshThinkingView {
                        withAnimation(.smooth(duration: 0.35)) { stage = .explain }
                    }
                    .transition(.opacity)
                case .explain:
                    ScrollView(showsIndicators: false) {
                        explainContent(landmarks: landmarks)
                            .pageColumn()
                    }
                    .transition(.opacity)
                }
            } else {
                intro
            }
        }
        .fullScreenCover(isPresented: $showingScan) {
            FaceMeshScanFlowView(
                onCaptured: { captured in
                    showingScan = false
                    captureID = UUID()
                    stage = .map
                    capture = captured
                    AnalyticsManager.logRaw("onboarding_face_mesh_scan", parameters: ["result": FaceMeshLandmarks(captured) == nil ? "unmapped" : "mapped"])
                },
                onCancel: { showingScan = false }
            )
        }
        .onDisappear {
            cheerTask?.cancel()
            cheerTask = nil
        }
    }

    // MARK: Intro

    private var intro: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                scanHero
                    .frame(maxWidth: .infinity)

                EntryCendiMessageBubble(text: "Last one, and it’s the fun one: a 3D scan. Turn slowly to each side, then look back at me. About 10 seconds.")

                VStack(alignment: .leading, spacing: 14) {
                    fact("lock.fill", "Made on this phone", "Apple’s face tracking builds the mesh. It’s never uploaded or saved.")
                    fact("point.3.connected.trianglepath.dotted", "A map you can turn", "Eye spacing, face width, jaw width and length, in millimetres.")
                    fact("percent", "Three ratios, free", "Then I’ll tell you what they say about your face shape.")
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(EntryOnboardingStyle.panelStrong))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(EntryOnboardingStyle.panelStroke, lineWidth: 1))

                Button {
                    EntryOnboardingHaptics.tap()
                    showingScan = true
                } label: {
                    EntryOnboardingPrimaryButtonLabel(title: "Start 3D scan", isActive: true, progress: 1)
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())
                .accessibilityIdentifier("face-mesh-start-scan")

                Button {
                    EntryOnboardingHaptics.tap()
                    AnalyticsManager.logRaw("onboarding_face_mesh_scan", parameters: ["result": "skipped"])
                    onContinue()
                } label: {
                    Text("Skip for now")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
            }
            .pageColumn()
        }
    }

    /// Cendi demonstrating the scan inside counter-rotating rings with a sweeping scan line.
    private var scanHero: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
                let t = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [EntryOnboardingStyle.purple.opacity(0.4), .clear], center: .center, startRadius: 6, endRadius: 110))
                        .frame(width: 220, height: 220)
                    Circle()
                        .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.35), style: StrokeStyle(lineWidth: 1.4, dash: [2, 6]))
                        .frame(width: 184, height: 184)
                        .rotationEffect(.degrees(t * 16))
                    Circle()
                        .trim(from: 0, to: 0.2)
                        .stroke(EntryOnboardingStyle.mint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .shadow(color: EntryOnboardingStyle.mint.opacity(0.8), radius: 6)
                        .frame(width: 160, height: 160)
                        .rotationEffect(.degrees(-t * 120))
                }
            }
            CendiCharacter(size: 118, cue: CendiCue(.demonstrateScan, then: .curiosity, id: "mesh-intro"), showsHalo: false)
        }
        .frame(height: 190)
        .accessibilityHidden(true)
    }

    private func fact(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(EntryOnboardingStyle.mint)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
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

            Button("Scan again") {
                EntryOnboardingHaptics.tap()
                showingScan = true
            }
            .font(.system(size: 15, weight: .bold, design: .rounded))
            .foregroundStyle(.white.opacity(0.7))
            .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    private func ratioRow(_ ratio: FaceMeshRatio) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(ratio.title)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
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
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(EntryOnboardingStyle.panelStrong))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(EntryOnboardingStyle.purpleSoft.opacity(0.18), lineWidth: 1))
        .accessibilityElement(children: .combine)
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

    // MARK: Cendi explains

    private func explainContent(landmarks: FaceMeshLandmarks) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 12) {
                CendiCharacter(
                    size: 84,
                    cue: cheered ? CendiCue(.celebrate, then: .happiness, id: "mesh-good-job") : CendiCue(.introduce(toward: CGPoint(x: 0.6, y: 0.4)), then: .reassurance, id: "mesh-explain"),
                    showsHalo: false
                )
                .frame(width: 84, height: 84)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("WHAT YOUR RATIOS SAY")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(EntryOnboardingStyle.mint)
                    Text("My honest read")
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.8)
                }
            }
            .padding(.top, 6)

            ForEach(landmarks.ratios) { ratio in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(ratio.title)
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Spacer(minLength: 8)
                        Text(ratio.value)
                            .font(.system(size: 15, weight: .black, design: .rounded))
                            .foregroundStyle(EntryOnboardingStyle.mint)
                            .monospacedDigit()
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(EntryOnboardingStyle.mint.opacity(0.14)))
                    }
                    Text(ratio.meaning)
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.78))
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(EntryOnboardingStyle.panelStrong))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(EntryOnboardingStyle.panelStroke, lineWidth: 1))
                .accessibilityElement(children: .combine)
            }

            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "chart.bar.xaxis")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(EntryOnboardingStyle.purple.opacity(0.18)))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Why no percentiles?")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Ranking you against other people needs 3D scans from lots of people, and I don’t have that data yet. So I won’t make up a “Top X%”. I’ll measure you against you, scan after scan.")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(EntryOnboardingStyle.purple.opacity(0.1)))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(EntryOnboardingStyle.purpleSoft.opacity(0.3), lineWidth: 1))
            .accessibilityElement(children: .combine)

            if cheered {
                EntryCendiMessageBubble(text: "Good job! Your face is mapped in 3D, and that was the hard part. ⭐ If you’re liking AIscend so far, a quick rating really helps me.")
                    .transition(.scale(scale: 0.7, anchor: .bottomLeading).combined(with: .opacity))
            }

            Button {
                if cheered {
                    EntryOnboardingHaptics.advance()
                    onContinue()
                } else {
                    cheer()
                }
            } label: {
                EntryOnboardingPrimaryButtonLabel(title: cheered ? "Continue" : "Got it", isActive: true, progress: 1)
            }
            .buttonStyle(EntryOnboardingTactileButtonStyle())
            .accessibilityIdentifier(cheered ? "face-mesh-continue" : "face-mesh-got-it")
        }
        .padding(.bottom, 8)
    }

    /// The "good job" beat once the explainer is read: Cendi celebrates, then the
    /// system review sheet (no incentive, asked once; iOS decides if it shows).
    private func cheer() {
        EntryOnboardingHaptics.success()
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.8)) { cheered = true }
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: Self.reviewAskedKey) else { return }
        cheerTask?.cancel()
        cheerTask = Task { @MainActor in
            // Let the bubble land before the sheet covers it.
            try? await Task.sleep(for: .seconds(1.4))
            guard !Task.isCancelled else { return }
            defaults.set(true, forKey: Self.reviewAskedKey)
            ReviewMomentsPolicy.standard.recordAsk(.onboarding)
            AnalyticsManager.logRaw("onboarding_review_requested", parameters: ["app_area": "onboarding", "moment": "face_mesh_explained"])
            requestReview()
        }
    }
}

/// Cendi thinking over the ratios for a moment before explaining them. Tap to skip.
private struct EntryFaceMeshThinkingView: View {
    let onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0
    @State private var line = 0
    @State private var task: Task<Void, Never>?

    private static let lines = [
        "Comparing your jaw to your cheekbones",
        "Checking length against width",
        "Anchoring your eye spacing"
    ]

    var body: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 0)
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 8)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        AngularGradient(colors: [EntryOnboardingStyle.purpleSoft, EntryOnboardingStyle.mint, EntryOnboardingStyle.purpleSoft], center: .center),
                        style: StrokeStyle(lineWidth: 8, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .shadow(color: EntryOnboardingStyle.mint.opacity(0.45), radius: 10)
                CendiCharacter(size: 130, cue: CendiCue(.thinkThenHappy, then: .thoughtfulness, id: "mesh-thinking"), showsHalo: false)
            }
            .frame(width: 200, height: 200)
            .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text("Reading your ratios")
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Text(Self.lines[line])
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .id(line)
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
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 3)) { progress = 1 }
            task = Task { @MainActor in
                for index in 1..<Self.lines.count {
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeOut(duration: 0.25)) { line = index }
                }
                try? await Task.sleep(for: .seconds(1.1))
                guard !Task.isCancelled else { return }
                finish()
            }
        }
        .onDisappear { task?.cancel() }
    }

    private func finish() {
        guard task != nil else { return }
        task?.cancel()
        task = nil
        EntryOnboardingHaptics.stage()
        onFinished()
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
