//
//  EntryFaceScanOnboardingPage.swift
//  AIscend
//

import AVFoundation
import PhotosUI
import SwiftUI
import UIKit
import Vision

struct EntryFaceScanOnboardingPage: View {
    let onComplete: () -> Void

    @StateObject private var scanner = EntryHeadScanCameraModel()
    @State private var hasStartedScan = false
    @State private var scanSweep = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var uploadedPreview: UIImage?
    @State private var isProcessingUploadedPhoto = false
    @State private var isImportingPhoto = false
    @State private var uploadedPhotoIsReady = false
    @State private var importErrorMessage: String?
    @State private var uploadedProcessingTask: Task<Void, Never>?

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

            Task {
                await importUploadedPhoto(from: item)
            }
        }
        .onDisappear {
            uploadedProcessingTask?.cancel()
            uploadedProcessingTask = nil
            isProcessingUploadedPhoto = false
            uploadedPhotoIsReady = false
            scanner.stop()
        }
    }

    private var preflightPage: some View {
        EntryOnboardingPageContainer(
            title: "Start your head scan",
            subtitle: "Use the guided camera scan first. If you already have a clear front-facing photo, upload it underneath."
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
                        Text("Head scan")
                            .font(.system(size: 24, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)

                        Text("Camera guidance runs on device and keeps your face centered for the routine build.")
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
                Button {
                    EntryOnboardingHaptics.advance()
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                        hasStartedScan = true
                    }
                    scanner.start()
                    startSweep()
                } label: {
                    EntryOnboardingPrimaryButtonLabel(
                        title: "Start head scan",
                        isActive: true,
                        progress: 0.92
                    )
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())

                uploadPhotoButton(
                    title: "Upload photo instead",
                    symbol: "photo.on.rectangle.angled",
                    isPrimary: false
                )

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
                    Text(importErrorMessage)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.72))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var uploadedPhotoProcessingExperience: some View {
        GeometryReader { geometry in
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Processing photo")
                        .font(.system(size: 32, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .minimumScaleFactor(0.82)

                    Text("AIScend is matching the uploaded frame to the head-scan format.")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                uploadedPhotoProcessingFrame
                    .frame(maxWidth: .infinity)
                    .aspectRatio(3.0 / 4.0, contentMode: .fit)

                EntryScanCueRow(
                    symbol: "sparkles",
                    title: "Reading face position, lighting, and routine baseline..."
                )

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, max(geometry.safeAreaInsets.bottom, 14))
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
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
                    .frame(width: 214, height: 282)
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
                    .frame(width: 248, height: 5)
                    .offset(y: scanSweep ? 132 : -132)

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
                    Text("Submit your head scan")
                        .font(.system(size: 32, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .minimumScaleFactor(0.82)

                    Text("Review the uploaded frame, then submit it to generate your starter plan.")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                uploadedPhotoSubmitFrame
                    .frame(maxWidth: .infinity)
                    .aspectRatio(3.0 / 4.0, contentMode: .fit)

                EntryScanCueRow(
                    symbol: "checkmark.seal.fill",
                    title: "Photo aligned. Submit when you are ready."
                )

                VStack(spacing: 12) {
                    Button {
                        submitHeadScan()
                    } label: {
                        EntryOnboardingPrimaryButtonLabel(
                            title: "Submit head scan",
                            isActive: true,
                            progress: 0.96
                        )
                    }
                    .buttonStyle(EntryOnboardingTactileButtonStyle())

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

                VStack {
                    HStack {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 20, weight: .bold))

                        Text("Ready")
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

    private var fullScreenScanExperience: some View {
        GeometryReader { geometry in
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Scan your head")
                        .font(.system(size: 32, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .minimumScaleFactor(0.82)

                    Text("Use the front camera and slowly turn left, then right. AIScend uses Apple on-device face detection for this calibration.")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }

                scanCameraFrame
                    .frame(maxWidth: .infinity)
                    .aspectRatio(3.0 / 4.0, contentMode: .fit)
                    .frame(maxHeight: max(360, geometry.size.height * 0.58))

                scanProgressControls

                scanAction
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, max(geometry.safeAreaInsets.bottom, 14))
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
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
                EntryHeadScanCameraPreview(session: scanner.session)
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

            HStack(spacing: 10) {
                scanMarker(title: "Left", isActive: scanner.leftSideCaptured)
                scanMarker(title: "Face", isActive: scanner.faceIsVisible)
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
                    isActive: true,
                    progress: 0.96
                )
            }
            .buttonStyle(EntryOnboardingTactileButtonStyle())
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
                .frame(width: 214, height: 282)
                .shadow(color: EntryOnboardingStyle.purple.opacity(scanner.faceIsVisible ? 0.34 : 0), radius: 18)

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
                .frame(width: 238, height: 4)
                .offset(y: scanSweep ? 128 : -128)
                .opacity(scanner.status == .complete ? 0.15 : 0.95)

            VStack {
                HStack {
                    Image(systemName: "faceid")
                        .font(.system(size: 20, weight: .bold))
                    Text(scanner.progressLabel)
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

    private func importUploadedPhoto(from item: PhotosPickerItem) async {
        await MainActor.run {
            isImportingPhoto = true
            uploadedPhotoIsReady = false
            importErrorMessage = nil
        }

        do {
            guard
                let data = try await item.loadTransferable(type: Data.self),
                let image = UIImage(data: data)
            else {
                throw EntryHeadScanPhotoImportError.unavailable
            }

            await MainActor.run {
                uploadedPreview = image
                selectedPhotoItem = nil
                isImportingPhoto = false
                uploadedPhotoIsReady = false
                scanner.stop()
                EntryOnboardingHaptics.success()
                beginUploadedPhotoProcessing()
            }
        } catch {
            await MainActor.run {
                selectedPhotoItem = nil
                isImportingPhoto = false
                importErrorMessage = "That image could not be imported. Try a different photo."
                EntryOnboardingHaptics.warning()
            }
        }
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

        uploadedProcessingTask = Task {
            do {
                try await Task.sleep(nanoseconds: 2_200_000_000)
            } catch {
                return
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

    private func submitHeadScan() {
        uploadedProcessingTask?.cancel()
        uploadedProcessingTask = nil
        scanner.stop()
        EntryOnboardingHaptics.success()
        onComplete()
    }
}

private enum EntryHeadScanPhotoImportError: Error {
    case unavailable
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
    @Published var leftSideCaptured = false
    @Published var rightSideCaptured = false

    private let sessionQueue = DispatchQueue(label: "uk.co.aiscend.onboarding.head-scan.session")
    private let visionQueue = DispatchQueue(label: "uk.co.aiscend.onboarding.head-scan.vision")
    private var didConfigureSession = false
    private var lastObservationTime = Date.distantPast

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
            if !faceIsVisible {
                return "Place your face inside the frame."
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
        let completed = [faceIsVisible, leftSideCaptured, rightSideCaptured].filter { $0 }.count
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

    private func startSession() {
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
            let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
            let input = try? AVCaptureDeviceInput(device: camera),
            session.canAddInput(input)
        else {
            return false
        }

        session.addInput(input)

        let videoOutput = AVCaptureVideoDataOutput()
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        videoOutput.setSampleBufferDelegate(self, queue: visionQueue)

        guard session.canAddOutput(videoOutput) else {
            return false
        }

        session.addOutput(videoOutput)

        if let connection = videoOutput.connection(with: .video) {
            if connection.isVideoMirroringSupported {
                connection.isVideoMirrored = true
            }
        }

        didConfigureSession = true
        return true
    }

    private func markDenied() {
        status = .denied
    }

    private func handle(observation: VNFaceObservation?) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.status == .scanning else {
                return
            }

            guard let observation else {
                self.faceIsVisible = false
                return
            }

            if !self.faceIsVisible {
                EntryOnboardingHaptics.selection()
            }

            self.faceIsVisible = true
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
            let face = (request.results as? [VNFaceObservation])?.first
            self?.handle(observation: face)
        }

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            handle(observation: nil)
            return
        }

        let handler = VNImageRequestHandler(
            cvPixelBuffer: pixelBuffer,
            orientation: .leftMirrored,
            options: [:]
        )

        try? handler.perform([request])
    }
}

private struct EntryHeadScanCameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.videoPreviewLayer.session = session
        view.videoPreviewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.videoPreviewLayer.session = session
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

private struct EntryScanCueRow: View {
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
    EntryFaceScanOnboardingPage(onComplete: {})
        .background(Color.black)
}
