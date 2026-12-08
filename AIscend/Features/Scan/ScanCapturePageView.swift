//
//  ScanCapturePageView.swift
//  AIscend
//

import AVFoundation
import ImageIO
import Photos
import PhotosUI
import SwiftUI
import UIKit
import Vision

struct ScanCapturePageView: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let title: String
    let subtitle: String
    let image: UIImage?
    let symbol: String
    let guide: ScanCaptureGuide
    let buttonTitle: String
    let stepTitle: String
    var flowTitle: String = "Face Scan"
    var showsSideProfileStep: Bool = true
    var cropsPhotoToPortrait: Bool = true
    var validatesFaceOnImport: Bool = true
    var fitsPhotoInFrame: Bool = false
    var uploadEncoding: ScanPhotoUploadEncoding = .jpeg
    var showsTopBar: Bool = true
    let onBack: (() -> Void)?
    let onClose: () -> Void
    let onPickImage: (UIImage, Data) -> Void
    let onContinue: (() -> Void)?
    let continueTitle: String
    var isContinueEnabled: Bool = true
    let footnote: String?
    var onGuidedSideImage: ((UIImage, Data) -> Void)? = nil
    /// Off when the page sits inside a flow that already draws the canvas (onboarding).
    var showsBackdrop: Bool = true
    /// The Front/Side strip; pointless for single-photo flows.
    var showsProgressStrip: Bool = true

    @State private var pickerItem: PhotosPickerItem?
    @State private var isLoading = false
    @State private var showingCameraCapture = false
    @State private var showingPhotoLibrary = false
    @State private var cameraAlert: ScanPageCameraAlert?
    @State private var photoImportAlert: ScanPagePhotoImportAlert?
    @State private var cardAppeared = false
    @State private var importTask: Task<Void, Never>?
    @State private var importGeneration = 0

    private var canUseCamera: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if showsBackdrop {
                    AIscendBackdrop()
                    DashboardAmbientLayer()
                }

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        if showsTopBar {
                            topBar(topInset: geometry.safeAreaInsets.top)
                        }
                        if showsProgressStrip {
                            ScanCaptureProgressStrip(
                                stepTitle: stepTitle,
                                guide: guide,
                                isReady: image != nil,
                                showsSideProfileStep: showsSideProfileStep
                            )
                        }

                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                            ScanCaptureCendiHeader(title: title, subtitle: subtitle, guide: guide)

                            ScanCaptureHeroFrame(
                                image: image,
                                guide: guide,
                                symbol: symbol,
                                isLoading: isLoading,
                                fitsPhotoInFrame: fitsPhotoInFrame,
                                frameSize: heroFrameSize(in: geometry.size)
                            )

                            ScanCaptureGuidanceChips(guide: guide)

                            if let footnote, !footnote.isEmpty {
                                ScanCaptureInlineError(message: footnote)
                            }
                        }
                        .opacity(cardAppeared ? 1 : 0)
                        .offset(y: cardAppeared ? 0 : 14)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: cardAppeared)
                        .accessibilityElement(children: .contain)
                    }
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.bottom, AIscendTheme.Spacing.large)
                }
                // Pinned so the big photo frame never pushes the buttons below the fold.
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    ScanCaptureActionStack(
                        image: image,
                        buttonTitle: buttonTitle,
                        canUseCamera: canUseCamera,
                        pickerItem: $pickerItem,
                        onStartCamera: startCameraCapture,
                        onContinue: onContinue,
                        continueTitle: continueTitle,
                        isContinueEnabled: isContinueEnabled
                    )
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.top, AIscendTheme.Spacing.large)
                    .padding(.bottom, AIscendTheme.Spacing.small)
                    .background(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.deepPurpleBlack.opacity(0),
                                AIscendTheme.Colors.deepPurpleBlack.opacity(0.96)
                            ],
                            startPoint: .top,
                            endPoint: UnitPoint(x: 0.5, y: 0.35)
                        )
                        .ignoresSafeArea()
                    )
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            cardAppeared = false
            DispatchQueue.main.async {
                cardAppeared = true
            }
        }
        .fullScreenCover(isPresented: $showingCameraCapture) {
            ScanFaceGuidedCameraCaptureView(
                guide: guide,
                requiresGuidedTurns: onGuidedSideImage != nil,
                onSideImage: { side in
                    // PNG-encoding a 2000px frame takes long enough to hitch the
                    // camera UI, so prepare it off the main thread.
                    let encoding = uploadEncoding
                    Task {
                        let prepared = await Task.detached(priority: .userInitiated) {
                            side.aiscendPreparedScanImage(cropToPortrait: true, encoding: encoding)
                        }.value
                        if let prepared {
                            await MainActor.run { onGuidedSideImage?(prepared.image, prepared.data) }
                        }
                    }
                },
                onImagePicked: { image in
                    showingCameraCapture = false
                    importCapturedPhoto(image)
                },
                onCancel: {
                    showingCameraCapture = false
                },
                onCameraUnavailable: {
                    showingCameraCapture = false
                    AIscendHaptics.warning()
                    cameraAlert = .unavailable
                }
            )
            .ignoresSafeArea()
        }
        .photosPicker(
            isPresented: $showingPhotoLibrary,
            selection: $pickerItem,
            matching: .images,
            preferredItemEncoding: .compatible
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
        .alert(item: $photoImportAlert) { alert in
            Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                dismissButton: .default(Text("Got it"))
            )
        }
        .onChange(of: pickerItem) { _, newValue in
            importTask?.cancel()
            guard let newValue else { return }
            importGeneration += 1
            let generation = importGeneration
            importTask = Task {
                await importPhoto(from: newValue, generation: generation)
            }
        }
        .onDisappear {
            importTask?.cancel()
            importTask = nil
        }
    }

    private func topBar(topInset: CGFloat) -> some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Button(action: onBack ?? onClose) {
                ScanCaptureCircleIcon(symbol: "chevron.left")
            }
            .buttonStyle(.plain)
            .accessibilityLabel(onBack == nil ? "Close" : "Back")

            Spacer(minLength: 0)

            VStack(spacing: 2) {
                Text(flowTitle)
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(stepTitle)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
            }

            Spacer(minLength: 0)

            Button(action: onClose) {
                ScanCaptureCircleIcon(symbol: "xmark")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close face scan")
        }
        .padding(.top, AIscendTheme.Spacing.xSmall)
    }

    /// 3:4 portrait frame across the full card width, capped in height so most of it shows
    /// above the pinned buttons.
    private func heroFrameSize(in container: CGSize) -> CGSize {
        let ratio = ScanPhotoLayout.portraitAspectRatio
        let availableWidth = max(min(container.width - AIscendTheme.Spacing.screenInset * 2, 560), 120)
        let maxHeight = max(container.height * 0.58, 280)
        let width = min(availableWidth, maxHeight * ratio)
        return CGSize(width: width.rounded(.down), height: (width / ratio).rounded(.down))
    }

    private func importPhoto(from item: PhotosPickerItem, generation: Int) async {
        await MainActor.run {
            isLoading = true
        }

        do {
            let preparedImage = try await ScanPhotoImportLoader.preparedScanImage(
                from: item,
                cropsToPortrait: cropsPhotoToPortrait,
                encoding: uploadEncoding
            )
            try Task.checkCancellation()
            if validatesFaceOnImport {
                try await validateFaceForImport(in: preparedImage.image)
            }
            try Task.checkCancellation()

            await MainActor.run {
                guard generation == importGeneration else { return }
                finishImport(image: preparedImage.image, data: preparedImage.data)
                pickerItem = nil
            }
        } catch is CancellationError {
            await MainActor.run {
                guard generation == importGeneration else { return }
                isLoading = false
            }
        } catch {
            await MainActor.run {
                guard generation == importGeneration else { return }
                isLoading = false
                pickerItem = nil
                AIscendHaptics.error()
                photoImportAlert = ScanPagePhotoImportAlert(error: error, guide: guide)
            }
        }
    }

    private func startCameraCapture() {
        guard canUseCamera else {
            AIscendHaptics.warning()
            cameraAlert = .unavailable
            return
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            showingCameraCapture = true
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    if granted {
                        showingCameraCapture = true
                    } else {
                        AIscendHaptics.warning()
                        cameraAlert = .denied
                    }
                }
            }
        case .denied, .restricted:
            AIscendHaptics.warning()
            cameraAlert = .denied
        @unknown default:
            AIscendHaptics.warning()
            cameraAlert = .unavailable
        }
    }

    private func openPhotoLibrary() {
        pickerItem = nil
        showingPhotoLibrary = true
    }

    private func importCapturedPhoto(_ image: UIImage) {
        isLoading = true

        Task {
            guard let preparedImage = await Task.detached(priority: .userInitiated, operation: {
                image.aiscendPreparedScanImage(
                    cropToPortrait: cropsPhotoToPortrait,
                    encoding: uploadEncoding
                )
            }).value else {
                await MainActor.run {
                    isLoading = false
                    AIscendHaptics.error()
                    photoImportAlert = ScanPagePhotoImportAlert(error: ScanPhotoImportError.unsupportedFormat, guide: guide)
                }
                return
            }

            if validatesFaceOnImport {
                do {
                    try await validateFaceForImport(in: preparedImage.image)
                } catch {
                    await MainActor.run {
                        isLoading = false
                        AIscendHaptics.warning()
                        photoImportAlert = ScanPagePhotoImportAlert(error: error, guide: guide)
                    }
                    return
                }
            }

            await MainActor.run {
                finishImport(image: preparedImage.image, data: preparedImage.data)
            }
        }
    }

    private func validateFaceForImport(in image: UIImage) async throws {
        if let message = await ScanPhotoLocalCheck.issue(in: image, slot: guide == .side ? .side : .front) {
            throw ScanPhotoImportError.faceValidation(message)
        }
    }

    private func finishImport(image: UIImage, data: Data) {
        onPickImage(image, data)
        AIscendHaptics.softImpact()
        isLoading = false
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else {
            return
        }

        openURL(url)
    }
}

