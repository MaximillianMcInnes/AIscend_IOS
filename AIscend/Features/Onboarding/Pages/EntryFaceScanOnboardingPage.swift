//
//  EntryFaceScanOnboardingPage.swift
//  AIscend
//

import AVFoundation
import CoreImage
import ImageIO
import Photos
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import Vision

struct EntryFaceScanOnboardingPage: View {
    @Environment(\.openURL) private var openURL

    let initialCapture: EntryFaceScanCapture?
    var backRequest: Int = 0
    var onInternalBackAvailabilityChanged: (Bool) -> Void = { _ in }
    var onSubmissionStarted: () -> Void = {}
    var onSubmissionFailed: () -> Void = {}
    /// Set when `initialCapture` was carried over from an earlier step (e.g. the symmetry
    /// baseline) so the review screen can say so instead of implying a fresh upload.
    var reusedCaptureNote: String? = nil
    let onComplete: (EntryFaceScanCapture) -> Void

    @StateObject private var scanner = EntryHeadScanCameraModel()
    @State private var hasStartedScan = false
    @State private var scanSweep = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var uploadedPreview: UIImage?
    @State private var uploadedImageData: Data?
    @State private var isProcessingUploadedPhoto = false
    @State private var isImportingPhoto = false
    @State private var uploadedPhotoIsReady = false
    @State private var importErrorMessage: String?
    @State private var photoImportTask: Task<Void, Never>?
    @State private var uploadedProcessingTask: Task<Void, Never>?
    @State private var showingCameraCapture = false
    @State private var showingPhotoLibrary = false
    @State private var cameraAlert: EntryHeadScanCameraAlert?
    @State private var isValidatingSubmission = false
    @State private var uploadStage = 0
    /// Cendi has finished looking the photo over on the "Tune your plan" step.
    @State private var cendiInspected = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let uploadStages = [
        "Finding your face",
        "Checking angle and lighting",
        "Matching the head-scan frame",
        "Reading your baseline"
    ]

