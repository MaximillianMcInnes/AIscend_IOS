//
//  EntryFaceMeshOnboardingPage.swift
//  AIscend
//
//  Last step of the "Your face" chapter: a guided TrueDepth / front-camera 3D
//  scan (ARKit face tracking), then a short mapping beat and the landmark map.
//  Only in the page list where ARKit supports face tracking. Skippable.
//  The mesh lives in this view's state only: never saved or uploaded.
//

import SwiftUI

struct EntryFaceMeshOnboardingPage: View {
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var capture: FaceMeshCapture?
    @State private var captureID = UUID()
    @State private var showingScan = false

    var body: some View {
        Group {
            if let capture, let landmarks = FaceMeshLandmarks(capture) {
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
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 22)
                    .padding(.bottom, 20)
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
                    capture = captured
                    AnalyticsManager.logRaw("onboarding_face_mesh_scan", parameters: ["result": FaceMeshLandmarks(captured) == nil ? "unmapped" : "mapped"])
                },
                onCancel: { showingScan = false }
            )
        }
    }

    // MARK: Intro

    private var intro: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                scanHero
                    .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Last step: scan your face in 3D")
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("About 10 seconds with your front camera: turn slowly to each side, then look at the screen. I’ll map your landmarks in 3D.")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 14) {
                    fact("cube.transparent", "Made on this phone", "Apple’s face tracking builds the mesh. It’s never uploaded or saved.")
                    fact("point.3.connected.trianglepath.dotted", "A landmark map you can turn", "Eyes, nose, chin, cheek and jaw width, measured in millimetres.")
                    fact("info.circle", "Front of the face only", "It maps the face surface and eyes, not your full head.")
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(EntryOnboardingStyle.panelStrong))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(EntryOnboardingStyle.panelStroke, lineWidth: 1))

                Button {
                    EntryOnboardingHaptics.tap()
                    showingScan = true
                } label: {
                    Label("Start 3D scan", systemImage: "faceid")
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .background(Capsule().fill(EntryOnboardingStyle.primaryGradient))
                        .shadow(color: EntryOnboardingStyle.purple.opacity(0.5), radius: 16, y: 6)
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
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }

    /// Face ID glyph inside counter-rotating rings with a sweeping scan line.
    private var scanHero: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            let t = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [EntryOnboardingStyle.purple.opacity(0.45), .clear], center: .center, startRadius: 6, endRadius: 110))
                    .frame(width: 220, height: 220)
                Circle()
                    .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.35), style: StrokeStyle(lineWidth: 1.4, dash: [2, 6]))
                    .frame(width: 168, height: 168)
                    .rotationEffect(.degrees(t * 16))
                Circle()
                    .trim(from: 0, to: 0.2)
                    .stroke(EntryOnboardingStyle.mint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .shadow(color: EntryOnboardingStyle.mint.opacity(0.8), radius: 6)
                    .frame(width: 140, height: 140)
                    .rotationEffect(.degrees(-t * 120))
                Image(systemName: "faceid")
                    .font(.system(size: 58, weight: .regular))
                    .foregroundStyle(.white)
                    .shadow(color: EntryOnboardingStyle.purpleSoft, radius: 12)
                Rectangle()
                    .fill(LinearGradient(colors: [.clear, EntryOnboardingStyle.mint, .clear], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 92, height: 2)
                    .shadow(color: EntryOnboardingStyle.mint, radius: 6)
                    .offset(y: CGFloat(sin(t * 2.2)) * 38)
                    .opacity(reduceMotion ? 0 : 1)
            }
            .frame(height: 200)
        }
        .accessibilityHidden(true)
    }

    private func fact(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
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

    // MARK: Landmark map

    private func mapContent(capture: FaceMeshCapture, landmarks: FaceMeshLandmarks) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("YOUR 3D LANDMARK MAP")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                Text("Mapped in 3D")
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
            }
            .padding(.top, 8)

            FaceMeshLandmarkMapView(capture: capture, landmarks: landmarks)
                .frame(height: 340)
                .background(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(RadialGradient(
                            colors: [EntryOnboardingStyle.purple.opacity(0.35), EntryOnboardingStyle.canvasBottom],
                            center: .center,
                            startRadius: 10,
                            endRadius: 240
                        ))
                )
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(LinearGradient(colors: [EntryOnboardingStyle.purpleSoft.opacity(0.6), EntryOnboardingStyle.mint.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                )
                .overlay(alignment: .bottom) {
                    Label("Drag to look around", systemImage: "hand.draw")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.black.opacity(0.35)))
                        .padding(.bottom, 12)
                        .allowsHitTesting(false)
                }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                measurement("Eye spacing", landmarks.eyeSpacing, FaceMeshLandmarkMapView.eyeColor)
                measurement("Face width", landmarks.cheekWidth, FaceMeshLandmarkMapView.cheekColor)
                measurement("Jaw width", landmarks.jawWidth, FaceMeshLandmarkMapView.jawColor)
                measurement("Face length", landmarks.faceLength, FaceMeshLandmarkMapView.noseColor)
            }

            if landmarks.cheekWidth > 0 {
                HStack(spacing: 12) {
                    Image(systemName: "ruler")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(EntryOnboardingStyle.purple.opacity(0.18)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Jaw is \(Int((landmarks.jawWidth / landmarks.cheekWidth * 100).rounded()))% of your face width")
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("A proportion I can track as your routine goes on.")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(EntryOnboardingStyle.mutedText)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(EntryOnboardingStyle.panelStrong))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(EntryOnboardingStyle.panelStroke, lineWidth: 1))
            }

            Text("Points are estimated from the shape of Apple’s fitted face mesh, so treat measurements as approximate. The mesh stays on this phone and is discarded when you leave.")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.42))
                .fixedSize(horizontal: false, vertical: true)

            Button {
                EntryOnboardingHaptics.advance()
                onContinue()
            } label: {
                EntryOnboardingPrimaryButtonLabel(title: "Continue", isActive: true, progress: 1)
            }
            .buttonStyle(EntryOnboardingTactileButtonStyle())
            .accessibilityIdentifier("face-mesh-continue")

            Button("Scan again") {
                EntryOnboardingHaptics.tap()
                showingScan = true
            }
            .font(.system(size: 15, weight: .bold, design: .rounded))
            .foregroundStyle(.white.opacity(0.75))
            .frame(maxWidth: .infinity, minHeight: 44)
        }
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
                    .font(.system(size: 28, weight: .black, design: .rounded))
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
}