private enum ScanPhotoImportLoader {
    static func preparedScanImage(
        from item: PhotosPickerItem,
        cropsToPortrait: Bool,
        encoding: ScanPhotoUploadEncoding
    ) async throws -> (image: UIImage, data: Data) {
        let data = try await bestAvailableImageData(from: item)

        guard let preparedImage = await UIImage.aiscendPreparedScanImage(
            from: data,
            cropToPortrait: cropsToPortrait,
            encoding: encoding
        ) else {
            throw ScanPhotoImportError.unsupportedFormat
        }

        return preparedImage
    }

    private static func bestAvailableImageData(from item: PhotosPickerItem) async throws -> Data {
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
            throw ScanPhotoImportError.loadingFailed(capturedError)
        }

        throw ScanPhotoImportError.unavailable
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
                    resume(.failure(ScanPhotoImportError.unavailable))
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

private enum ScanPhotoImportError: LocalizedError {
    case unavailable
    case unsupportedFormat
    case faceValidation(String)
    case loadingFailed(Error)

    var errorDescription: String? {
        switch self {
        case .unavailable:
            return "AIscend could not load that photo."
        case .unsupportedFormat:
            return "That photo format is not supported."
        case .faceValidation(let message):
            return message
        case .loadingFailed(let error):
            return error.localizedDescription
        }
    }
}

/// On-device check run before a scan photo is accepted, so a bad photo is
/// flagged on its own step instead of failing the whole scan later.
enum ScanPhotoLocalCheck {
    static func issue(in image: UIImage, slot: ScanPhotoSlot) async -> String? {
        guard let result = try? await FaceVerificationService.validateExactlyOneFace(in: image) else {
            return ScanPhotoIssueParser.friendlyMessage(for: "unreadable", slot: slot)
        }
        guard !result.isValid else { return nil }

        // Vision's face detector often misses a true 90° profile, so the side
        // photo only blocks on clear problems. The scan server runs a dedicated
        // profile detector and reports side-photo problems by name.
        if slot == .side, result.faceCount <= 1, result.errorMessage != FaceVerificationUserMessage.unreadableImage {
            return nil
        }

        switch result.errorMessage {
        case FaceVerificationUserMessage.noFaceDetected:
            return ScanPhotoIssueParser.friendlyMessage(for: "no_face", slot: slot)
        case FaceVerificationUserMessage.multipleFacesDetected:
            return ScanPhotoIssueParser.friendlyMessage(for: "multiple_faces", slot: slot)
        case FaceVerificationUserMessage.faceTooSmall:
            return ScanPhotoIssueParser.friendlyMessage(for: "face_too_small", slot: slot)
        case FaceVerificationUserMessage.faceOutOfFrame:
            return "Part of your face is cut off in the \(slot.photoName). Center your whole face inside the guide."
        default:
            return ScanPhotoIssueParser.friendlyMessage(for: "unreadable", slot: slot)
        }
    }
}

private struct ScanPagePhotoImportAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String