    var body: some View {
        Group {
            if isProcessingUploadedPhoto {
                uploadedPhotoProcessingExperience
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else if uploadedPhotoIsReady {
                uploadedPhotoSubmitExperience
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else if hasStartedScan {
                fullScreenScanExperience
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                preflightPage
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.46, dampingFraction: 0.86), value: hasStartedScan)
        .animation(.spring(response: 0.46, dampingFraction: 0.86), value: isProcessingUploadedPhoto)
        .animation(.spring(response: 0.46, dampingFraction: 0.86), value: uploadedPhotoIsReady)
        .onChange(of: selectedPhotoItem) { _, item in
            guard let item else {
                return
            }

            photoImportTask?.cancel()
            photoImportTask = Task {
                await importUploadedPhoto(from: item)
            }
        }
        .fullScreenCover(isPresented: $showingCameraCapture) {
            AIscendEditedCameraPicker(
                preferredCameraDevice: .front,
                guide: .front,
                onImagePicked: { image in
                    showingCameraCapture = false
                    importCapturedPhoto(image)
                },
                onCancel: {
                    showingCameraCapture = false
                }
            )
            .ignoresSafeArea()
        }
        .photosPicker(
            isPresented: $showingPhotoLibrary,
            selection: $selectedPhotoItem,
            matching: .images
        )
        .alert(item: $cameraAlert) { alert in
            switch alert {
            case .unavailable:
                return Alert(
                    title: Text(alert.title),
                    message: Text(alert.message),
                    dismissButton: .default(Text("Upload Photo")) {
                        openPhotoLibrary()
                    }
                )
            case .denied:
                return Alert(
                    title: Text(alert.title),
                    message: Text(alert.message),
                    primaryButton: .default(Text("Upload Photo")) {
                        openPhotoLibrary()
                    },
                    secondaryButton: .default(Text("Settings")) {
                        openAppSettings()
                    }
                )
            }
        }
        .onAppear {
            restoreInitialCaptureIfNeeded()
            onInternalBackAvailabilityChanged(canNavigateBackInternally)
        }
        .onChange(of: canNavigateBackInternally) { _, isAvailable in
            onInternalBackAvailabilityChanged(isAvailable)
        }
        .onChange(of: backRequest) { _, _ in
            guard canNavigateBackInternally else {
                return
            }

            returnToFaceUploadOptions()
        }
        .onDisappear {
            photoImportTask?.cancel()
            photoImportTask = nil
            uploadedProcessingTask?.cancel()
            uploadedProcessingTask = nil
            isProcessingUploadedPhoto = false
            uploadedPhotoIsReady = false
            scanner.stop()
            onInternalBackAvailabilityChanged(false)
        }
    }

    private var canNavigateBackInternally: Bool {
        isImportingPhoto || isProcessingUploadedPhoto || uploadedPhotoIsReady || hasStartedScan
    }

    private var preflightPage: some View {
        EntryOnboardingPageContainer(
            title: "Upload your face",
            subtitle: "Upload or take a clear, front-facing photo for your optional Best Self preview."
        ) {
            VStack(spacing: 20) {
                preflightChoice
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private var preflightChoice: some View {
        VStack(spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                EntryOnboardingStyle.panelStrong,
                                EntryOnboardingStyle.purple.opacity(0.13)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                VStack(spacing: 18) {
                    Image(systemName: "faceid")
                        .font(.system(size: 58, weight: .bold))
                        .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                        .frame(width: 108, height: 108)
                        .background(Circle().fill(EntryOnboardingStyle.purple.opacity(0.16)))
                        .overlay(Circle().stroke(Color.white.opacity(0.10), lineWidth: 1))

                    VStack(spacing: 10) {
                        Text("Face photo")
                            .font(.system(size: 24, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)

                        Text("Choose one clear image from your library, or take a new photo with the camera.")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundStyle(EntryOnboardingStyle.mutedText)
                            .multilineTextAlignment(.center)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(24)
            }
            .frame(height: 286)
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )

            VStack(spacing: 12) {
                EntryFaceScanGuidancePanel()

                uploadPhotoButton(
                    title: "Upload your face",
                    symbol: "photo.on.rectangle.angled",
                    isPrimary: true
                )

                cameraCaptureButton

                if isImportingPhoto {
                    HStack(spacing: 10) {
                        SwiftUI.ProgressView()
                            .tint(.white)

                        Text("Importing image")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(EntryOnboardingStyle.mutedText)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 24)
                } else if let importErrorMessage {
                    EntryFacePhotoRecoveryCallout(message: importErrorMessage)
                }
            }
        }
    }

    private var uploadedPhotoProcessingExperience: some View {
        GeometryReader { geometry in
            let imageHeight = min(geometry.size.height * 0.56, 440)
            let imageWidth = min(geometry.size.width - 44, imageHeight * 0.75)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Processing photo")
                            .font(.system(size: 30, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .minimumScaleFactor(0.78)

                        Text("AIscend is matching the uploaded frame to the head-scan format.")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundStyle(EntryOnboardingStyle.mutedText)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    uploadedPhotoProcessingFrame
                        .frame(width: imageWidth, height: imageHeight)
                        .frame(maxWidth: .infinity, alignment: .center)

                    FaceScanStageList(titles: uploadStages, activeIndex: uploadStage)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 6)
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, max(geometry.safeAreaInsets.bottom, 14))
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
                .frame(minHeight: geometry.size.height, alignment: .center)
            }
        }
    }

    @ViewBuilder
    private var uploadedPhotoProcessingFrame: some View {
        if let uploadedPreview {
            ZStack {
                Image(uiImage: uploadedPreview)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()

                LinearGradient(
                    colors: [
                        .clear,
                        Color.black.opacity(0.12),
                        Color.black.opacity(0.62)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.86), lineWidth: 3)
                    .frame(width: 184, height: 244)
                    .shadow(color: EntryOnboardingStyle.purple.opacity(0.34), radius: 18)

                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                .clear,
                                EntryOnboardingStyle.purpleSoft.opacity(0.9),
                                .clear
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: 220, height: 5)
                    .offset(y: scanSweep ? 114 : -114)

                VStack {
                    HStack {
                        Image(systemName: "faceid")
                            .font(.system(size: 20, weight: .bold))

                        Text("Scanning")
                            .font(.system(size: 16, weight: .black, design: .rounded))

                        Spacer()
                    }
                    .foregroundStyle(.white)
                    .padding(14)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.black.opacity(0.34))
                            .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
                    )
                    .padding(16)

                    Spacer()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            )
        }
    }

    private var uploadedPhotoSubmitExperience: some View {
        GeometryReader { geometry in
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Tune your plan")
                        .font(.system(size: 32, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .minimumScaleFactor(0.82)

                    Text(reusedCaptureNote ?? "Cendi looks your photo over, then tunes your starter plan around it.")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                uploadedPhotoSubmitFrame
                    .aspectRatio(3.0 / 4.0, contentMode: .fit)
                    .frame(maxWidth: .infinity, alignment: .center)

                HStack(alignment: .center, spacing: 10) {
                    CendiCharacter(
                        size: 64,
                        cue: CendiCue(.journey(.studyFace), then: .happiness, id: "tune-inspect"),
                        expression: cendiInspected ? .happiness : .curiosity,
                        showsHalo: false,
                        outfit: .peptide
                    )
                    .frame(width: 64, height: 64)

                    CendiBubble(
                        text: cendiInspected
                            ? "Clear face, even light. I can tune your plan with this."
                            : "Ooh, let me have a proper look…",
                        fontSize: 14
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)

                VStack(spacing: 12) {
                    Button {
                        submitHeadScan()
                    } label: {
                        EntryOnboardingPrimaryButtonLabel(
                            title: "Tune my plan",
                            isActive: cendiInspected && !isValidatingSubmission,
                            progress: 0.96
                        )
                    }
                    .buttonStyle(EntryOnboardingTactileButtonStyle())
                    .disabled(!cendiInspected || isValidatingSubmission)

                    uploadPhotoButton(
                        title: "Choose another photo",
                        symbol: "photo.on.rectangle.angled",
                        isPrimary: false
                    )
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, max(geometry.safeAreaInsets.bottom, 14))
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
        }
        // Cendi looks the photo over first; a new photo restarts the look.
        .task(id: uploadedPreview.map { ObjectIdentifier($0) }) {
            guard !reduceMotion else {
                cendiInspected = true
                return
            }
            cendiInspected = false
            try? await Task.sleep(for: .seconds(2.8))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { cendiInspected = true }
            EntryOnboardingHaptics.success()
        }
    }

    /// A magnifier drifting over the photo while Cendi inspects it.
    private var inspectionLens: some View {
        TimelineView(.animation(paused: cendiInspected || reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.06))
                    Circle()
                        .stroke(EntryOnboardingStyle.mint.opacity(0.9), lineWidth: 2.5)
                    Image(systemName: "plus.magnifyingglass")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(EntryOnboardingStyle.mint)
                        .offset(x: 30, y: 30)
                }
                .frame(width: 84, height: 84)
                .shadow(color: EntryOnboardingStyle.mint.opacity(0.5), radius: 10)
                .position(
                    x: geo.size.width * (0.5 + 0.2 * sin(t * 1.7)),
                    y: geo.size.height * (0.42 + 0.12 * sin(t * 2.6))
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var uploadedPhotoSubmitFrame: some View {
        if let uploadedPreview {
            ZStack {
                Image(uiImage: uploadedPreview)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()

                LinearGradient(
                    colors: [
                        .clear,
                        Color.black.opacity(0.10),
                        Color.black.opacity(0.58)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.86), lineWidth: 3)
                    .frame(width: 214, height: 282)
                    .shadow(color: EntryOnboardingStyle.purple.opacity(0.34), radius: 18)

                if !cendiInspected {
                    inspectionLens
                        .transition(.opacity)
                }

                VStack {
                    HStack {
                        Image(systemName: cendiInspected ? "checkmark.seal.fill" : "eyeglasses")
                            .font(.system(size: 20, weight: .bold))

                        Text(cendiInspected ? "Checked by Cendi" : "Cendi is looking…")
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .contentTransition(.opacity)

                        Spacer()
                    }
                    .foregroundStyle(cendiInspected ? EntryOnboardingStyle.mint : .white)
                    .padding(14)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.black.opacity(0.34))
                            .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
                    )
                    .padding(16)

                    Spacer()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            )
        }
    }

    private var fullScreenScanExperience: some View {
        GeometryReader { geometry in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Scan your head")
                            .font(.system(size: 32, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .minimumScaleFactor(0.82)

                        Text("Use either camera and slowly turn left, then right. Face detection stays on-device during this calibration.")
                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                            .foregroundStyle(EntryOnboardingStyle.mutedText)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    scanCameraFrame
                        .frame(maxWidth: .infinity)
                        .aspectRatio(3.0 / 4.0, contentMode: .fit)
                        .frame(maxHeight: min(500, max(320, geometry.size.height * 0.60)))
                        .frame(maxWidth: .infinity, alignment: .center)

                    scanProgressControls

                    scanAction
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, max(geometry.safeAreaInsets.bottom, 14))
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .onChange(of: scanner.status) { _, status in
            if status == .complete {
                EntryOnboardingHaptics.success()
            }
        }
    }

    private var scanCameraFrame: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(Color.black.opacity(0.62))

            if scanner.status == .scanning || scanner.status == .complete {
                EntryHeadScanCameraPreview(
                    session: scanner.session,
                    isMirrored: scanner.cameraPosition == .front
                )
                    .aiscendReplayMask()
                    .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                    .overlay(cameraOverlay)
            } else {
                scanPlaceholder
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(scanner.faceIsVisible ? EntryOnboardingStyle.purpleSoft.opacity(0.7) : Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    private var scanProgressControls: some View {
        VStack(spacing: 12) {
            EntryScanCueRow(
                symbol: scanner.faceIsVisible ? "face.smiling.fill" : "camera.viewfinder",
                title: scanner.guidanceText
            )

            if let importErrorMessage {
                EntryFacePhotoRecoveryCallout(message: importErrorMessage)
            }

            HStack(spacing: 10) {
                scanMarker(title: "Left", isActive: scanner.leftSideCaptured)
                scanMarker(title: "Photo", isActive: scanner.centerFaceCaptured)
                scanMarker(title: "Right", isActive: scanner.rightSideCaptured)
            }
        }
    }

    @ViewBuilder
    private var scanAction: some View {
        if scanner.status == .complete {
            Button {
                submitHeadScan()
            } label: {
                EntryOnboardingPrimaryButtonLabel(
                    title: "Submit head scan",
                    isActive: !isValidatingSubmission,
                    progress: 0.96
                )
            }
            .buttonStyle(EntryOnboardingTactileButtonStyle())
            .disabled(isValidatingSubmission)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if scanner.status == .denied || scanner.status == .unavailable {
            uploadPhotoButton(
                title: "Upload photo instead",
                symbol: "photo.on.rectangle.angled",
                isPrimary: true
            )
        } else {
            uploadPhotoButton(
                title: "Upload photo instead",
                symbol: "photo.on.rectangle.angled",
                isPrimary: false
            )
        }
    }

    private var cameraOverlay: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)

            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(EntryOnboardingStyle.purpleSoft.opacity(scanner.faceIsVisible ? 0.95 : 0.34), lineWidth: 3)
                .frame(width: 178, height: 236)
                .shadow(color: EntryOnboardingStyle.purple.opacity(scanner.faceIsVisible ? 0.34 : 0), radius: 18)

            EntryHeadScanLargestFaceOverlay(boundingBox: scanner.primaryFaceBoundingBox)

            EntryHeadScanDepthReticle(isLocked: scanner.centerFaceCaptured)
                .frame(width: 204, height: 258)
                .opacity(scanner.status == .complete ? 0.74 : 1)

            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            .clear,
                            EntryOnboardingStyle.purpleSoft.opacity(0.82),
                            .clear
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: 194, height: 3)
                .offset(y: scanSweep ? 105 : -105)
                .opacity(scanner.status == .complete ? 0.15 : 0.95)

            VStack {
                HStack {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(scanner.faceCount == 1 ? Color.green : Color.orange)
                            .frame(width: 8, height: 8)
                        Text(scanner.detectionLabel)
                            .font(.system(size: 13, weight: .black, design: .rounded))
                    }
                    Spacer()

                    Text(scanner.progressLabel)
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .foregroundStyle(scanner.centerFaceCaptured ? Color.black : Color.white)
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(
                            Capsule(style: .continuous)
                                .fill(scanner.centerFaceCaptured ? EntryOnboardingStyle.purpleSoft : Color.white.opacity(0.12))
                        )

                    if scanner.canSwitchCamera && scanner.status != .complete {
                        Button {
                            scanner.switchCamera()
                        } label: {
                            Image(systemName: "arrow.triangle.2.circlepath.camera.fill")
                                .font(.system(size: 17, weight: .bold))
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(Color.white.opacity(0.12)))
                                .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(scanner.isSwitchingCamera)
                        .opacity(scanner.isSwitchingCamera ? 0.55 : 1)
                        .accessibilityLabel(scanner.cameraPosition == .front ? "Switch to back camera" : "Switch to front camera")
                    }
                }
                .foregroundStyle(.white)
                .padding(.leading, 14)
                .padding(.trailing, 8)
                .frame(height: 54)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.black.opacity(0.34))
                        .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
                )
                .padding(16)

                Spacer()
            }
        }
    }

    private var scanPlaceholder: some View {
        VStack(spacing: 16) {
            Image(systemName: scanner.status == .denied ? "camera.fill.badge.ellipsis" : "camera.viewfinder")
                .font(.system(size: 52, weight: .bold))
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)

            Text(scanner.guidanceText)
                .font(.system(size: 19, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .padding(.horizontal, 20)

            if scanner.status == .denied || scanner.status == .unavailable {
                Text("Upload a clear image to continue without camera access.")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func uploadPhotoButton(title: String, symbol: String, isPrimary: Bool) -> some View {
        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .bold))

                Text(title)
                    .font(.system(size: 18, weight: .heavy, design: .rounded))

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .black))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(
                Capsule(style: .continuous)
                    .fill(isPrimary ? EntryOnboardingStyle.purple.opacity(0.30) : Color.white.opacity(0.08))
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(isPrimary ? EntryOnboardingStyle.purpleSoft.opacity(0.52) : Color.white.opacity(0.10), lineWidth: 1)
            )
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
        .disabled(isImportingPhoto)
        .opacity(isImportingPhoto ? 0.62 : 1)
    }

    private var cameraCaptureButton: some View {
        Button {
            startCameraCapture()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "camera.fill")
                    .font(.system(size: 19, weight: .bold))

                Text("Take a photo instead")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .black))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(Capsule(style: .continuous).fill(Color.white.opacity(0.08)))
            .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
    }

    private func scanMarker(title: String, isActive: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 16, weight: .bold))

            Text(title)
                .font(.system(size: 14, weight: .black, design: .rounded))
        }
        .foregroundStyle(isActive ? .black : .white.opacity(0.72))
        .frame(maxWidth: .infinity)
        .frame(height: 42)
        .background(
            Capsule(style: .continuous)
                .fill(isActive ? EntryOnboardingStyle.purpleSoft : Color.white.opacity(0.09))
        )
        .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
        .animation(.smooth(duration: 0.22), value: isActive)
    }

    private func startSweep() {
        scanSweep = false
        withAnimation(.linear(duration: 1.75).repeatForever(autoreverses: true)) {
            scanSweep = true
        }
    }

    private func restoreInitialCaptureIfNeeded() {
        guard let initialCapture, uploadedPreview == nil, uploadedImageData == nil else {
            return
        }

        uploadedPreview = initialCapture.image
        uploadedImageData = initialCapture.imageData
        uploadedPhotoIsReady = true
        isProcessingUploadedPhoto = false
        hasStartedScan = false
    }

    private func importUploadedPhoto(from item: PhotosPickerItem) async {
        await MainActor.run {
            isImportingPhoto = true
            uploadedPhotoIsReady = false
            importErrorMessage = nil
        }

        do {
            try EntryHeadScanImageValidator.validateSupportedContentTypes(item.supportedContentTypes)

            let data = try await EntryHeadScanPhotoImportLoader.bestAvailableImageData(from: item)
            try Task.checkCancellation()

            try EntryHeadScanImageValidator.validateRawImageData(data)

            guard let prepared = await UIImage.aiscendPreparedScanImage(from: data) else {
                throw EntryHeadScanPhotoImportError.unavailable
            }
            try Task.checkCancellation()

            try EntryHeadScanImageValidator.validateImageDimensions(prepared.image.size)
            try EntryHeadScanImageValidator.validatePreparedJPEGData(prepared.data)
            try await validateFaceForImportedPhoto(prepared.image)
            try Task.checkCancellation()

            await MainActor.run {
                uploadedPreview = prepared.image
                uploadedImageData = prepared.data
                selectedPhotoItem = nil
                isImportingPhoto = false
                uploadedPhotoIsReady = false
                scanner.stop()
                EntryOnboardingHaptics.success()
                AnalyticsManager.logRaw("image_reuploaded", parameters: ["source": "entry_onboarding_best_version"])
                beginUploadedPhotoProcessing()
            }
        } catch is CancellationError {
            await MainActor.run {
                selectedPhotoItem = nil
                isImportingPhoto = false
            }
        } catch {
            await MainActor.run {
                selectedPhotoItem = nil
                isImportingPhoto = false
                importErrorMessage = userFacingHeadScanImportMessage(for: error)
                EntryOnboardingHaptics.warning()
            }
        }
    }

    private func importCapturedPhoto(_ image: UIImage) {
        photoImportTask?.cancel()
        isImportingPhoto = true
        importErrorMessage = nil

        photoImportTask = Task {
            guard let prepared = await Task.detached(priority: .userInitiated, operation: {
                image.aiscendPreparedScanImage()
            }).value else {
                await MainActor.run {
                    isImportingPhoto = false
                    importErrorMessage = "That image could not be prepared. Try another photo."
                    EntryOnboardingHaptics.warning()
                }
                return
            }

            guard !Task.isCancelled else {
                return
            }

            do {
                try EntryHeadScanImageValidator.validateImageDimensions(prepared.image.size)
                try EntryHeadScanImageValidator.validatePreparedJPEGData(prepared.data)
                try await validateFaceForImportedPhoto(prepared.image)
                try Task.checkCancellation()
            } catch is CancellationError {
                return
            } catch {
                await MainActor.run {
                    isImportingPhoto = false
                    importErrorMessage = userFacingHeadScanImportMessage(for: error)
                    EntryOnboardingHaptics.warning()
                }
                return
            }

            await MainActor.run {
                uploadedPreview = prepared.image
                uploadedImageData = prepared.data
                isImportingPhoto = false
                uploadedPhotoIsReady = false
                scanner.stop()
                EntryOnboardingHaptics.success()
                AnalyticsManager.logRaw("image_recaptured", parameters: ["source": "entry_onboarding_best_version"])
                beginUploadedPhotoProcessing()
            }
        }
    }

    private func validateFaceForImportedPhoto(_ image: UIImage) async throws {
        let result = try await FaceVerificationService.validateExactlyOneFace(in: image)
        guard result.isValid else {
            throw EntryHeadScanPhotoValidationError.faceValidation(result.errorMessage ?? FaceVerificationUserMessage.unreadableImage)
        }
    }

    private func userFacingHeadScanImportMessage(for error: Error) -> String {
        if let validationError = error as? EntryHeadScanPhotoValidationError {
            return validationError.localizedDescription
        }

        if let importError = error as? EntryHeadScanPhotoImportError {
            return importError.localizedDescription
        }

        if let faceError = error as? FaceVerificationError {
            return faceError.localizedDescription
        }

        let message = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowercased = message.lowercased()

        if lowercased.contains("inference context")
            || lowercased.contains("vision")
            || lowercased.contains("vn")
            || lowercased.contains("coreimage") {
            return FaceVerificationUserMessage.unreadableImage
        }

        return message.isEmpty ? "That image could not be imported. Try a different photo." : message
    }

    private func startCameraCapture() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            EntryOnboardingHaptics.warning()
            cameraAlert = .unavailable
            return
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            beginLiveHeadScan()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    if granted {
                        beginLiveHeadScan()
                    } else {
                        EntryOnboardingHaptics.warning()
                        cameraAlert = .denied
                    }
                }
            }
        case .denied, .restricted:
            EntryOnboardingHaptics.warning()
            cameraAlert = .denied
        @unknown default:
            EntryOnboardingHaptics.warning()
            cameraAlert = .unavailable
        }
    }

    private func openPhotoLibrary() {
        selectedPhotoItem = nil
        showingPhotoLibrary = true
    }

    private func beginLiveHeadScan() {
        uploadedProcessingTask?.cancel()
        uploadedProcessingTask = nil
        selectedPhotoItem = nil
        uploadedPreview = nil
        uploadedImageData = nil
        uploadedPhotoIsReady = false
        isProcessingUploadedPhoto = false
        importErrorMessage = nil

        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
            hasStartedScan = true
        }

        startSweep()
        scanner.start()
    }

    private func beginUploadedPhotoProcessing() {
        uploadedProcessingTask?.cancel()
        scanner.stop()
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
            hasStartedScan = false
            isProcessingUploadedPhoto = true
            uploadedPhotoIsReady = false
        }
        startSweep()

        uploadStage = 0
        uploadedProcessingTask = Task {
            // ~5 s, ticking through the stages so the wait reads as real work.
            for stage in 1...uploadStages.count {
                do {
                    try await Task.sleep(for: .seconds(1.25))
                } catch {
                    return
                }
                guard stage < uploadStages.count else { break }
                await MainActor.run {
                    withAnimation(.easeOut(duration: 0.22)) { uploadStage = stage }
                    EntryOnboardingHaptics.selection()
                }
            }

            await MainActor.run {
                guard isProcessingUploadedPhoto, !Task.isCancelled else {
                    return
                }

                uploadedProcessingTask = nil
                EntryOnboardingHaptics.success()
                withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                    isProcessingUploadedPhoto = false
                    uploadedPhotoIsReady = true
                }
            }
        }
    }

    private func returnToFaceUploadOptions() {
        photoImportTask?.cancel()
        photoImportTask = nil
        uploadedProcessingTask?.cancel()
        uploadedProcessingTask = nil
        scanner.stop()
        selectedPhotoItem = nil
        uploadedPreview = nil
        uploadedImageData = nil
        importErrorMessage = nil
        isImportingPhoto = false
        isValidatingSubmission = false

        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
            hasStartedScan = false
            isProcessingUploadedPhoto = false
            uploadedPhotoIsReady = false
        }
    }

    private func submitHeadScan() {
        guard !isValidatingSubmission else {
            return
        }

        let preview = uploadedPreview ?? scanner.capturedPreview
        let imageData = uploadedImageData ?? scanner.capturedImageData

        guard let preview, let imageData else {
            EntryOnboardingHaptics.warning()
            importErrorMessage = "Keep your face in frame until AIscend snaps the scan photo."
            return
        }

        isValidatingSubmission = true
        importErrorMessage = nil
        onSubmissionStarted()

        Task { @MainActor in
            do {
                let validation = try await FaceVerificationService.validateExactlyOneFace(in: preview)
                guard validation.isValid else {
                    throw EntryHeadScanPhotoValidationError.faceValidation(
                        validation.errorMessage ?? FaceVerificationUserMessage.unreadableImage
                    )
                }

                uploadedProcessingTask?.cancel()
                uploadedProcessingTask = nil
                scanner.stop()
                isValidatingSubmission = false
                // The tuning screen that covers this plays the finish once its ring fills.
                onComplete(EntryFaceScanCapture(image: preview, imageData: imageData))
            } catch {
                isValidatingSubmission = false
                importErrorMessage = userFacingHeadScanImportMessage(for: error)
                onSubmissionFailed()
                EntryOnboardingHaptics.warning()
            }
        }
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else {
            return
        }

        openURL(url)
    }
}