    init(error: Error, guide: ScanCaptureGuide) {
        if case .faceValidation(let reason) = error as? ScanPhotoImportError {
            title = "\(guide.title) can't be used"
            message = reason
            return
        }

        let slot = guide == .side ? "SIDE" : "FRONT"
        switch error as? ScanPhotoImportError {
        case .unsupportedFormat:
            title = "\(guide.title) could not convert"
            message = "AIscend could not convert this image to PNG on your device. Choose another HEIC, HEIF, WebP, JPEG, or PNG image, or take a new photo.\n\nSupport code: PHOTO_IMPORT_\(slot)_CONVERT"
        case .unavailable:
            title = "\(guide.title) is unavailable"
            message = "AIscend could not access this image. If it is in iCloud, open it in Photos first so it finishes downloading.\n\nSupport code: PHOTO_IMPORT_\(slot)_UNAVAILABLE"
        case .loadingFailed:
            title = "\(guide.title) could not load"
            message = "AIscend could not download this image from Photos. Open it in Photos first, check your connection, or take a new photo inside AIscend.\n\nSupport code: PHOTO_IMPORT_\(slot)_LOAD"
        case .faceValidation:
            // Handled above.
            title = "\(guide.title) can't be used"
            message = "Choose another photo."
        case nil:
            title = "\(guide.title) could not load"
            message = "Choose another photo or take a new one inside AIscend.\n\nSupport code: PHOTO_IMPORT_\(slot)_UNKNOWN"
        }
    }
}

private enum ScanPageCameraAlert: Int, Identifiable {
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

private struct ScanFaceGuidedCameraCaptureView: View {
    @StateObject private var camera = ScanFaceGuidedCameraModel()

    let guide: ScanCaptureGuide
    let requiresGuidedTurns: Bool
    let onSideImage: (UIImage) -> Void
    let onImagePicked: (UIImage) -> Void
    let onCancel: () -> Void
    let onCameraUnavailable: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            ScanFaceGuidedCameraPreview(
                session: camera.session,
                isMirrored: camera.cameraPosition == .front
            )
                .aiscendReplayMask()
                .ignoresSafeArea()

            ScanFaceGuidedOverlay(
                guide: guide,
                faceCount: camera.faceCount,
                primaryFaceBoundingBox: camera.primaryFaceBoundingBox,
                sourceAspectRatio: camera.sourceAspectRatio
            )
            .ignoresSafeArea()

            VStack {
                HStack {
                    Button(action: onCancel) {
                        Image(systemName: "xmark")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 48, height: 48)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().stroke(Color.white.opacity(0.24), lineWidth: 1))
                            .shadow(color: .black.opacity(0.28), radius: 12, y: 5)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close camera")

                    Spacer()

                    if camera.canSwitchCamera {
                        Button {
                            camera.switchCamera()
                        } label: {
                            Image(systemName: "arrow.triangle.2.circlepath.camera.fill")
                                .font(.system(size: 19, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 48, height: 48)
                                .background(.ultraThinMaterial, in: Circle())
                                .overlay(Circle().stroke(Color.white.opacity(0.24), lineWidth: 1))
                                .shadow(color: .black.opacity(0.28), radius: 12, y: 5)
                        }
                        .buttonStyle(.plain)
                        .disabled(camera.isSwitchingCamera || camera.isCapturing)
                        .opacity(camera.isSwitchingCamera ? 0.55 : 1)
                        .accessibilityLabel(camera.cameraPosition == .front ? "Switch to back camera" : "Switch to front camera")
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)

                Spacer()

                VStack(spacing: 12) {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(camera.faceCount == 1 ? Color.green : Color.orange)
                            .frame(width: 8, height: 8)

                        Text(camera.detectionLabel)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))

                    HStack(spacing: 10) {
                        Image(systemName: camera.faceCount == 1 ? "face.smiling.fill" : "camera.viewfinder")
                            .font(.system(size: 16, weight: .bold))

                        Text(camera.guidanceText)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .frame(maxWidth: 360, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.black.opacity(0.54))
                    )

                    Button {
                        camera.capturePhoto()
                    } label: {
                        ZStack {
                            Circle()
                                .fill(camera.canCapture ? AIscendTheme.Colors.accentGlow : Color.white.opacity(0.30))
                                .frame(width: 76, height: 76)

                            Circle()
                                .stroke(Color.white.opacity(0.88), lineWidth: 4)
                                .frame(width: 88, height: 88)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(!camera.canCapture)
                    .accessibilityLabel("Capture scan photo")
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 18)
                .padding(.bottom, 36)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            camera.guidedTurns = guide == .front && requiresGuidedTurns
            camera.onSideImage = onSideImage
            camera.onImagePicked = onImagePicked
            camera.onCameraUnavailable = onCameraUnavailable
            camera.start()
        }
        .onDisappear {
            camera.stop()
        }
    }
}

private struct ScanFaceGuidedOverlay: View {
    let guide: ScanCaptureGuide
    let faceCount: Int
    let primaryFaceBoundingBox: CGRect?
    let sourceAspectRatio: CGFloat

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Rectangle()
                    .fill(Color.black.opacity(0.18))

                ScanGuideGrid()
                    .stroke(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [7, 9]))
                    .padding(42)

                ScanGuideOverlayArtwork(guide: guide, opacity: faceCount == 1 ? 0.46 : 0.28)
                    .padding(.horizontal, 76)
                    .padding(.vertical, 92)

                if let rect = largestFaceRect(in: proxy.size) {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(AIscendTheme.Colors.accentGlow.opacity(0.92), lineWidth: 2.4)
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.32), radius: 14)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func largestFaceRect(in size: CGSize) -> CGRect? {
        guard let primaryFaceBoundingBox, size.width > 0, size.height > 0 else {
            return nil
        }

        let width = max(size.width, size.height * sourceAspectRatio)
        let height = width / sourceAspectRatio
        return CGRect(
            x: primaryFaceBoundingBox.minX * width - (width - size.width) / 2,
            y: (1.0 - primaryFaceBoundingBox.maxY) * height - (height - size.height) / 2,
            width: primaryFaceBoundingBox.width * width,
            height: primaryFaceBoundingBox.height * height
        )
    }
}

/// Shared with the daily photo frame.
struct ScanFaceGuidedCameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let isMirrored: Bool
    var rotationAngle: CGFloat? = nil
    var onPreviewLayer: ((AVCaptureVideoPreviewLayer) -> Void)? = nil

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.videoPreviewLayer.videoGravity = .resizeAspectFill
        updateConnection(for: view.videoPreviewLayer)
        onPreviewLayer?(view.videoPreviewLayer)
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        updateConnection(for: uiView.videoPreviewLayer)
    }

    private func updateConnection(for layer: AVCaptureVideoPreviewLayer) {
        if layer.session !== session { layer.session = session }
        guard let connection = layer.connection else { return }
        if let rotationAngle, connection.isVideoRotationAngleSupported(rotationAngle),
           connection.videoRotationAngle != rotationAngle {
            connection.videoRotationAngle = rotationAngle
        }
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = isMirrored
        }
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