struct EntryFaceScanCapture {
    let image: UIImage
    let imageData: Data
}

private struct EntryFaceScanGuidancePanel: View {
    private let items = [
        ("1 person", "person.fill.checkmark"),
        ("Face centred", "viewfinder"),
        ("Good lighting", "sun.max.fill"),
        ("No sunglasses", "eyeglasses"),
        ("Look forward", "eye.fill")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("Photo checklist")
                    .font(.system(size: 15, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
                // Shows the pose: face front, a slow turn each way, back to centre.
                CendiCharacter(size: 54, cue: CendiCue(.demonstrateScan, id: "checklist"), showsHalo: false)
                    .frame(width: 54, height: 30)
                    .accessibilityHidden(true)
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(items, id: \.0) { item in
                    HStack(spacing: 8) {
                        Image(systemName: item.1)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(EntryOnboardingStyle.purple.opacity(0.14)))

                        Text(item.0)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.78))
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)

                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(EntryOnboardingStyle.panelStrong)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}

private struct EntryFacePhotoRecoveryCallout: View {
    let message: String

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        EntryOnboardingStyle.purpleSoft,
                        style: StrokeStyle(lineWidth: 1.5, dash: [5, 3])
                    )
                // After a failed photo: reassure first, about the photo, never the face.
                CendiCharacter(size: 46, cue: CendiCue(.reassure, id: message), showsHalo: false)
            }
            .frame(width: 62, height: 76)

            VStack(alignment: .leading, spacing: 5) {
                Text("Use a clearer front photo")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(message)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Straight on · one face · even light · no blur")
                    .font(.caption2.bold())
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16).fill(EntryOnboardingStyle.panelStrong))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08)))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Clear front photo example. \(message). Straight on, one face, even light, no blur.")
    }
}

private enum EntryHeadScanPhotoImportError: LocalizedError {
    case unavailable
    case loadingFailed(Error)

    var errorDescription: String? {
        switch self {
        case .unavailable:
            return "That image could not be imported. Try a different photo."
        case .loadingFailed(let error):
            let message = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            return message.isEmpty ? "That image could not be imported. Try a different photo." : message
        }
    }
}

private enum EntryHeadScanPhotoImportLoader {
    static func bestAvailableImageData(from item: PhotosPickerItem) async throws -> Data {
        var capturedError: Error?

        if let localIdentifier = item.itemIdentifier {
            do {
                if let data = try await photoLibraryData(for: localIdentifier) {
                    return data
                }
            } catch {
                capturedError = error
            }
        }

        do {
            if let data = try await item.loadTransferable(type: Data.self) {
                return data
            }
        } catch {
            capturedError = capturedError ?? error
        }

        if let capturedError {
            throw EntryHeadScanPhotoImportError.loadingFailed(capturedError)
        }

        throw EntryHeadScanPhotoImportError.unavailable
    }

    private static func photoLibraryData(for localIdentifier: String) async throws -> Data? {
        let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: [localIdentifier], options: nil)

        guard let asset = fetchResult.firstObject else {
            return nil
        }

        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .none
        options.version = .current