private final class ScanFaceGuidedCameraModel: NSObject, ObservableObject {
    let session = AVCaptureSession()
    var onImagePicked: ((UIImage) -> Void)?
    var onCameraUnavailable: (() -> Void)?
    var onSideImage: ((UIImage) -> Void)?
    var guidedTurns = false
    @Published private var captureStage = 0
    @Published private var yaw: Double = 0
    private var frontalPhoto: UIImage?
    private let captureID = UUID().uuidString

    @Published var faceCount = 0
    @Published var primaryFaceBoundingBox: CGRect?
    @Published var isCapturing = false
    @Published var sourceAspectRatio: CGFloat = 0.75
    @Published var cameraPosition: AVCaptureDevice.Position = .front
    @Published var isSwitchingCamera = false

    private let sessionQueue = DispatchQueue(label: "uk.co.aiscend.scan.guided-camera.session")
    private let visionQueue = DispatchQueue(label: "uk.co.aiscend.scan.guided-camera.vision")
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private var didConfigureSession = false
    private var lastVisionRequestAt = Date.distantPast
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

    var canCapture: Bool {
        faceCount == 1 && !isCapturing && (!guidedTurns || poseIsReady)
    }

    private var poseIsReady: Bool {
        switch captureStage {
        case 0: abs(yaw) < 0.18
        case 1: yaw > 0.70
        default: yaw < -0.70
        }
    }

    var guidanceText: String {
        switch faceCount {
        case 0:
            return "Move your face into frame."
        case 1:
            if !guidedTurns { return "Hold steady, then capture." }
            switch captureStage {
            case 0: return "Look straight ahead. Capture your front photo."
            case 1: return "Turn slowly to your left, then capture."
            default: return "Turn slowly to your right, then capture."
            }
        default:
            return "Only one face should be in frame."
        }
    }

    func start() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            guard self.configureSessionIfNeeded() else {
                DispatchQueue.main.async { [weak self] in
                    self?.onCameraUnavailable?()
                }
                return
            }
            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }

    func capturePhoto() {
        guard canCapture else {
            return
        }

        isCapturing = true
        let settings = AVCapturePhotoSettings()
        settings.flashMode = .off
        photoOutput.capturePhoto(with: settings, delegate: self)
    }

    func switchCamera() {
        guard canSwitchCamera, !isSwitchingCamera, !isCapturing else { return }
        isSwitchingCamera = true
        let requestedPosition: AVCaptureDevice.Position = cameraPosition == .front ? .back : .front

        sessionQueue.async { [weak self] in
            guard let self else { return }
            let switched = self.replaceCameraInput(with: requestedPosition)
            DispatchQueue.main.async {
                if switched {
                    self.cameraPosition = requestedPosition
                    self.faceCount = 0
                    self.primaryFaceBoundingBox = nil
                    self.yaw = 0
                }
                self.isSwitchingCamera = false
            }
        }
    }

    private func configureSessionIfNeeded() -> Bool {
        guard !didConfigureSession else {
            return true
        }

        session.beginConfiguration()
        session.sessionPreset = .photo
        defer {
            session.commitConfiguration()
        }

        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: cameraPosition),
              let input = try? AVCaptureDeviceInput(device: camera),
              session.canAddInput(input) else {
            return false
        }

        session.addInput(input)

        guard session.canAddOutput(photoOutput) else {
            return false
        }
        session.addOutput(photoOutput)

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

    private func updateFaces(_ observations: [VNFaceObservation]) {
        let largestFace = FaceVerificationService.getLargestFace(observations)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let nextFaceCount = observations.count
            let nextBoundingBox = largestFace?.boundingBox
            self.yaw = largestFace?.yaw?.doubleValue ?? 0
            guard self.faceCount != nextFaceCount || self.primaryFaceBoundingBox != nextBoundingBox else {
                return
            }

            self.faceCount = nextFaceCount
            self.primaryFaceBoundingBox = nextBoundingBox
        }
    }
}

extension ScanFaceGuidedCameraModel: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard Date().timeIntervalSince(lastVisionRequestAt) > 0.33 else {
            return
        }
        lastVisionRequestAt = Date()

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            updateFaces([])
            return
        }

        let aspect = CGFloat(CVPixelBufferGetHeight(pixelBuffer)) / CGFloat(CVPixelBufferGetWidth(pixelBuffer))
        DispatchQueue.main.async { [weak self] in self?.sourceAspectRatio = aspect }

        let request = VNDetectFaceRectanglesRequest { [weak self] request, _ in
            let observations = (request.results ?? []).compactMap { $0 as? VNFaceObservation }
            self?.updateFaces(observations)
        }

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: visionOrientation, options: [:])
        try? handler.perform([request])
    }
}

extension ScanFaceGuidedCameraModel: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        defer {
            DispatchQueue.main.async { [weak self] in
                self?.isCapturing = false
            }
        }

        guard error == nil,
              let data = photo.fileDataRepresentation(),
              let image = UIImage(data: data) else {
            DispatchQueue.main.async { [weak self] in self?.onCameraUnavailable?() }
            return
        }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.guidedTurns {
                do {
                    let directory = try ScanCaptureDraftStore.directory(userID: nil)
                    guard let data = image.jpegData(compressionQuality: 0.90) else { return }
                    try data.write(to: directory.appendingPathComponent("\(self.captureID)-\(self.captureStage).jpg"), options: [.atomic, .completeFileProtection])
                } catch {
                    self.onCameraUnavailable?()
                    return
                }
                if self.captureStage == 0 { self.frontalPhoto = image }
                if self.captureStage < 2 {
                    self.captureStage += 1
                    AIscendHaptics.success()
                } else if let front = self.frontalPhoto {
                    self.onSideImage?(image)
                    self.onImagePicked?(front)
                }
            } else { self.onImagePicked?(image) }
        }
    }
}

private struct ScanCaptureProgressStrip: View {
    let stepTitle: String
    let guide: ScanCaptureGuide
    let isReady: Bool
    let showsSideProfileStep: Bool