        return try await withCheckedThrowingContinuation { continuation in
            var didResume = false

            func resume(_ result: Result<Data?, Error>) {
                guard !didResume else { return }
                didResume = true

                switch result {
                case .success(let data):
                    continuation.resume(returning: data)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }

            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, info in
                if let isCancelled = info?[PHImageCancelledKey] as? Bool, isCancelled {
                    resume(.failure(EntryHeadScanPhotoImportError.unavailable))
                    return
                }

                if let error = info?[PHImageErrorKey] as? Error {
                    resume(.failure(error))
                    return
                }

                if let isDegraded = info?[PHImageResultIsDegradedKey] as? Bool, isDegraded, data == nil {
                    return
                }

                resume(.success(data))
            }
        }
    }
}

private enum EntryHeadScanImageValidator {
    private static let maximumRawImageByteCount = 25_000_000
    private static let maximumPreparedJPEGByteCount = 5_000_000
    private static let minimumPreparedJPEGByteCount = 18_000
    private static let minimumPixelDimension: CGFloat = 420
    private static let acceptedTypeIdentifiers = [
        "public.jpeg",
        "public.png",
        "public.heic",
        "public.heif"
    ]

    private static var acceptedTypes: [UTType] {
        acceptedTypeIdentifiers.compactMap(UTType.init)
    }