    var body: some View {
        HStack(spacing: 6) {
            progressItem(title: "Front", symbol: "face.smiling", state: frontState)
            if showsSideProfileStep {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [frontState.tint, sideState == .pending ? Color.white.opacity(0.12) : sideState.tint],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: 28, height: 3)
                progressItem(title: "Side", symbol: "person.crop.square", state: sideState)
            }
        }
        .padding(4)
        .background(Capsule(style: .continuous).fill(AIscendTheme.Colors.surfaceGlass.opacity(0.6)))
        .overlay(Capsule(style: .continuous).stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(stepTitle), \(guide.title)")
    }

    private var frontState: ScanCaptureProgressState {
        if guide == .front {
            return isReady ? .ready : .active
        }

        return .ready
    }

    private var sideState: ScanCaptureProgressState {
        if guide == .side {
            return isReady ? .ready : .active
        }

        return .pending
    }

    private func progressItem(
        title: String,
        symbol: String,
        state: ScanCaptureProgressState
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: state.symbolOverride ?? symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(state == .pending ? AIscendTheme.Colors.textMuted : Color.white)
                .frame(width: 32, height: 32)
                .background(
                    Circle().fill(
                        state == .pending
                            ? AnyShapeStyle(Color.white.opacity(0.06))
                            : AnyShapeStyle(LinearGradient(colors: [state.tint, state.tint.opacity(0.65)], startPoint: .top, endPoint: .bottom))
                    )
                )
                .shadow(color: state == .active ? state.tint.opacity(0.55) : .clear, radius: 8)

            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(state == .pending ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary)
                Text(state.label)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(state.tint)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(state == .active ? state.tint.opacity(0.12) : Color.clear)
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(state == .active ? state.tint.opacity(0.4) : Color.clear, lineWidth: 1)
        )
    }
}

private enum ScanCaptureProgressState: Equatable {
    case active
    case ready
    case pending

    var label: String {
        switch self {
        case .active:
            return "Current"
        case .ready:
            return "Ready"
        case .pending:
            return "Next"
        }
    }

    var symbolOverride: String? {
        switch self {
        case .ready:
            return "checkmark"
        case .active, .pending:
            return nil
        }
    }

    var tint: Color {
        switch self {
        case .active:
            return AIscendTheme.Colors.accentGlow
        case .ready:
            return AIscendTheme.Colors.success
        case .pending:
            return AIscendTheme.Colors.textMuted
        }
    }

    var fill: Color {
        switch self {
        case .active:
            return AIscendTheme.Colors.accentGlow.opacity(0.18)
        case .ready:
            return AIscendTheme.Colors.success.opacity(0.18)
        case .pending:
            return AIscendTheme.Colors.surfaceMuted.opacity(0.84)
        }
    }

    var border: Color {
        switch self {
        case .active:
            return AIscendTheme.Colors.accentGlow.opacity(0.38)
        case .ready:
            return AIscendTheme.Colors.success.opacity(0.32)
        case .pending:
            return AIscendTheme.Colors.borderSubtle
        }
    }
}

private struct ScanCaptureHeroFrame: View {
    let image: UIImage?
    let guide: ScanCaptureGuide
    let symbol: String
    let isLoading: Bool
    let fitsPhotoInFrame: Bool
    let frameSize: CGSize

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hex: "1C1138"),
                            Color(hex: "150D2C"),
                            Color(hex: "0E0820")
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: fitsPhotoInFrame ? .fit : .fill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()

                LinearGradient(
                    colors: [
                        Color.black.opacity(0.18),
                        .clear,
                        Color.black.opacity(0.54)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                ScanGuideGrid()
                    .stroke(Color.white.opacity(0.08), style: StrokeStyle(lineWidth: 1, dash: [7, 9]))
                    .padding(AIscendTheme.Spacing.medium)
            } else {
                ScanFaceGuidePlaceholder(guide: guide, symbol: symbol)
                ScanCaptureScanSweep()
            }

            ScanViewfinderCorners()
                .stroke(
                    image == nil ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.accentMint,
                    style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
                )
                .padding(10)
                .shadow(color: (image == nil ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.accentMint).opacity(0.6), radius: 8)
                .allowsHitTesting(false)

            // Empty, Cendi's bubble already gives the instructions, so the frame stays clean.
            if image != nil {
                VStack {
                    HStack {
                        statusBadge
                        Spacer(minLength: 0)
                    }

                    Spacer(minLength: 0)

                    ScanCaptureInstructionPill(text: "\(guide.title) loaded", isReady: true)
                }
                .padding(AIscendTheme.Spacing.large)
            }

            if isLoading {
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .fill(Color.black.opacity(0.56))

                VStack(spacing: AIscendTheme.Spacing.small) {
                    Text("Checking your photo")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                    AIscendSweepBar(width: 120)
                }
            }
        }
        // A fixed portrait frame: the photo fills it and can never stretch the card.
        .frame(width: frameSize.width, height: frameSize.height)
        .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.26),
                            AIscendTheme.Colors.accentGlow.opacity(image == nil ? 0.18 : 0.42),
                            Color.white.opacity(0.08)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.canvasBottom)
                .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.28), radius: 28, x: 0, y: 14)
        )
        .frame(maxWidth: .infinity)
    }

    private var statusBadge: some View {
        HStack(spacing: 7) {
            Image(systemName: image == nil ? "viewfinder" : "checkmark.seal.fill")
                .font(.system(size: 12, weight: .bold))

            Text(image == nil ? "Align photo" : "Captured")
                .aiscendTextStyle(.caption, color: image == nil ? AIscendTheme.Colors.textPrimary : Color.black)
        }
        .foregroundStyle(image == nil ? AIscendTheme.Colors.textPrimary : Color.black)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(image == nil ? Color(hex: "120A26").opacity(0.78) : AIscendTheme.Colors.success)
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(Color.white.opacity(image == nil ? 0.16 : 0), lineWidth: 1)
        )
    }
}

private struct ScanCaptureInstructionPill: View {
    let text: String
    let isReady: Bool

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: isReady ? "checkmark.circle.fill" : "scope")
                .font(.system(size: 13, weight: .bold))

            Text(text)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(isReady ? Color.black : AIscendTheme.Colors.textPrimary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isReady ? AIscendTheme.Colors.accentMint : Color(hex: "120A26").opacity(0.82))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(isReady ? 0 : 0.14), lineWidth: 1)
        )
    }
}

private struct ScanCaptureGuidanceChips: View {
    let guide: ScanCaptureGuide

    private var tips: [(symbol: String, title: String, tint: Color)] {
        switch guide {
        case .front:
            return [
                ("sun.max.fill", "Even light", AIscendTheme.Colors.accentAmber),
                ("face.smiling", "Neutral face", AIscendTheme.Colors.accentGlow),
                ("viewfinder", "Centered", AIscendTheme.Colors.accentMint)
            ]
        case .side:
            return [
                ("arrow.left.and.right", "90° turn", AIscendTheme.Colors.accentAmber),
                ("person.crop.square", "Full profile", AIscendTheme.Colors.accentGlow),
                ("lightbulb.fill", "Clean outline", AIscendTheme.Colors.accentMint)
            ]
        }
    }

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            ForEach(tips, id: \.title) { tip in
                HStack(spacing: 6) {
                    Image(systemName: tip.symbol)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(tip.tint)
                    Text(tip.title)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .padding(.horizontal, 8)
                .background(Capsule(style: .continuous).fill(tip.tint.opacity(0.10)))
                .overlay(Capsule(style: .continuous).stroke(tip.tint.opacity(0.22), lineWidth: 1))
            }
        }
    }
}

/// Cendi coaches the shot: the page title, then the instructions in Cendi's bubble.
private struct ScanCaptureCendiHeader: View {
    let title: String
    let subtitle: String
    let guide: ScanCaptureGuide

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text(title)
                .font(.system(size: 28, weight: .black, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            HStack(alignment: .center, spacing: 4) {
                // Cendi shows the pose: face front and level for the selfie, a turn for the profile.
                CendiCharacter(
                    size: 54,
                    cue: guide == .front
                        ? CendiCue(.demonstrateScan, id: "scan-front")
                        : CendiCue(.lookToward(CGPoint(x: 0.9, y: 0)), then: .curiosity, id: "scan-side")
                )
                .frame(width: 58, height: 58)
                CendiBubble(text: subtitle, fontSize: 14)
            }
        }
    }
}

private struct ScanCaptureCircleIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .frame(width: 42, height: 42)
            .background(Circle().fill(Color(hex: "1D1338").opacity(0.9)))
            .overlay(Circle().stroke(AIscendTheme.Colors.borderStrong, lineWidth: 1))
    }
}

/// Four rounded corner brackets, like a camera viewfinder.
private struct ScanViewfinderCorners: Shape {
    func path(in rect: CGRect) -> Path {
        let length = min(rect.width, rect.height) * 0.12
        let radius: CGFloat = 14
        var path = Path()
        let corners: [(CGPoint, CGFloat, CGFloat)] = [
            (CGPoint(x: rect.minX, y: rect.minY), 1, 1),
            (CGPoint(x: rect.maxX, y: rect.minY), -1, 1),
            (CGPoint(x: rect.minX, y: rect.maxY), 1, -1),
            (CGPoint(x: rect.maxX, y: rect.maxY), -1, -1)
        ]
        for (corner, dx, dy) in corners {
            path.move(to: CGPoint(x: corner.x, y: corner.y + dy * (radius + length)))
            path.addLine(to: CGPoint(x: corner.x, y: corner.y + dy * radius))
            path.addQuadCurve(
                to: CGPoint(x: corner.x + dx * radius, y: corner.y),
                control: corner
            )
            path.addLine(to: CGPoint(x: corner.x + dx * (radius + length), y: corner.y))
        }
        return path
    }
}

/// A soft line that sweeps down the empty frame, so it reads as ready to scan.
private struct ScanCaptureScanSweep: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sweep = false

    var body: some View {
        GeometryReader { geometry in
            LinearGradient(
                colors: [.clear, AIscendTheme.Colors.accentGlow.opacity(0.22), AIscendTheme.Colors.accentGlow.opacity(0.5), .clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 70)
            .offset(y: sweep ? geometry.size.height - 20 : -50)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .opacity(reduceMotion ? 0 : 1)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
                sweep = true
            }
        }
    }
}

private struct ScanCaptureActionStack: View {
    let image: UIImage?
    let buttonTitle: String
    let canUseCamera: Bool
    @Binding var pickerItem: PhotosPickerItem?
    let onStartCamera: () -> Void
    let onContinue: (() -> Void)?
    let continueTitle: String
    let isContinueEnabled: Bool

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            if image != nil, let onContinue {
                Button(action: onContinue) {
                    AIscendButtonLabel(title: continueTitle, trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .disabled(!isContinueEnabled)
            }

            HStack(spacing: AIscendTheme.Spacing.small) {
                if canUseCamera {
                    Button(action: onStartCamera) {
                        AIscendButtonLabel(
                            title: image == nil ? "Take photo" : "Retake",
                            leadingSymbol: "camera.fill"
                        )
                    }
                    .buttonStyle(AIscendButtonStyle(variant: image == nil ? .primary : .secondary))
                }

                PhotosPicker(
                    selection: $pickerItem,
                    matching: .images,
                    preferredItemEncoding: .compatible
                ) {
                    AIscendButtonLabel(
                        title: image == nil ? (canUseCamera ? "Upload" : buttonTitle) : "Replace",
                        leadingSymbol: "photo.on.rectangle"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: canUseCamera || image != nil ? .secondary : .primary))
            }
        }
    }
}

private struct ScanCaptureInlineError: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.warning)
                .padding(.top, 1)

            Text(message)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AIscendTheme.Colors.warning.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(AIscendTheme.Colors.warning.opacity(0.22), lineWidth: 1)
        )
    }
}

private struct ScanFaceGuidePlaceholder: View {
    let guide: ScanCaptureGuide
    let symbol: String

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                RadialGradient(
                    colors: [AIscendTheme.Colors.accentPrimary.opacity(0.22), AIscendTheme.Colors.canvasBottom.opacity(0.96)],
                    center: .center,
                    startRadius: 10,
                    endRadius: geometry.size.height * 0.6
                )

                ScanGuideGrid()
                    .stroke(Color.white.opacity(0.10), style: StrokeStyle(lineWidth: 1, dash: [7, 8]))
                    .padding(AIscendTheme.Spacing.medium)

                ScanGuideOverlayArtwork(guide: guide, fallbackLineWidth: max(1.6, geometry.size.width * 0.010))
                    .padding(.vertical, 28)
                    .padding(.horizontal, AIscendTheme.Spacing.medium)

            }
        }
        .accessibilityHidden(true)
    }
}