    static func validateSupportedContentTypes(_ contentTypes: [UTType]) throws {
        guard !contentTypes.isEmpty else {
            return
        }

        let isAccepted = contentTypes.contains { contentType in
            acceptedTypes.contains { acceptedType in
                contentType.conforms(to: acceptedType) || acceptedType.conforms(to: contentType)
            }
        }

        guard isAccepted else {
            throw EntryHeadScanPhotoValidationError.unsupportedType
        }
    }

    static func validateRawImageData(_ data: Data) throws {
        guard data.count <= maximumRawImageByteCount else {
            throw EntryHeadScanPhotoValidationError.fileTooLarge
        }
    }

    static func validateImageDimensions(_ size: CGSize) throws {
        guard min(size.width, size.height) >= minimumPixelDimension else {
            throw EntryHeadScanPhotoValidationError.imageTooSmall
        }
    }

    static func validatePreparedJPEGData(_ data: Data) throws {
        guard data.count >= minimumPreparedJPEGByteCount else {
            throw EntryHeadScanPhotoValidationError.fileTooSmall
        }

        guard data.count <= maximumPreparedJPEGByteCount else {
            throw EntryHeadScanPhotoValidationError.fileTooLarge
        }

        guard data.starts(with: [0xFF, 0xD8]) else {
            throw EntryHeadScanPhotoValidationError.unsupportedType
        }
    }
}

private enum EntryHeadScanPhotoValidationError: LocalizedError {
    case unsupportedType
    case fileTooLarge
    case fileTooSmall
    case imageTooSmall
    case faceValidation(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedType:
            "Use a JPEG, PNG, HEIC, or HEIF face photo."
        case .fileTooLarge:
            "That photo is too large. Choose a smaller image or retake it in AIscend."
        case .fileTooSmall:
            "That photo is too compressed to scan clearly. Retake it in better lighting or upload a higher-quality image."
        case .imageTooSmall:
            "That photo is too small for a reliable face preview. Retake it closer to the camera or upload a higher-resolution image."
        case .faceValidation(let message):
            message
        }
    }
}

private enum EntryHeadScanCameraAlert: Int, Identifiable {
    case unavailable
    case denied

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .unavailable:
            "Camera Unavailable"
        case .denied:
            "Camera Access Needed"
        }
    }

    var message: String {
        switch self {
        case .unavailable:
            "We can't access your camera right now. Let's try image upload."
        case .denied:
            "We can't access your camera right now. Let's try image upload."
        }
    }
}

private enum EntryHeadScanStatus: Equatable {
    case idle
    case requestingAccess
    case scanning
    case complete
    case denied
    case unavailable
}

private final class EntryHeadScanCameraModel: NSObject, ObservableObject {
    let session = AVCaptureSession()