private struct ScanGuideOverlayArtwork: View {
    let guide: ScanCaptureGuide
    var opacity: Double = 0.92
    var fallbackLineWidth: CGFloat = 2

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if let image = guide.overlayArtworkImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                        .opacity(opacity)
                        .shadow(color: Color.black.opacity(0.36), radius: 10, x: 0, y: 7)
                        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.20), radius: 12, x: 0, y: 0)
                } else {
                    ScanGuideMesh(guide: guide)
                        .stroke(Color.white.opacity(0.30), lineWidth: 1)

                    ScanGuideLandmarks(guide: guide)

                    ScanFaceGuideShape(guide: guide)
                        .stroke(
                            Color.white.opacity(0.92),
                            style: StrokeStyle(lineWidth: fallbackLineWidth, lineCap: .round, lineJoin: .round)
                        )
                        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.24), radius: 10, x: 0, y: 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct ScanGuideMesh: Shape {
    let guide: ScanCaptureGuide

    func path(in rect: CGRect) -> Path {
        switch guide {
        case .front:
            return frontMesh(in: rect)
        case .side:
            return sideMesh(in: rect)
        }
    }

    private func frontMesh(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height

        let points = [
            CGPoint(x: 0.50, y: 0.08),
            CGPoint(x: 0.23, y: 0.39),
            CGPoint(x: 0.77, y: 0.39),
            CGPoint(x: 0.31, y: 0.66),
            CGPoint(x: 0.69, y: 0.66),
            CGPoint(x: 0.50, y: 0.92),
            CGPoint(x: 0.39, y: 0.42),
            CGPoint(x: 0.61, y: 0.42),
            CGPoint(x: 0.50, y: 0.54)
        ].map { CGPoint(x: rect.minX + w * $0.x, y: rect.minY + h * $0.y) }

        let lines = [
            (0, 1), (0, 2), (1, 3), (2, 4), (3, 5), (4, 5),
            (1, 8), (2, 8), (3, 8), (4, 8), (6, 8), (7, 8),
            (3, 4), (6, 7)
        ]

        for line in lines {
            path.move(to: points[line.0])
            path.addLine(to: points[line.1])
        }

        return path
    }

    private func sideMesh(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height

        let points = [
            CGPoint(x: 0.48, y: 0.08),
            CGPoint(x: 0.76, y: 0.18),
            CGPoint(x: 0.82, y: 0.40),
            CGPoint(x: 0.74, y: 0.54),
            CGPoint(x: 0.79, y: 0.64),
            CGPoint(x: 0.66, y: 0.78),
            CGPoint(x: 0.36, y: 0.58),
            CGPoint(x: 0.32, y: 0.32),
            CGPoint(x: 0.52, y: 0.94)
        ].map { CGPoint(x: rect.minX + w * $0.x, y: rect.minY + h * $0.y) }

        let lines = [
            (0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 8),
            (7, 0), (7, 6), (6, 5), (6, 8), (6, 3), (6, 2),
            (7, 2), (1, 3), (3, 5)
        ]

        for line in lines {
            path.move(to: points[line.0])
            path.addLine(to: points[line.1])
        }

        return path
    }
}

private struct ScanGuideLandmarks: View {
    let guide: ScanCaptureGuide

    private var points: [CGPoint] {
        switch guide {
        case .front:
            return [
                CGPoint(x: 0.50, y: 0.08),
                CGPoint(x: 0.23, y: 0.39),
                CGPoint(x: 0.77, y: 0.39),
                CGPoint(x: 0.36, y: 0.41),
                CGPoint(x: 0.44, y: 0.42),
                CGPoint(x: 0.56, y: 0.42),
                CGPoint(x: 0.64, y: 0.41),
                CGPoint(x: 0.50, y: 0.52),
                CGPoint(x: 0.42, y: 0.60),
                CGPoint(x: 0.50, y: 0.64),
                CGPoint(x: 0.58, y: 0.60),
                CGPoint(x: 0.33, y: 0.70),
                CGPoint(x: 0.50, y: 0.73),
                CGPoint(x: 0.67, y: 0.70),
                CGPoint(x: 0.37, y: 0.86),
                CGPoint(x: 0.63, y: 0.86),
                CGPoint(x: 0.50, y: 0.92)
            ]
        case .side:
            return [
                CGPoint(x: 0.48, y: 0.08),
                CGPoint(x: 0.76, y: 0.18),
                CGPoint(x: 0.82, y: 0.40),
                CGPoint(x: 0.72, y: 0.45),
                CGPoint(x: 0.74, y: 0.54),
                CGPoint(x: 0.79, y: 0.64),
                CGPoint(x: 0.70, y: 0.71),
                CGPoint(x: 0.66, y: 0.78),
                CGPoint(x: 0.36, y: 0.58),
                CGPoint(x: 0.32, y: 0.32),
                CGPoint(x: 0.52, y: 0.94)
            ]
        }
    }

    var body: some View {
        GeometryReader { geometry in
            ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                Circle()
                    .fill(Color.white.opacity(0.96))
                    .frame(width: 7.5, height: 7.5)
                    .shadow(color: Color.white.opacity(0.32), radius: 5, x: 0, y: 0)
                    .position(
                        x: geometry.size.width * point.x,
                        y: geometry.size.height * point.y
                    )
            }
        }
        .accessibilityHidden(true)
    }
}

private struct ScanGuideGrid: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for x in stride(from: 0.20, through: 0.80, by: 0.30) {
            path.move(to: CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * 0.04))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * x, y: rect.maxY - rect.height * 0.04))
        }

        for y in stride(from: 0.18, through: 0.82, by: 0.16) {
            path.move(to: CGPoint(x: rect.minX + rect.width * 0.06, y: rect.minY + rect.height * y))
            path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.06, y: rect.minY + rect.height * y))
        }

        return path
    }
}

private struct ScanFaceGuideShape: Shape {
    let guide: ScanCaptureGuide

    func path(in rect: CGRect) -> Path {
        switch guide {
        case .front:
            return frontPath(in: rect)
        case .side:
            return sidePath(in: rect)
        }
    }

    private func frontPath(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height

        path.move(to: CGPoint(x: rect.minX + w * 0.50, y: rect.minY + h * 0.08))
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.78, y: rect.minY + h * 0.38),
            control1: CGPoint(x: rect.minX + w * 0.66, y: rect.minY + h * 0.08),
            control2: CGPoint(x: rect.minX + w * 0.77, y: rect.minY + h * 0.22)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.70, y: rect.minY + h * 0.70),
            control1: CGPoint(x: rect.minX + w * 0.79, y: rect.minY + h * 0.52),
            control2: CGPoint(x: rect.minX + w * 0.76, y: rect.minY + h * 0.63)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.50, y: rect.minY + h * 0.92),
            control1: CGPoint(x: rect.minX + w * 0.65, y: rect.minY + h * 0.82),
            control2: CGPoint(x: rect.minX + w * 0.58, y: rect.minY + h * 0.91)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.30, y: rect.minY + h * 0.70),
            control1: CGPoint(x: rect.minX + w * 0.42, y: rect.minY + h * 0.91),
            control2: CGPoint(x: rect.minX + w * 0.35, y: rect.minY + h * 0.82)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.22, y: rect.minY + h * 0.38),
            control1: CGPoint(x: rect.minX + w * 0.24, y: rect.minY + h * 0.63),
            control2: CGPoint(x: rect.minX + w * 0.21, y: rect.minY + h * 0.52)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.50, y: rect.minY + h * 0.08),
            control1: CGPoint(x: rect.minX + w * 0.23, y: rect.minY + h * 0.22),
            control2: CGPoint(x: rect.minX + w * 0.34, y: rect.minY + h * 0.08)
        )

        path.addEllipse(in: CGRect(x: rect.minX + w * 0.13, y: rect.minY + h * 0.38, width: w * 0.12, height: h * 0.22))
        path.addEllipse(in: CGRect(x: rect.minX + w * 0.75, y: rect.minY + h * 0.38, width: w * 0.12, height: h * 0.22))

        path.move(to: CGPoint(x: rect.minX + w * 0.31, y: rect.minY + h * 0.39))
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.47, y: rect.minY + h * 0.39),
            control1: CGPoint(x: rect.minX + w * 0.35, y: rect.minY + h * 0.34),
            control2: CGPoint(x: rect.minX + w * 0.43, y: rect.minY + h * 0.34)
        )
        path.move(to: CGPoint(x: rect.minX + w * 0.53, y: rect.minY + h * 0.39))
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.69, y: rect.minY + h * 0.39),
            control1: CGPoint(x: rect.minX + w * 0.57, y: rect.minY + h * 0.34),
            control2: CGPoint(x: rect.minX + w * 0.65, y: rect.minY + h * 0.34)
        )

        path.addEllipse(in: CGRect(x: rect.minX + w * 0.34, y: rect.minY + h * 0.41, width: w * 0.11, height: h * 0.06))
        path.addEllipse(in: CGRect(x: rect.minX + w * 0.55, y: rect.minY + h * 0.41, width: w * 0.11, height: h * 0.06))

        path.move(to: CGPoint(x: rect.minX + w * 0.50, y: rect.minY + h * 0.46))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.43, y: rect.minY + h * 0.62))
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.57, y: rect.minY + h * 0.62),
            control1: CGPoint(x: rect.minX + w * 0.47, y: rect.minY + h * 0.66),
            control2: CGPoint(x: rect.minX + w * 0.53, y: rect.minY + h * 0.66)
        )
        path.closeSubpath()

        path.move(to: CGPoint(x: rect.minX + w * 0.32, y: rect.minY + h * 0.70))
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.68, y: rect.minY + h * 0.70),
            control1: CGPoint(x: rect.minX + w * 0.42, y: rect.minY + h * 0.78),
            control2: CGPoint(x: rect.minX + w * 0.58, y: rect.minY + h * 0.78)
        )
        path.move(to: CGPoint(x: rect.minX + w * 0.34, y: rect.minY + h * 0.72))
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.66, y: rect.minY + h * 0.72),
            control1: CGPoint(x: rect.minX + w * 0.43, y: rect.minY + h * 0.68),
            control2: CGPoint(x: rect.minX + w * 0.57, y: rect.minY + h * 0.68)
        )

        return path
    }

    private func sidePath(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height

        path.move(to: CGPoint(x: rect.minX + w * 0.47, y: rect.minY + h * 0.08))
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.77, y: rect.minY + h * 0.17),
            control1: CGPoint(x: rect.minX + w * 0.62, y: rect.minY + h * 0.06),
            control2: CGPoint(x: rect.minX + w * 0.74, y: rect.minY + h * 0.10)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.84, y: rect.minY + h * 0.41),
            control1: CGPoint(x: rect.minX + w * 0.82, y: rect.minY + h * 0.25),
            control2: CGPoint(x: rect.minX + w * 0.82, y: rect.minY + h * 0.35)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.74, y: rect.minY + h * 0.54),
            control1: CGPoint(x: rect.minX + w * 0.78, y: rect.minY + h * 0.45),
            control2: CGPoint(x: rect.minX + w * 0.73, y: rect.minY + h * 0.49)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.82, y: rect.minY + h * 0.64),
            control1: CGPoint(x: rect.minX + w * 0.80, y: rect.minY + h * 0.58),
            control2: CGPoint(x: rect.minX + w * 0.84, y: rect.minY + h * 0.61)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.66, y: rect.minY + h * 0.78),
            control1: CGPoint(x: rect.minX + w * 0.77, y: rect.minY + h * 0.70),
            control2: CGPoint(x: rect.minX + w * 0.72, y: rect.minY + h * 0.75)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.34, y: rect.minY + h * 0.58),
            control1: CGPoint(x: rect.minX + w * 0.53, y: rect.minY + h * 0.76),
            control2: CGPoint(x: rect.minX + w * 0.42, y: rect.minY + h * 0.68)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.47, y: rect.minY + h * 0.08),
            control1: CGPoint(x: rect.minX + w * 0.22, y: rect.minY + h * 0.36),
            control2: CGPoint(x: rect.minX + w * 0.29, y: rect.minY + h * 0.12)
        )

        path.addEllipse(in: CGRect(x: rect.minX + w * 0.27, y: rect.minY + h * 0.32, width: w * 0.16, height: h * 0.18))

        path.move(to: CGPoint(x: rect.minX + w * 0.67, y: rect.minY + h * 0.39))
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.75, y: rect.minY + h * 0.39),
            control1: CGPoint(x: rect.minX + w * 0.70, y: rect.minY + h * 0.36),
            control2: CGPoint(x: rect.minX + w * 0.73, y: rect.minY + h * 0.36)
        )
        path.move(to: CGPoint(x: rect.minX + w * 0.74, y: rect.minY + h * 0.52))
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.83, y: rect.minY + h * 0.52),
            control1: CGPoint(x: rect.minX + w * 0.78, y: rect.minY + h * 0.49),
            control2: CGPoint(x: rect.minX + w * 0.81, y: rect.minY + h * 0.50)
        )
        path.move(to: CGPoint(x: rect.minX + w * 0.74, y: rect.minY + h * 0.62))
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.82, y: rect.minY + h * 0.62),
            control1: CGPoint(x: rect.minX + w * 0.77, y: rect.minY + h * 0.65),
            control2: CGPoint(x: rect.minX + w * 0.80, y: rect.minY + h * 0.65)
        )

        return path
    }
}