    @Published var status: EntryHeadScanStatus = .idle
    @Published var faceIsVisible = false
    @Published var centerFaceCaptured = false
    @Published var leftSideCaptured = false
    @Published var rightSideCaptured = false
    @Published var capturedPreview: UIImage?
    @Published var capturedImageData: Data?
    @Published var faceCount = 0
    @Published var primaryFaceBoundingBox: CGRect?
    @Published var cameraPosition: AVCaptureDevice.Position = .front
    @Published var isSwitchingCamera = false

    private let sessionQueue = DispatchQueue(label: "uk.co.aiscend.onboarding.head-scan.session")
    private let visionQueue = DispatchQueue(label: "uk.co.aiscend.onboarding.head-scan.vision")
    private static let stillImageContext = CIContext()
    private let videoOutput = AVCaptureVideoDataOutput()
    private var didConfigureSession = false
    private var lastObservationTime = Date.distantPast
    private var hasCapturedFacePhoto = false
    private var visionOrientation: CGImagePropertyOrientation = .leftMirrored

    var canSwitchCamera: Bool {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) != nil
            && AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil
    }

    var detectionLabel: String {
        switch faceCount {
        case 1: "Face detected"
        case 2...: "Multiple faces"
        default: "Find your face"
        }
    }

    var guidanceText: String {
        switch status {
        case .idle:
            return "Ready when you are."
        case .requestingAccess:
            return "Waiting for camera permission..."
        case .denied:
            return "Camera access is off. You can enable it in Settings or skip this scan."
        case .unavailable:
            return "No front camera is available here. You can skip and keep going."
        case .complete:
            return "Head scan complete."
        case .scanning:
            if faceCount == 0 {
                return "Move your face into frame."
            }

            if faceCount > 1 {
                return "Only one face should be in frame."
            }

            if !centerFaceCaptured {
                return "Hold still. AIscend will snap the scan photo."
            }

            if !leftSideCaptured {
                return "Slowly turn your head left."
            }

            if !rightSideCaptured {
                return "Now slowly turn your head right."
            }

            return "Finishing scan..."
        }
    }

    var progressLabel: String {
        let completed = [centerFaceCaptured, leftSideCaptured, rightSideCaptured].filter { $0 }.count
        return "\(completed)/3"
    }

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            startSession()
        case .notDetermined:
            status = .requestingAccess
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self else {
                        return
                    }

                    granted ? self.startSession() : self.markDenied()
                }
            }
        case .denied, .restricted:
            markDenied()
        @unknown default:
            markDenied()
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else {
                return
            }

            self.session.stopRunning()
        }
    }

    func switchCamera() {
        guard canSwitchCamera, !isSwitchingCamera, status == .scanning else { return }
        isSwitchingCamera = true
        let requestedPosition: AVCaptureDevice.Position = cameraPosition == .front ? .back : .front

        sessionQueue.async { [weak self] in
            guard let self else { return }
            let switched = self.replaceCameraInput(with: requestedPosition)
            DispatchQueue.main.async {
                if switched {
                    self.cameraPosition = requestedPosition
                    self.resetScanState()
                }
                self.isSwitchingCamera = false
            }
        }
    }

    private func startSession() {
        resetScanState()
        status = .scanning

        sessionQueue.async { [weak self] in
            guard let self else {
                return
            }

            guard self.configureSessionIfNeeded() else {
                DispatchQueue.main.async {
                    self.status = .unavailable
                }
                return
            }

            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    private func configureSessionIfNeeded() -> Bool {
        guard !didConfigureSession else {
            return true
        }

        session.beginConfiguration()
        session.sessionPreset = .high
        defer {
            session.commitConfiguration()
        }

        guard
            let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: cameraPosition),
            let input = try? AVCaptureDeviceInput(device: camera),
            session.canAddInput(input)
        else {
            return false
        }

        session.addInput(input)

        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        videoOutput.setSampleBufferDelegate(self, queue: visionQueue)

        guard session.canAddOutput(videoOutput) else {
            return false
        }

        session.addOutput(videoOutput)

        updateVideoMirroring(for: cameraPosition)

        didConfigureSession = true
        return true
    }

    private func replaceCameraInput(with position: AVCaptureDevice.Position) -> Bool {
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
              let replacementInput = try? AVCaptureDeviceInput(device: camera) else {
            return false
        }

        let previousInput = session.inputs.compactMap { $0 as? AVCaptureDeviceInput }.first
        session.beginConfiguration()
        if let previousInput {
            session.removeInput(previousInput)
        }

        guard session.canAddInput(replacementInput) else {
            if let previousInput, session.canAddInput(previousInput) {
                session.addInput(previousInput)
            }
            session.commitConfiguration()
            return false
        }

        session.addInput(replacementInput)
        updateVideoMirroring(for: position)
        session.commitConfiguration()
        return true
    }

    private func updateVideoMirroring(for position: AVCaptureDevice.Position) {
        visionOrientation = position == .front ? .leftMirrored : .right
        if let connection = videoOutput.connection(with: .video), connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = position == .front
        }
    }

    private func markDenied() {
        status = .denied
    }

    private func resetScanState() {
        faceIsVisible = false
        centerFaceCaptured = false
        leftSideCaptured = false
        rightSideCaptured = false
        capturedPreview = nil
        capturedImageData = nil
        faceCount = 0
        primaryFaceBoundingBox = nil
        hasCapturedFacePhoto = false
        lastObservationTime = Date.distantPast
    }

    private func handle(observations: [VNFaceObservation], capturedPhoto: (image: UIImage, data: Data)?) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.status == .scanning else {
                return
            }

            self.faceCount = observations.count
            self.primaryFaceBoundingBox = FaceVerificationService.getLargestFace(observations)?.boundingBox

            guard observations.count == 1, let observation = observations.first else {
                self.faceIsVisible = false
                return
            }

            if !self.faceIsVisible {
                EntryOnboardingHaptics.selection()
            }

            self.faceIsVisible = true
            if !self.centerFaceCaptured, let capturedPhoto {
                self.centerFaceCaptured = true
                self.capturedPreview = capturedPhoto.image
                self.capturedImageData = capturedPhoto.data
                EntryOnboardingHaptics.advance()
            }

            let yaw = observation.yaw?.doubleValue ?? 0

            if yaw < -0.18, !self.leftSideCaptured {
                self.leftSideCaptured = true
                EntryOnboardingHaptics.advance()
            }

            if yaw > 0.18, !self.rightSideCaptured {
                self.rightSideCaptured = true
                EntryOnboardingHaptics.advance()
            }

            if self.leftSideCaptured && self.rightSideCaptured {
                self.status = .complete
                self.stop()
            }
        }
    }
}

extension EntryHeadScanCameraModel: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard Date().timeIntervalSince(lastObservationTime) > 0.14 else {
            return
        }

        lastObservationTime = Date()
        let request = VNDetectFaceRectanglesRequest { [weak self] request, _ in
            guard let self else {
                return
            }

            let observations = (request.results ?? []).compactMap { $0 as? VNFaceObservation }
            let capturedPhoto = self.captureStillImageIfNeeded(
                from: sampleBuffer,
                faceCount: observations.count
            )
            self.handle(observations: observations, capturedPhoto: capturedPhoto)
        }

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            handle(observations: [], capturedPhoto: nil)
            return
        }

        let handler = VNImageRequestHandler(
            cvPixelBuffer: pixelBuffer,
            orientation: visionOrientation,
            options: [:]
        )

        try? handler.perform([request])
    }

    private func captureStillImageIfNeeded(
        from sampleBuffer: CMSampleBuffer,
        faceCount: Int
    ) -> (image: UIImage, data: Data)? {
        guard faceCount == 1, !hasCapturedFacePhoto else {
            return nil
        }

        hasCapturedFacePhoto = true

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            hasCapturedFacePhoto = false
            return nil
        }

        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
            .oriented(visionOrientation)

        guard let cgImage = Self.stillImageContext.createCGImage(ciImage, from: ciImage.extent) else {
            hasCapturedFacePhoto = false
            return nil
        }

        let image = UIImage(cgImage: cgImage, scale: 1, orientation: .up)
        guard let prepared = image.aiscendPreparedScanImage() else {
            hasCapturedFacePhoto = false
            return nil
        }

        return (prepared.image, prepared.data)
    }
}

private struct EntryHeadScanLargestFaceOverlay: View {
    let boundingBox: CGRect?

    var body: some View {
        GeometryReader { proxy in
            if let rect = screenRect(in: proxy.size) {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.88), lineWidth: 2)
                    .frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
                    .shadow(color: EntryOnboardingStyle.purple.opacity(0.28), radius: 12)
                    .animation(.smooth(duration: 0.16), value: rect)
            }
        }
        .allowsHitTesting(false)
    }

    private func screenRect(in size: CGSize) -> CGRect? {
        guard let boundingBox, size.width > 0, size.height > 0 else {
            return nil
        }

        return CGRect(
            x: boundingBox.minX * size.width,
            y: (1.0 - boundingBox.maxY) * size.height,
            width: boundingBox.width * size.width,
            height: boundingBox.height * size.height
        )
    }
}

private struct EntryHeadScanDepthReticle: View {
    let isLocked: Bool

    private var activeColor: Color {
        isLocked ? EntryOnboardingStyle.purpleSoft : .white.opacity(0.72)
    }

    var body: some View {
        ZStack {
            Ellipse()
                .stroke(activeColor.opacity(0.72), lineWidth: 1.4)

            Ellipse()
                .stroke(activeColor.opacity(0.42), lineWidth: 1)
                .scaleEffect(x: 0.68, y: 1.0)

            Ellipse()
                .stroke(activeColor.opacity(0.26), style: StrokeStyle(lineWidth: 1, dash: [6, 9]))
                .scaleEffect(x: 1.08, y: 0.76)

            Rectangle()
                .fill(activeColor.opacity(0.22))
                .frame(width: 1, height: 276)

            Rectangle()
                .fill(activeColor.opacity(0.18))
                .frame(width: 220, height: 1)

            ForEach(0..<8, id: \.self) { index in
                Circle()
                    .fill(activeColor.opacity(isLocked ? 0.92 : 0.55))
                    .frame(width: isLocked ? 5 : 4, height: isLocked ? 5 : 4)
                    .offset(dotOffset(for: index))
            }
        }
        .shadow(color: EntryOnboardingStyle.purple.opacity(isLocked ? 0.36 : 0.12), radius: isLocked ? 16 : 8)
        .animation(.smooth(duration: 0.24), value: isLocked)
        .allowsHitTesting(false)
    }

    private func dotOffset(for index: Int) -> CGSize {
        let angle = (Double(index) / 8.0) * .pi * 2.0
        return CGSize(
            width: cos(angle) * 94,
            height: sin(angle) * 128
        )
    }
}

private struct EntryHeadScanCameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let isMirrored: Bool

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.videoPreviewLayer.session = session
        view.videoPreviewLayer.videoGravity = .resizeAspectFill
        updateMirroring(for: view.videoPreviewLayer)
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.videoPreviewLayer.session = session
        updateMirroring(for: uiView.videoPreviewLayer)
    }

    private func updateMirroring(for layer: AVCaptureVideoPreviewLayer) {
        guard let connection = layer.connection, connection.isVideoMirroringSupported else { return }
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = isMirrored
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass {
            AVCaptureVideoPreviewLayer.self
        }

        var videoPreviewLayer: AVCaptureVideoPreviewLayer {
            layer as! AVCaptureVideoPreviewLayer
        }
    }
}

struct EntryScanCueRow: View {
    let symbol: String
    let title: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                .frame(width: 38, height: 38)
                .background(Circle().fill(EntryOnboardingStyle.purple.opacity(0.13)))

            Text(title)
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(EntryOnboardingStyle.panelStrong)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.06), lineWidth: 1)
        )
    }
}

#Preview {
    EntryFaceScanOnboardingPage(initialCapture: nil, onComplete: { _ in })
        .background(Color.black)
}
