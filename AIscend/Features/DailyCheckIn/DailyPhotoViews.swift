//
//  DailyPhotoViews.swift
//  AIscend
//
//  Created by Codex on 4/9/26.
//

import AVFoundation
import PhotosUI
import SwiftUI
import UIKit

private enum DailyPhotoImageStyle {
    static let portraitAspectRatio: CGFloat = 3.0 / 4.0
}

struct DashboardDailyPhotoCard: View {
    @ObservedObject var store: DailyPhotoStore
    let onOpenArchive: () -> Void
    let onCapture: () -> Void

    private var recentEntries: [DailyPhotoEntry] {
        store.recentEntries(limit: 3)
    }

    private var streakDays: Int {
        store.currentStreakDays()
    }

    private var archiveLabel: String {
        store.captureCount == 1 ? "1 day saved" : "\(store.captureCount) days saved"
    }

    var body: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        AIscendBadge(
                            title: store.captureCount > 0 ? "Daily photo archive" : "Start daily photo",
                            symbol: store.hasPhotoToday ? "checkmark.seal.fill" : "camera.aperture",
                            style: .accent
                        )

                        Text(store.captureCount > 0 ? "A calm visual record of the days that matter." : "Begin a calmer daily photo ritual.")
                            .aiscendTextStyle(.sectionTitle)

                        Text(
                            store.hasPhotoToday
                            ? "Today’s frame is already saved. Open the archive for sorted previews, date tiles, and a cleaner way to revisit the streak."
                            : "Capture one frame today, then revisit every saved day in a sorted grid with a focused preview."
                        )
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    }

                    Spacer(minLength: 0)

                    VStack(alignment: .trailing, spacing: AIscendTheme.Spacing.xSmall) {
                        AIscendTopBarButton(symbol: "arrow.up.right", highlighted: true, action: onOpenArchive)

                        Text("Widget")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    }
                }

                HStack(spacing: AIscendTheme.Spacing.small) {
                    DailyPhotoArchiveMetaPill(title: "Archive", value: archiveLabel)
                    DailyPhotoArchiveMetaPill(title: "Order", value: "Newest first")
                }

                if recentEntries.isEmpty {
                    DailyPhotoArchiveEmptyStrip()
                } else {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        ForEach(recentEntries) { entry in
                            DashboardDailyPhotoPreviewTile(
                                entry: entry,
                                store: store,
                                emphasizesToday: entry.id == store.todayEntry?.id
                            )
                        }

                        ForEach(0..<max(0, 3 - recentEntries.count), id: \.self) { _ in
                            DashboardDailyPhotoPlaceholderTile()
                        }
                    }
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        DashboardDailyPhotoStatPill(
                            title: "Saved",
                            value: "\(store.captureCount)",
                            symbol: "photo.stack.fill"
                        )

                        DashboardDailyPhotoStatPill(
                            title: "Current run",
                            value: "\(streakDays)d",
                            symbol: "sparkles.rectangle.stack.fill"
                        )

                        DashboardDailyPhotoStatPill(
                            title: "Today",
                            value: store.hasPhotoToday ? "Ready" : "Open",
                            symbol: store.hasPhotoToday ? "checkmark.circle.fill" : "sun.max.fill"
                        )
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        DashboardDailyPhotoStatPill(
                            title: "Saved",
                            value: "\(store.captureCount)",
                            symbol: "photo.stack.fill"
                        )

                        DashboardDailyPhotoStatPill(
                            title: "Current run",
                            value: "\(streakDays)d",
                            symbol: "sparkles.rectangle.stack.fill"
                        )

                        DashboardDailyPhotoStatPill(
                            title: "Today",
                            value: store.hasPhotoToday ? "Ready" : "Open",
                            symbol: store.hasPhotoToday ? "checkmark.circle.fill" : "sun.max.fill"
                        )
                    }
                }

                VStack(spacing: AIscendTheme.Spacing.small) {
                    Button(action: onOpenArchive) {
                        AIscendButtonLabel(title: "Open Archive", leadingSymbol: "square.grid.2x2.fill")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))

                    Button(action: onCapture) {
                        AIscendButtonLabel(
                            title: store.hasPhotoToday ? "Update Today" : "Take Today's Photo",
                            leadingSymbol: store.hasPhotoToday ? "camera.fill" : "camera.aperture"
                        )
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                }
            }
        }
    }
}

private struct DashboardDailyPhotoPreviewTile: View {
    let entry: DailyPhotoEntry
    @ObservedObject var store: DailyPhotoStore
    var emphasizesToday: Bool = false

    private var dateLabel: String {
        if let date = DailyPhotoStore.date(from: entry.ymd) {
            return date.formatted(.dateTime.month(.abbreviated).day())
        }

        return entry.ymd
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.surfaceHighlight.opacity(0.94),
                            AIscendTheme.Colors.surfaceMuted.opacity(0.94)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            if let url = store.imageURL(for: entry) {
                AIscendCachedImage(localURL: url, maxPixelDimension: 560) {
                    Color.clear
                }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            }

            LinearGradient(
                colors: [
                    Color.clear,
                    AIscendTheme.Colors.overlayDark.opacity(0.82)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                if emphasizesToday {
                    Text("TODAY")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                }

                Text(dateLabel)
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
            }
            .padding(AIscendTheme.Spacing.medium)
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(DailyPhotoImageStyle.portraitAspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private struct DashboardDailyPhotoStatPill: View {
    let title: String
    let value: String
    let symbol: String

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                Text(value)
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            Capsule(style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.8))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct DashboardDailyPhotoPlaceholderTile: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        AIscendTheme.Colors.surfaceHighlight.opacity(0.7),
                        AIscendTheme.Colors.surfaceMuted.opacity(0.92)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text("Next day")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                    Text("Waiting")
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .padding(AIscendTheme.Spacing.medium)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
            )
            .frame(maxWidth: .infinity)
            .aspectRatio(DailyPhotoImageStyle.portraitAspectRatio, contentMode: .fit)
    }
}

private struct DailyPhotoArchiveEmptyStrip: View {
    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: "camera.aperture", accent: .dawn, size: 46)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text("No photos saved yet")
                    .aiscendTextStyle(.cardTitle)

                Text("Your archive will start filling in as soon as you save the first daily frame.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            }

            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

struct DailyPhotoCaptureSheet: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    @ObservedObject var store: DailyPhotoStore
    let onDismiss: () -> Void

    @StateObject private var camera = DailyPhotoCameraModel()
    @State private var selectedItem: PhotosPickerItem?
    @State private var showingPhotoLibrary = false
    @State private var isVisible = false
    @State private var cameraRequested = false
    @State private var requestingAccess = false
    @State private var isRetaking = false
    @State private var draft: Draft?
    @State private var isSaving = false
    @State private var feedbackMessage: String?
    @State private var countdown: Int?
    @State private var countdownTask: Task<Void, Never>?

    private struct Draft {
        let image: UIImage
        let fromCamera: Bool
    }

    private var canUseCamera: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    private var authorization: AVAuthorizationStatus {
        AVCaptureDevice.authorizationStatus(for: .video)
    }

    private var showsSavedPhoto: Bool {
        store.hasPhotoToday && !isRetaking && draft == nil
    }

    private var shouldRunCamera: Bool {
        isVisible && scenePhase == .active && cameraRequested && authorization == .authorized
            && !showsSavedPhoto && !showingPhotoLibrary && selectedItem == nil && draft == nil
    }

    private var isBusy: Bool {
        isSaving || selectedItem != nil || camera.isCapturing || requestingAccess
    }

    private var title: String {
        if draft != nil { return "Review photo" }
        if showsSavedPhoto { return "Today's photo" }
        return "Daily photo"
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()

            ScrollView {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    topBar

                    if !showsSavedPhoto && draft == nil {
                        DailyPhotoTipsRow()
                    }

                    photoFrame

                    if !showsSavedPhoto {
                        DailyPhotoPrivacyLine(backsUp: store.backsUpPhotos)
                    }
                }
                .frame(maxWidth: 460)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, AIscendTheme.Spacing.mediumLarge)
                .padding(.bottom, AIscendTheme.Spacing.medium)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                actionBar
            }
        }
        .interactiveDismissDisabled(isSaving)
        .preferredColorScheme(.dark)
        .photosPicker(
            isPresented: $showingPhotoLibrary,
            selection: $selectedItem,
            matching: .images
        )
        .onAppear {
            isVisible = true
            cameraRequested = canUseCamera && authorization == .authorized && !store.hasPhotoToday
        }
        .onChange(of: shouldRunCamera) { _, shouldRun in
            if shouldRun {
                camera.start()
            } else {
                cancelCountdown()
                camera.stop()
            }
        }
        .onChange(of: camera.phase) { _, phase in
            if phase != .ready { cancelCountdown() }
        }
        .onDisappear {
            isVisible = false
            cancelCountdown()
            camera.stop()
        }
        .task(id: selectedItem) {
            guard let selectedItem else { return }
            await importPhoto(from: selectedItem)
        }
    }

    private var topBar: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()).uppercased())
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text(title)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }

            Spacer(minLength: 0)

            let streak = store.currentStreakDays()
            if showsSavedPhoto, streak > 0 {
                Label("\(streak)", systemImage: "flame.fill")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    .background(Capsule().fill(AIscendTheme.Colors.surfaceGlass.opacity(0.88)))
                    .accessibilityLabel("\(streak) day photo streak")
            }

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(AIscendTheme.Colors.surfaceGlass.opacity(0.88)))
            }
            .buttonStyle(.plain)
            .disabled(isSaving)
            .accessibilityLabel("Close")
        }
        .padding(.top, AIscendTheme.Spacing.small)
    }

    private var photoFrame: some View {
        Color.clear
            .aspectRatio(DailyPhotoImageStyle.portraitAspectRatio, contentMode: .fit)
            .overlay {
                ZStack {
                    AIscendTheme.Colors.deepPurpleBlack

                    if selectedItem != nil {
                        SwiftUI.ProgressView("Loading photo…")
                            .tint(AIscendTheme.Colors.textPrimary)
                    } else if let draft {
                        Image(uiImage: draft.image)
                            .resizable()
                            .scaledToFill()
                            .aiscendReplayMask()
                            .accessibilityLabel("Photo preview")
                    } else if showsSavedPhoto, let entry = store.todayEntry {
                        DailyPhotoHeroPreview(entry: entry, store: store)
                            .overlay(alignment: .topTrailing) {
                                Label("Saved", systemImage: "checkmark.circle.fill")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(AIscendTheme.Colors.success)
                                    .padding(10)
                                    .background(.black.opacity(0.65), in: Capsule())
                                    .padding(AIscendTheme.Spacing.medium)
                            }
                    } else {
                        cameraFrame
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }

    private var cameraFrame: some View {
        ZStack {
            if shouldRunCamera {
                ScanFaceGuidedCameraPreview(
                    session: camera.session,
                    isMirrored: true,
                    rotationAngle: DailyPhotoCameraModel.portraitRotation,
                    onPreviewLayer: camera.attachPreviewLayer
                )
                .aiscendReplayMask()
                .accessibilityHidden(true)
            }

            if !canUseCamera {
                cameraMessage("Camera unavailable", symbol: "camera.slash", detail: "Choose a photo from your library.")
            } else if authorization == .denied || authorization == .restricted {
                cameraMessage("Camera access is off", symbol: "video.slash", detail: "Allow camera access in Settings or choose a photo.")
            } else if camera.phase == .interrupted {
                cameraMessage("Camera paused", symbol: "pause.circle", detail: "The camera will restart when it’s available.")
            } else if camera.phase == .failed {
                cameraMessage("Camera isn’t ready", symbol: "exclamationmark.triangle", detail: "Try the camera again or choose a photo.")
            } else if camera.phase == .ready {
                faceGuide
            } else if cameraRequested || requestingAccess {
                SwiftUI.ProgressView("Starting camera…")
            } else {
                cameraMessage("Line up today’s photo", symbol: "camera", detail: "Open the front camera when you’re ready.")
            }
        }
        .tint(AIscendTheme.Colors.textPrimary)
    }

    private var faceGuide: some View {
        GeometryReader { geometry in
            Ellipse()
                .strokeBorder(
                    AIscendTheme.Colors.accentGlow.opacity(0.9),
                    style: StrokeStyle(lineWidth: 2, dash: [9, 7])
                )
                .frame(width: geometry.size.width * 0.64, height: geometry.size.height * 0.69)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityHidden(true)
        }
        .overlay(alignment: .bottom) {
            Text(camera.isCapturing ? "Taking photo…" : countdown == nil ? "Fit your face in the oval" : "Hold still")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.black.opacity(0.65), in: Capsule())
                .padding(.bottom, AIscendTheme.Spacing.medium)
        }
        .overlay {
            if let countdown {
                Text(countdown, format: .number)
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .frame(width: 102, height: 102)
                    .background(.black.opacity(0.65), in: Circle())
                    .accessibilityLabel("Taking photo in \(countdown)")
            }
        }
        .foregroundStyle(AIscendTheme.Colors.textPrimary)
    }

    private func cameraMessage(_ title: String, symbol: String, detail: String) -> some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .accessibilityHidden(true)
            Text(title)
                .aiscendTextStyle(.cardTitle)
            Text(detail)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, AIscendTheme.Spacing.large)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AIscendTheme.Colors.deepPurpleBlack.opacity(0.88))
    }

    private var actionBar: some View {
        VStack(spacing: AIscendTheme.Spacing.xSmall) {
            if let feedbackMessage {
                feedbackBanner(feedbackMessage)
            }

            if let draft {
                primaryButton(isSaving ? "Saving photo…" : "Use Photo", symbol: "checkmark") {
                    savePhoto(draft)
                }
                quietButton(draft.fromCamera ? "Retake" : "Choose another", symbol: draft.fromCamera ? "camera" : "photo") {
                    if draft.fromCamera {
                        self.draft = nil
                        feedbackMessage = nil
                    } else {
                        openPhotoLibrary()
                    }
                }
            } else if showsSavedPhoto {
                primaryButton("Done", symbol: "checkmark", action: onDismiss)
                HStack(spacing: AIscendTheme.Spacing.large) {
                    if canUseCamera {
                        quietButton("Retake", symbol: "camera") {
                            isRetaking = true
                            requestCamera()
                        }
                    }
                    quietButton("Choose another", symbol: "photo", action: openPhotoLibrary)
                }
            } else {
                cameraActions
            }
        }
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, AIscendTheme.Spacing.mediumLarge)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(AIscendTheme.Colors.deepPurpleBlack.ignoresSafeArea())
    }

    @ViewBuilder
    private var cameraActions: some View {
        if countdown != nil {
            primaryButton("Cancel Timer", symbol: "xmark", action: cancelCountdown)
        } else if !canUseCamera {
            primaryButton("Choose from Photos", symbol: "photo", action: openPhotoLibrary)
        } else {
            if authorization == .denied || authorization == .restricted {
                primaryButton("Open Settings", symbol: "gearshape", action: openAppSettings)
            } else if !cameraRequested {
                primaryButton("Open Camera", symbol: "camera", action: requestCamera)
            } else if camera.phase == .failed {
                primaryButton("Retry Camera", symbol: "arrow.clockwise") {
                    feedbackMessage = nil
                    camera.start()
                }
            } else {
                primaryButton(camera.isCapturing ? "Taking Photo…" : "Take Photo", symbol: "camera.fill", action: startCountdown)
                    .disabled(camera.phase != .ready)
                    .accessibilityHint("Starts a three-second timer")
            }
            quietButton("Choose from Photos", symbol: "photo", action: openPhotoLibrary)
        }

        if isRetaking && countdown == nil {
            quietButton("Keep current photo", symbol: "chevron.backward") {
                isRetaking = false
                feedbackMessage = nil
            }
        }
    }

    private func primaryButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            AIscendButtonLabel(title: title, leadingSymbol: symbol)
        }
        .buttonStyle(AIscendButtonStyle(variant: .primary))
        .disabled(isBusy)
    }

    private func quietButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
    }

    private func feedbackBanner(_ message: String) -> some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(AIscendTheme.Colors.accentGlow)

            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }

    private func openPhotoLibrary() {
        guard !isBusy else { return }
        feedbackMessage = nil
        cancelCountdown()
        showingPhotoLibrary = true
    }

    private func requestCamera() {
        guard canUseCamera, !requestingAccess else { return }
        feedbackMessage = nil
        cameraRequested = true

        if authorization == .notDetermined {
            requestingAccess = true
            Task { @MainActor in
                _ = await AVCaptureDevice.requestAccess(for: .video)
                requestingAccess = false
            }
        }
    }

    private func startCountdown() {
        guard shouldRunCamera, camera.phase == .ready, !isBusy, countdownTask == nil else { return }
        feedbackMessage = nil
        countdown = 3
        AIscendHaptics.lightTap()

        countdownTask = Task { @MainActor in
            for remaining in [2, 1, 0] {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                guard shouldRunCamera, camera.phase == .ready else {
                    cancelCountdown()
                    return
                }
                countdown = remaining == 0 ? nil : remaining
            }
            countdownTask = nil

            camera.capture { image in
                if let image {
                    draft = Draft(image: image, fromCamera: true)
                } else {
                    feedbackMessage = "That photo couldn’t be taken. Try again."
                }
            }
        }
    }

    private func cancelCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
        countdown = nil
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        cameraRequested = true
        openURL(url)
    }

    @MainActor
    private func importPhoto(from item: PhotosPickerItem) async {
        defer {
            if selectedItem == item { selectedItem = nil }
        }

        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                if !Task.isCancelled { feedbackMessage = "That photo couldn’t be loaded." }
                return
            }

            let image = await Task.detached(priority: .userInitiated) {
                UIImage(data: data)?.aiscendDailyPhotoCropped()
            }.value

            guard !Task.isCancelled else { return }
            if let image {
                draft = Draft(image: image, fromCamera: false)
            } else {
                feedbackMessage = "That photo format isn’t supported."
            }
        } catch {
            if !Task.isCancelled { feedbackMessage = "That photo couldn’t be loaded. Try another photo." }
        }
    }

    private func savePhoto(_ draft: Draft) {
        guard !isBusy else { return }
        isSaving = true
        feedbackMessage = nil

        Task { @MainActor in
            defer { isSaving = false }
            let data = await Task.detached(priority: .userInitiated) {
                draft.image.jpegData(compressionQuality: 0.82)
            }.value

            guard let data else {
                feedbackMessage = "That photo couldn’t be prepared. Try another photo."
                return
            }
            do {
                _ = try store.saveTodayPhoto(data: data)
                self.draft = nil
                isRetaking = false
                cameraRequested = false
            } catch {
                feedbackMessage = "That photo couldn’t be saved. Try again."
            }
        }
    }
}

/// Owns the front camera session for the Daily Photo sheet. Session changes run
/// on a shared serial queue so a new sheet waits for the previous one to stop.
private final class DailyPhotoCameraModel: NSObject, ObservableObject {
    enum Phase: Equatable {
        case idle, starting, ready, interrupted, failed
    }

    static let portraitRotation: CGFloat = 90
    private static let sessionQueue = DispatchQueue(label: "uk.co.aiscend.daily-photo.camera")

    let session = AVCaptureSession()
    @Published private(set) var phase = Phase.idle
    @Published private(set) var isCapturing = false

    private let photoOutput = AVCapturePhotoOutput()
    private lazy var readiness = AVCapturePhotoOutputReadinessCoordinator(photoOutput: photoOutput)
    private weak var previewLayer: AVCaptureVideoPreviewLayer?
    private var didConfigure = false
    private var observers: [NSObjectProtocol] = []
    private var startupTask: Task<Void, Never>?
    private var startupID: UUID?
    private var didStartSession = false
    private var captureTimeout: Task<Void, Never>?
    private var captureID: Int64?
    private var capturedImage: UIImage?
    private var onPhoto: ((UIImage?) -> Void)?

    override init() {
        super.init()
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: session, queue: .main) { [weak self] _ in
                guard let self, self.phase == .starting || self.phase == .ready else { return }
                self.cancelStartup()
                self.phase = .interrupted
                self.finishCapture(with: nil)
            },
            center.addObserver(forName: AVCaptureSession.interruptionEndedNotification, object: session, queue: .main) { [weak self] _ in
                if self?.phase == .interrupted { self?.start() }
            },
            center.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: .main) { [weak self] _ in
                guard let self, self.phase != .idle, self.phase != .failed else { return }
                self.fail()
            }
        ]
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    func attachPreviewLayer(_ layer: AVCaptureVideoPreviewLayer) {
        previewLayer = layer
    }

    func start() {
        guard phase != .starting, phase != .ready else { return }
        phase = .starting
        let id = UUID()
        startupID = id
        didStartSession = false

        Self.sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.configureIfNeeded(), !self.session.isRunning {
                self.session.startRunning()
            }
            let running = self.session.isRunning
            DispatchQueue.main.async {
                guard self.startupID == id else { return }
                self.didStartSession = running
                if !running { self.fail() }
            }
        }

        // startRunning can return before the preview displays its first frame.
        startupTask = Task { @MainActor [weak self] in
            for _ in 0..<60 {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled, let self else { return }
                if self.didStartSession, self.previewLayer?.isPreviewing == true,
                   self.readiness.captureReadiness == .ready {
                    self.phase = .ready
                    self.cancelStartup()
                    return
                }
            }
            self?.fail()
        }
    }

    func stop() {
        guard phase != .idle else { return }
        phase = .idle
        cancelStartup()
        clearCapture()
        stopSession()
    }

    func capture(_ completion: @escaping (UIImage?) -> Void) {
        guard phase == .ready, !isCapturing else {
            completion(nil)
            return
        }
        guard previewLayer?.isPreviewing == true, readiness.captureReadiness == .ready else {
            fail()
            completion(nil)
            return
        }

        let settings = AVCapturePhotoSettings()
        let id = settings.uniqueID
        captureID = id
        isCapturing = true
        onPhoto = completion

        Self.sessionQueue.async { [weak self] in
            guard let self else { return }
            // The video connection can disappear between a shutter tap and this request.
            guard !self.session.isInterrupted, self.photoOutput.connection(with: .video)?.isActive == true else {
                DispatchQueue.main.async {
                    if self.captureID == id { self.fail() }
                }
                return
            }
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }

        captureTimeout = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled, let self, self.captureID == id else { return }
            self.fail()
        }
    }

    private func fail() {
        phase = .failed
        cancelStartup()
        finishCapture(with: nil)
        stopSession()
    }

    private func cancelStartup() {
        startupID = nil
        startupTask?.cancel()
        startupTask = nil
    }

    private func stopSession() {
        Self.sessionQueue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }

    private func clearCapture() {
        captureTimeout?.cancel()
        captureTimeout = nil
        captureID = nil
        capturedImage = nil
        onPhoto = nil
        isCapturing = false
    }

    private func finishCapture(with image: UIImage?) {
        let completion = onPhoto
        clearCapture()
        completion?(image)
    }

    private func configureIfNeeded() -> Bool {
        guard !didConfigure else { return true }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input),
              session.canAddOutput(photoOutput) else {
            return false
        }

        session.addInput(input)
        session.addOutput(photoOutput)
        if let connection = photoOutput.connection(with: .video) {
            if connection.isVideoRotationAngleSupported(Self.portraitRotation) {
                connection.videoRotationAngle = Self.portraitRotation
            }
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = true
            }
        }
        didConfigure = true
        return true
    }
}

extension DailyPhotoCameraModel: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let data = photo.fileDataRepresentation() else { return }
        let id = photo.resolvedSettings.uniqueID
        let image = UIImage(data: data)?.aiscendDailyPhotoCropped()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.captureID == id else { return }
            self.capturedImage = image
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        let id = resolvedSettings.uniqueID
        DispatchQueue.main.async { [weak self] in
            guard let self, self.captureID == id else { return }
            self.finishCapture(with: error == nil ? self.capturedImage : nil)
        }
    }
}

/// What makes two photos fair to compare, cut to three glanceable chips. Saved photos
/// are only cropped and resized, never smoothed or filtered.
private struct DailyPhotoTipsRow: View {
    private let tips: [(symbol: String, text: String)] = [
        ("sun.max.fill", "Daylight"),
        ("iphone", "Eye level"),
        ("face.smiling", "Neutral face")
    ]

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            ForEach(tips, id: \.text) { tip in
                Label(tip.text, systemImage: tip.symbol)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background(Capsule().fill(Color.white.opacity(0.06)))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Tips: daylight, phone at eye level, neutral face")
        .accessibilityIdentifier("daily-photo-consistency-guide")
    }
}

private struct DailyPhotoHeroPreview: View {
    let entry: DailyPhotoEntry
    @ObservedObject var store: DailyPhotoStore

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            let localURL = store.imageURL(for: entry)
            AIscendCachedImage(localURL: localURL, remoteURL: localURL == nil ? entry.remotePhotoURL : nil, maxPixelDimension: 900) {
                DailyPhotoImageLoadingPlaceholder(symbol: "photo")
            }
            .aiscendReplayMask()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            LinearGradient(
                colors: [
                    Color.clear,
                    AIscendTheme.Colors.overlayDark
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(entry.createdAt.formatted(date: .omitted, time: .shortened))
                    .aiscendTextStyle(.cardTitle)
            }
            .padding(AIscendTheme.Spacing.medium)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

private struct DailyPhotoSheetCard<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            content
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .frame(maxWidth: .infinity, alignment: .leading)
        .aiscendPanel(.elevated)
    }
}

struct AIscendEditedCameraPicker: UIViewControllerRepresentable {
    var preferredCameraDevice: UIImagePickerController.CameraDevice = .front
    var guide: ScanCaptureGuide? = nil
    let onImagePicked: (UIImage) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onImagePicked: onImagePicked, onCancel: onCancel)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.modalPresentationStyle = .fullScreen
        picker.allowsEditing = true
        picker.delegate = context.coordinator
        // Keeps the live camera out of PostHog session replay.
        picker.view.accessibilityIdentifier = "ph-no-capture"

        if UIImagePickerController.isCameraDeviceAvailable(preferredCameraDevice) {
            picker.cameraDevice = preferredCameraDevice
        }

        if let guide {
            let overlayView = ScanCameraGuideOverlayView(guide: guide)
            overlayView.frame = UIScreen.main.bounds
            overlayView.backgroundColor = .clear
            overlayView.isUserInteractionEnabled = false
            picker.cameraOverlayView = overlayView
        }

        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        private let onImagePicked: (UIImage) -> Void
        private let onCancel: () -> Void

        init(
            onImagePicked: @escaping (UIImage) -> Void,
            onCancel: @escaping () -> Void
        ) {
            self.onImagePicked = onImagePicked
            self.onCancel = onCancel
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onCancel()
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = (info[.editedImage] ?? info[.originalImage]) as? UIImage {
                onImagePicked(image)
            } else {
                onCancel()
            }
        }
    }
}

private final class ScanCameraGuideOverlayView: UIView {
    private let guide: ScanCaptureGuide
    private let accent = UIColor(red: 0.63, green: 0.47, blue: 1.0, alpha: 1.0)
    private let cyan = UIColor(red: 0.39, green: 0.86, blue: 1.0, alpha: 1.0)
    private let mint = UIColor(red: 0.39, green: 0.95, blue: 0.74, alpha: 1.0)

    init(guide: ScanCaptureGuide) {
        self.guide = guide
        super.init(frame: .zero)
        isOpaque = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        self.guide = .front
        super.init(coder: coder)
        isOpaque = false
        contentMode = .redraw
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else {
            return
        }

        let guideRect = CGRect(
            x: rect.midX - min(rect.width * 0.34, 150),
            y: rect.midY - min(rect.height * 0.25, 230),
            width: min(rect.width * 0.68, 300),
            height: min(rect.height * 0.50, 460)
        )

        context.setFillColor(UIColor.black.withAlphaComponent(0.46).cgColor)
        context.fill(rect)

        let focusRect = guideRect.insetBy(dx: -22, dy: -26)
        let focusPath = UIBezierPath(roundedRect: focusRect, cornerRadius: 34)
        context.saveGState()
        context.setBlendMode(.clear)
        UIColor.clear.setFill()
        focusPath.fill()
        context.restoreGState()

        UIColor.white.withAlphaComponent(0.10).setStroke()
        focusPath.lineWidth = 1
        focusPath.stroke()

        if let overlayArtworkImage = guide.overlayArtworkImage {
            drawOverlayArtwork(overlayArtworkImage, in: guideRect)
        } else {
            drawBlueprintMesh(in: guideRect)

            let path = UIBezierPath()
            switch guide {
            case .front:
                drawFrontGuide(in: guideRect, path: path)
            case .side:
                drawSideGuide(in: guideRect, path: path)
            }

            accent.withAlphaComponent(0.22).setStroke()
            path.lineWidth = 12
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.stroke()

            UIColor.white.withAlphaComponent(0.94).setStroke()
            path.lineWidth = 3.5
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.stroke()

            drawAlignmentLines(in: guideRect)
            drawLandmarks(in: guideRect)
        }

        drawCornerBrackets(in: focusRect)
        drawInstruction(in: rect)
        if guide == .front {
            drawFaceHelperChecklist(in: rect)
        }
    }

    private func drawOverlayArtwork(_ image: UIImage, in rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else {
            return
        }

        context.saveGState()
        UIBezierPath(roundedRect: rect, cornerRadius: 18).addClip()
        image.draw(in: aspectFillRect(for: image.size, inside: rect), blendMode: .normal, alpha: 0.94)
        context.restoreGState()
    }

    private func aspectFillRect(for imageSize: CGSize, inside rect: CGRect) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else {
            return rect
        }

        let scale = max(rect.width / imageSize.width, rect.height / imageSize.height)
        let width = imageSize.width * scale
        let height = imageSize.height * scale

        return CGRect(
            x: rect.midX - width / 2,
            y: rect.midY - height / 2,
            width: width,
            height: height
        )
    }

    private func drawBlueprintMesh(in rect: CGRect) {
        let w = rect.width
        let h = rect.height
        let path = UIBezierPath()

        switch guide {
        case .front:
            let points = [
                CGPoint(x: 0.50, y: 0.08),
                CGPoint(x: 0.23, y: 0.39),
                CGPoint(x: 0.77, y: 0.39),
                CGPoint(x: 0.31, y: 0.66),
                CGPoint(x: 0.69, y: 0.66),
                CGPoint(x: 0.50, y: 0.92),
                CGPoint(x: 0.50, y: 0.54)
            ].map { CGPoint(x: rect.minX + w * $0.x, y: rect.minY + h * $0.y) }
            for line in [(0, 1), (0, 2), (1, 3), (2, 4), (3, 5), (4, 5), (1, 6), (2, 6), (3, 6), (4, 6), (3, 4)] {
                path.move(to: points[line.0])
                path.addLine(to: points[line.1])
            }
        case .side:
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
            for line in [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 8), (7, 0), (7, 6), (6, 5), (6, 8), (6, 3), (6, 2), (7, 2), (1, 3), (3, 5)] {
                path.move(to: points[line.0])
                path.addLine(to: points[line.1])
            }
        }

        UIColor.white.withAlphaComponent(0.24).setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    private func drawFrontGuide(in rect: CGRect, path: UIBezierPath) {
        let w = rect.width
        let h = rect.height

        path.move(to: CGPoint(x: rect.minX + w * 0.50, y: rect.minY + h * 0.09))
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.74, y: rect.minY + h * 0.38),
            controlPoint1: CGPoint(x: rect.minX + w * 0.64, y: rect.minY + h * 0.08),
            controlPoint2: CGPoint(x: rect.minX + w * 0.74, y: rect.minY + h * 0.20)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.62, y: rect.minY + h * 0.66),
            controlPoint1: CGPoint(x: rect.minX + w * 0.74, y: rect.minY + h * 0.52),
            controlPoint2: CGPoint(x: rect.minX + w * 0.70, y: rect.minY + h * 0.62)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.50, y: rect.minY + h * 0.75),
            controlPoint1: CGPoint(x: rect.minX + w * 0.58, y: rect.minY + h * 0.71),
            controlPoint2: CGPoint(x: rect.minX + w * 0.54, y: rect.minY + h * 0.75)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.38, y: rect.minY + h * 0.66),
            controlPoint1: CGPoint(x: rect.minX + w * 0.46, y: rect.minY + h * 0.75),
            controlPoint2: CGPoint(x: rect.minX + w * 0.42, y: rect.minY + h * 0.71)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.26, y: rect.minY + h * 0.38),
            controlPoint1: CGPoint(x: rect.minX + w * 0.30, y: rect.minY + h * 0.62),
            controlPoint2: CGPoint(x: rect.minX + w * 0.26, y: rect.minY + h * 0.52)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.50, y: rect.minY + h * 0.09),
            controlPoint1: CGPoint(x: rect.minX + w * 0.26, y: rect.minY + h * 0.20),
            controlPoint2: CGPoint(x: rect.minX + w * 0.36, y: rect.minY + h * 0.08)
        )

        path.move(to: CGPoint(x: rect.minX + w * 0.34, y: rect.minY + h * 0.72))
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.66, y: rect.minY + h * 0.72),
            controlPoint1: CGPoint(x: rect.minX + w * 0.41, y: rect.minY + h * 0.82),
            controlPoint2: CGPoint(x: rect.minX + w * 0.59, y: rect.minY + h * 0.82)
        )

        path.move(to: CGPoint(x: rect.minX + w * 0.42, y: rect.minY + h * 0.42))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.46, y: rect.minY + h * 0.42))
        path.move(to: CGPoint(x: rect.minX + w * 0.54, y: rect.minY + h * 0.42))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.58, y: rect.minY + h * 0.42))

        path.move(to: CGPoint(x: rect.minX + w * 0.50, y: rect.minY + h * 0.43))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.50, y: rect.minY + h * 0.56))
        path.move(to: CGPoint(x: rect.minX + w * 0.43, y: rect.minY + h * 0.61))
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.57, y: rect.minY + h * 0.61),
            controlPoint1: CGPoint(x: rect.minX + w * 0.47, y: rect.minY + h * 0.64),
            controlPoint2: CGPoint(x: rect.minX + w * 0.53, y: rect.minY + h * 0.64)
        )
    }

    private func drawSideGuide(in rect: CGRect, path: UIBezierPath) {
        let w = rect.width
        let h = rect.height

        path.move(to: CGPoint(x: rect.minX + w * 0.45, y: rect.minY + h * 0.10))
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.32, y: rect.minY + h * 0.55),
            controlPoint1: CGPoint(x: rect.minX + w * 0.16, y: rect.minY + h * 0.14),
            controlPoint2: CGPoint(x: rect.minX + w * 0.16, y: rect.minY + h * 0.44)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.47, y: rect.minY + h * 0.72),
            controlPoint1: CGPoint(x: rect.minX + w * 0.34, y: rect.minY + h * 0.64),
            controlPoint2: CGPoint(x: rect.minX + w * 0.40, y: rect.minY + h * 0.70)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.76, y: rect.minY + h * 0.60),
            controlPoint1: CGPoint(x: rect.minX + w * 0.60, y: rect.minY + h * 0.74),
            controlPoint2: CGPoint(x: rect.minX + w * 0.70, y: rect.minY + h * 0.66)
        )
        path.addLine(to: CGPoint(x: rect.minX + w * 0.62, y: rect.minY + h * 0.55))
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.72, y: rect.minY + h * 0.45),
            controlPoint1: CGPoint(x: rect.minX + w * 0.70, y: rect.minY + h * 0.54),
            controlPoint2: CGPoint(x: rect.minX + w * 0.76, y: rect.minY + h * 0.50)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.62, y: rect.minY + h * 0.36),
            controlPoint1: CGPoint(x: rect.minX + w * 0.66, y: rect.minY + h * 0.42),
            controlPoint2: CGPoint(x: rect.minX + w * 0.63, y: rect.minY + h * 0.40)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.45, y: rect.minY + h * 0.10),
            controlPoint1: CGPoint(x: rect.minX + w * 0.65, y: rect.minY + h * 0.22),
            controlPoint2: CGPoint(x: rect.minX + w * 0.60, y: rect.minY + h * 0.11)
        )

        path.move(to: CGPoint(x: rect.minX + w * 0.39, y: rect.minY + h * 0.69))
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.68, y: rect.minY + h * 0.86),
            controlPoint1: CGPoint(x: rect.minX + w * 0.45, y: rect.minY + h * 0.78),
            controlPoint2: CGPoint(x: rect.minX + w * 0.56, y: rect.minY + h * 0.86)
        )

        path.move(to: CGPoint(x: rect.minX + w * 0.57, y: rect.minY + h * 0.36))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.62, y: rect.minY + h * 0.36))
    }

    private func drawAlignmentLines(in rect: CGRect) {
        let w = rect.width
        let h = rect.height
        let path = UIBezierPath()

        path.move(to: CGPoint(x: rect.midX, y: rect.minY + h * 0.08))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY + h * 0.88))
        path.move(to: CGPoint(x: rect.minX + w * 0.16, y: rect.minY + h * 0.42))
        path.addLine(to: CGPoint(x: rect.maxX - w * 0.16, y: rect.minY + h * 0.42))
        path.move(to: CGPoint(x: rect.minX + w * 0.20, y: rect.minY + h * 0.68))
        path.addLine(to: CGPoint(x: rect.maxX - w * 0.20, y: rect.minY + h * 0.68))

        cyan.withAlphaComponent(0.30).setStroke()
        path.lineWidth = 1
        path.setLineDash([6, 7], count: 2, phase: 0)
        path.stroke()

        let scanLine = UIBezierPath()
        scanLine.move(to: CGPoint(x: rect.minX + w * 0.13, y: rect.minY + h * 0.53))
        scanLine.addLine(to: CGPoint(x: rect.maxX - w * 0.13, y: rect.minY + h * 0.53))
        accent.withAlphaComponent(0.64).setStroke()
        scanLine.lineWidth = 2
        scanLine.stroke()
    }

    private func drawLandmarks(in rect: CGRect) {
        let points: [CGPoint]

        switch guide {
        case .front:
            points = [
                CGPoint(x: 0.50, y: 0.08),
                CGPoint(x: 0.23, y: 0.39),
                CGPoint(x: 0.77, y: 0.39),
                CGPoint(x: 0.38, y: 0.42),
                CGPoint(x: 0.62, y: 0.42),
                CGPoint(x: 0.50, y: 0.52),
                CGPoint(x: 0.43, y: 0.61),
                CGPoint(x: 0.57, y: 0.61),
                CGPoint(x: 0.50, y: 0.72),
                CGPoint(x: 0.30, y: 0.52),
                CGPoint(x: 0.70, y: 0.52),
                CGPoint(x: 0.31, y: 0.66),
                CGPoint(x: 0.69, y: 0.66),
                CGPoint(x: 0.50, y: 0.92)
            ]
        case .side:
            points = [
                CGPoint(x: 0.48, y: 0.08),
                CGPoint(x: 0.45, y: 0.12),
                CGPoint(x: 0.62, y: 0.36),
                CGPoint(x: 0.72, y: 0.45),
                CGPoint(x: 0.62, y: 0.55),
                CGPoint(x: 0.47, y: 0.72),
                CGPoint(x: 0.34, y: 0.55),
                CGPoint(x: 0.79, y: 0.64),
                CGPoint(x: 0.52, y: 0.94)
            ]
        }

        for (index, point) in points.enumerated() {
            let center = CGPoint(
                x: rect.minX + rect.width * point.x,
                y: rect.minY + rect.height * point.y
            )
            let radius: CGFloat = index < 2 ? 4.4 : 3.5
            let landmark = UIBezierPath(ovalIn: CGRect(
                x: center.x - radius,
                y: center.y - radius,
                width: radius * 2,
                height: radius * 2
            ))

            (index < 2 ? mint : accent).withAlphaComponent(0.95).setFill()
            landmark.fill()
            cyan.withAlphaComponent(0.38).setStroke()
            landmark.lineWidth = 1
            landmark.stroke()
        }
    }

    private func drawCornerBrackets(in rect: CGRect) {
        let path = UIBezierPath()
        let length: CGFloat = 34
        let radius: CGFloat = 4

        path.move(to: CGPoint(x: rect.minX, y: rect.minY + length))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addQuadCurve(to: CGPoint(x: rect.minX + radius, y: rect.minY), controlPoint: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + length, y: rect.minY))

        path.move(to: CGPoint(x: rect.maxX - length, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + radius), controlPoint: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + length))

        path.move(to: CGPoint(x: rect.minX, y: rect.maxY - length))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - radius))
        path.addQuadCurve(to: CGPoint(x: rect.minX + radius, y: rect.maxY), controlPoint: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + length, y: rect.maxY))

        path.move(to: CGPoint(x: rect.maxX - length, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY - radius), controlPoint: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - length))

        accent.withAlphaComponent(0.86).setStroke()
        path.lineWidth = 3
        path.lineCapStyle = .round
        path.stroke()
    }

    private func drawInstruction(in rect: CGRect) {
        let text = guide.instruction as NSString
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center

        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 15, weight: .semibold),
            .foregroundColor: UIColor.white,
            .paragraphStyle: paragraph
        ]

        let textRect = CGRect(
            x: rect.minX + 32,
            y: rect.maxY - 150,
            width: rect.width - 64,
            height: 56
        )

        let backgroundPath = UIBezierPath(roundedRect: textRect.insetBy(dx: -14, dy: -10), cornerRadius: 18)
        UIColor.black.withAlphaComponent(0.46).setFill()
        backgroundPath.fill()
        accent.withAlphaComponent(0.28).setStroke()
        backgroundPath.lineWidth = 1
        backgroundPath.stroke()
        text.draw(in: textRect, withAttributes: attributes)
    }

    private func drawFaceHelperChecklist(in rect: CGRect) {
        let items = ["✓ One face visible", "✓ Good lighting", "✓ Looking forward"]
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .left

        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 13, weight: .bold),
            .foregroundColor: UIColor.white,
            .paragraphStyle: paragraph
        ]

        let text = items.joined(separator: "\n") as NSString
        let checklistRect = CGRect(
            x: rect.minX + 28,
            y: rect.minY + 74,
            width: min(210, rect.width - 56),
            height: 76
        )

        let backgroundPath = UIBezierPath(roundedRect: checklistRect.insetBy(dx: -12, dy: -10), cornerRadius: 18)
        UIColor.black.withAlphaComponent(0.42).setFill()
        backgroundPath.fill()
        mint.withAlphaComponent(0.34).setStroke()
        backgroundPath.lineWidth = 1
        backgroundPath.stroke()
        text.draw(in: checklistRect, withAttributes: attributes)
    }
}

/// Progress photos: before/after on top, then every saved day grouped by week.
/// Images come from disk through `AIscendCachedImage` (downsampled + memory cached), so no
/// Firestore reads happen here; the store already restored the entries.
struct DailyPhotoArchiveView: View {
    @ObservedObject var store: DailyPhotoStore
    var isPremium: Bool = false
    var onRequestPremiumFeature: (AIScendPremiumFeature, String) -> Void = { _, _ in }
    let onDismiss: () -> Void

    @State private var viewerEntryID: DailyPhotoEntry.ID?
    @State private var showingCaptureSheet = false
    @State private var beforeID: DailyPhotoEntry.ID?
    @State private var afterID: DailyPhotoEntry.ID?
    @State private var choosingComparison = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)

    private var newestFirst: [DailyPhotoEntry] { store.sortedEntries(order: .newestFirst) }

    private var beforeEntry: DailyPhotoEntry? {
        newestFirst.first { $0.id == beforeID } ?? newestFirst.last
    }

    private var afterEntry: DailyPhotoEntry? {
        newestFirst.first { $0.id == afterID } ?? newestFirst.first
    }

    /// A streak isn't broken until today ends, so count from yesterday while today is open.
    private var streakDays: Int {
        let today = store.currentStreakDays()
        guard today == 0, let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now) else { return today }
        return store.currentStreakDays(now: yesterday)
    }

    private var weeks: [DailyPhotoWeek] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: newestFirst) { entry in
            calendar.dateInterval(of: .weekOfYear, for: entry.date ?? entry.createdAt)?.start ?? .distantPast
        }
        return grouped.keys.sorted(by: >).map { DailyPhotoWeek(start: $0, entries: grouped[$0] ?? []) }
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    topBar

                    if newestFirst.isEmpty {
                        emptyState
                    } else {
                        statsRow
                        compareSection
                        ForEach(weeks) { week in
                            weekSection(start: week.start, entries: week.entries)
                        }
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.medium)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .fullScreenCover(isPresented: $showingCaptureSheet) {
            DailyPhotoCaptureSheet(store: store, onDismiss: { showingCaptureSheet = false })
        }
        .fullScreenCover(item: Binding(
            get: { viewerEntryID.map(DailyPhotoViewerSelection.init) },
            set: { viewerEntryID = $0?.id }
        )) { selection in
            DailyPhotoFullScreenViewer(store: store, selection: selection.id) { viewerEntryID = nil }
        }
    }

    private var topBar: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            AIscendTopBarButton(symbol: "chevron.left", action: onDismiss)
                .accessibilityLabel("Back")

            VStack(alignment: .leading, spacing: 2) {
                Text("Progress photos")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(store.hasPhotoToday ? "Today's photo is in" : "Today's photo is still open")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            }

            Spacer(minLength: 0)

            AIscendTopBarButton(
                symbol: store.hasPhotoToday ? "camera.rotate.fill" : "camera.fill",
                highlighted: !store.hasPhotoToday,
                action: { showingCaptureSheet = true }
            )
            .accessibilityLabel(store.hasPhotoToday ? "Retake today's photo" : "Take today's photo")
        }
    }

    private var statsRow: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            statTile(value: "\(store.captureCount)", label: store.captureCount == 1 ? "day saved" : "days saved", symbol: "photo.stack.fill")
            statTile(value: "\(streakDays)", label: "day streak", symbol: "flame.fill")
            if let delta = scoreDelta {
                statTile(value: String(format: "%+.1f", delta), label: "scan change", symbol: "chart.line.uptrend.xyaxis")
            } else {
                statTile(value: "\(daysSinceFirst)", label: "days tracked", symbol: "calendar")
            }
        }
    }

    /// First vs latest linked scan score, only when both photos really have one.
    private var scoreDelta: Double? {
        let scored = newestFirst.compactMap(\.linkedScanScore)
        guard scored.count >= 2, let latest = scored.first, let first = scored.last else { return nil }
        return latest - first
    }

    private var daysSinceFirst: Int {
        guard let first = newestFirst.last?.date else { return 0 }
        return (Calendar.current.dateComponents([.day], from: first, to: .now).day ?? 0) + 1
    }

    private func statTile(value: String, label: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text(label)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.6))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var compareSection: some View {
        if newestFirst.count < 2 {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: "rectangle.split.2x1")
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text("Save one more day to unlock before and after.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            }
            .padding(AIscendTheme.Spacing.medium)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.6))
            )
        } else if let before = beforeEntry, let after = afterEntry {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Before / after")
                        .aiscendTextStyle(.cardTitle)
                    Spacer()
                    Button(choosingComparison ? "Done" : "Change days") {
                        withAnimation(AIscendTheme.Motion.reveal) { choosingComparison.toggle() }
                    }
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(minHeight: 44)
                }

                AIscendBeforeAfterSlider(beforeDate: before.date, afterDate: after.date) {
                    DailyPhotoComparisonImage(entry: before, store: store)
                } after: {
                    DailyPhotoComparisonImage(entry: after, store: store)
                }
                .id("\(before.id)|\(after.id)")

                if choosingComparison {
                    DailyPhotoComparisonPicker(
                        title: "Before",
                        entries: newestFirst,
                        selection: Binding(get: { before.id }, set: { beforeID = $0 })
                    )
                    DailyPhotoComparisonPicker(
                        title: "After",
                        entries: newestFirst,
                        selection: Binding(get: { after.id }, set: { afterID = $0 })
                    )
                }

                Text(comparisonCaption(before: before, after: after))
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            }
        }
    }

    private func comparisonCaption(before: DailyPhotoEntry, after: DailyPhotoEntry) -> String {
        var parts: [String] = []
        if let start = before.date, let end = after.date {
            let days = abs(Calendar.current.dateComponents([.day], from: start, to: end).day ?? 0)
            parts.append(days == 1 ? "1 day apart" : "\(days) days apart")
        }
        if let startScore = before.linkedScanScore, let endScore = after.linkedScanScore {
            parts.append(String(format: "scan %.1f → %.1f", startScore, endScore))
        }
        parts.append("Drag to compare")
        return parts.joined(separator: " · ")
    }

    private func weekSection(start: Date, entries: [DailyPhotoEntry]) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack {
                Text(weekTitle(for: start))
                    .aiscendTextStyle(.cardTitle)
                Spacer()
                Text("\(entries.count)/7")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .accessibilityLabel("\(entries.count) of 7 days")
            }

            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(entries) { entry in
                    Button {
                        viewerEntryID = entry.id
                    } label: {
                        DailyPhotoWeekTile(entry: entry, store: store)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func weekTitle(for start: Date) -> String {
        let calendar = Calendar.current
        let thisWeek = calendar.dateInterval(of: .weekOfYear, for: .now)?.start
        if start == thisWeek { return "This week" }
        if let thisWeek, start == calendar.date(byAdding: .weekOfYear, value: -1, to: thisWeek) { return "Last week" }
        let end = calendar.date(byAdding: .day, value: 6, to: start) ?? start
        return "\(start.formatted(.dateTime.month(.abbreviated).day())) – \(end.formatted(.dateTime.month(.abbreviated).day()))"
    }

    private var emptyState: some View {
        VStack(spacing: AIscendTheme.Spacing.medium) {
            CendiView(mood: .happy, size: 120)
                .padding(.top, AIscendTheme.Spacing.xLarge)
            Text("Your first photo starts the timeline")
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .multilineTextAlignment(.center)
            Text("One photo a day, same light, same angle. After two days you can drag between before and after.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .multilineTextAlignment(.center)
            Button(action: { showingCaptureSheet = true }) {
                AIscendButtonLabel(title: "Take Today's Photo", leadingSymbol: "camera.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .padding(.top, AIscendTheme.Spacing.small)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct DailyPhotoWeek: Identifiable {
    let start: Date
    let entries: [DailyPhotoEntry]
    var id: Date { start }
}

private struct DailyPhotoViewerSelection: Identifiable {
    let id: DailyPhotoEntry.ID
}

private struct DailyPhotoWeekTile: View {
    let entry: DailyPhotoEntry
    @ObservedObject var store: DailyPhotoStore

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            AIscendTheme.Colors.deepPurpleBlack
            let localURL = store.imageURL(for: entry)
            AIscendCachedImage(localURL: localURL, remoteURL: localURL == nil ? entry.remotePhotoURL : nil, maxPixelDimension: 300) {
                Color.clear
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)

            Text(entry.date?.formatted(.dateTime.weekday(.abbreviated).day()) ?? entry.ymd)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(8)
        }
        .aspectRatio(DailyPhotoImageStyle.portraitAspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if let score = entry.linkedScanScore {
                Text(String(format: "%.1f", score))
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.black.opacity(0.55)))
                    .padding(6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.date?.formatted(date: .complete, time: .omitted) ?? entry.ymd)
        .accessibilityAddTraits(.isButton)
    }
}

/// Before/after stage: drag anywhere on it to move the divider. The after photo is masked,
/// not resized, so both faces stay lined up. Used by Progress photos and the Progress compare sheet.
struct AIscendBeforeAfterSlider<Before: View, After: View>: View {
    let beforeDate: Date?
    let afterDate: Date?
    @ViewBuilder let before: Before
    @ViewBuilder let after: After

    @State private var reveal: CGFloat = 0.5

    var body: some View {
        GeometryReader { proxy in
            let x = proxy.size.width * reveal
            ZStack(alignment: .topLeading) {
                before
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                after
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                    .mask(alignment: .leading) {
                        Rectangle().frame(width: proxy.size.width - x).offset(x: x)
                    }

                Rectangle()
                    .fill(Color.white)
                    .frame(width: 2)
                    .frame(maxHeight: .infinity)
                    .offset(x: x - 1)
                    .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.8), radius: 8)

                Image(systemName: "arrow.left.and.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.deepPurpleBlack)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.white))
                    .position(x: x, y: proxy.size.height / 2)

                HStack {
                    badge("Before", date: beforeDate)
                    Spacer()
                    badge("After", date: afterDate)
                }
                .padding(AIscendTheme.Spacing.small)
            }
            .contentShape(Rectangle())
            // Simultaneous + horizontal-only, so a vertical swipe on the photo still scrolls the page.
            .simultaneousGesture(
                DragGesture(minimumDistance: 8).onChanged { value in
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    reveal = min(max(value.location.x / max(proxy.size.width, 1), 0), 1)
                }
            )
        }
        .aspectRatio(DailyPhotoImageStyle.portraitAspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .accessibilityElement()
        .accessibilityLabel("Before and after comparison")
        .accessibilityValue("\(Int(reveal * 100)) percent before")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: reveal = min(reveal + 0.1, 1)
            case .decrement: reveal = max(reveal - 0.1, 0)
            @unknown default: break
            }
        }
    }

    private func badge(_ title: String, date: Date?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .tracking(0.8)
            Text(date?.formatted(.dateTime.month(.abbreviated).day()) ?? "")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black.opacity(0.5)))
    }
}

/// Full-screen photo pager, newest first. Swipe between days, delete with confirmation.
private struct DailyPhotoFullScreenViewer: View {
    @ObservedObject var store: DailyPhotoStore
    @State var selection: DailyPhotoEntry.ID
    let onClose: () -> Void

    @State private var showingDetails = false
    @State private var confirmingDelete = false

    private var entries: [DailyPhotoEntry] { store.sortedEntries(order: .newestFirst) }
    private var current: DailyPhotoEntry? { entries.first { $0.id == selection } }

    var body: some View {
        ZStack {
            AIscendTheme.Colors.deepPurpleBlack.ignoresSafeArea()

            TabView(selection: $selection) {
                ForEach(entries) { entry in
                    let localURL = store.imageURL(for: entry)
                    AIscendCachedImage(
                        localURL: localURL,
                        remoteURL: localURL == nil ? entry.remotePhotoURL : nil,
                        maxPixelDimension: 1_600,
                        contentMode: .fit
                    ) {
                        SwiftUI.ProgressView().tint(.white)
                    }
                    .tag(entry.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea(edges: .bottom)

            VStack {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(current?.date?.formatted(.dateTime.weekday(.wide).month(.wide).day()) ?? "")
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                        if let index = entries.firstIndex(where: { $0.id == selection }) {
                            Text("Day \(entries.count - index) of \(entries.count)")
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        }
                    }
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Spacer()
                    AIscendTopBarButton(symbol: "xmark", action: onClose)
                        .accessibilityLabel("Close")
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, AIscendTheme.Spacing.small)
                .background(LinearGradient(colors: [AIscendTheme.Colors.deepPurpleBlack.opacity(0.85), .clear], startPoint: .top, endPoint: .bottom))

                Spacer()

                HStack(spacing: AIscendTheme.Spacing.large) {
                    Button { showingDetails = true } label: {
                        Label("Details", systemImage: "square.and.pencil").frame(minHeight: 44)
                    }
                    Spacer()
                    Button(role: .destructive) { confirmingDelete = true } label: {
                        Label("Delete", systemImage: "trash").frame(minHeight: 44)
                    }
                }
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.bottom, AIscendTheme.Spacing.small)
            }
        }
        .preferredColorScheme(.dark)
        .confirmationDialog("Delete this photo?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete Photo", role: .destructive, action: deleteCurrent)
        } message: {
            Text("It's removed from this phone and your backup. This can't be undone.")
        }
        .sheet(isPresented: $showingDetails) {
            if let current {
                DailyPhotoEntryDetailView(entry: current, store: store, onDelete: deleteCurrent)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
        }
    }

    private func deleteCurrent() {
        guard let current, let index = entries.firstIndex(of: current) else { return }
        let remaining = entries.filter { $0.id != current.id }
        store.deleteEntry(current)
        guard !remaining.isEmpty else { return onClose() }
        selection = remaining[min(index, remaining.count - 1)].id
    }
}

private struct DailyPhotoComparisonPicker: View {
    let title: String
    let entries: [DailyPhotoEntry]
    @Binding var selection: DailyPhotoEntry.ID

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    ForEach(entries) { entry in
                        Button {
                            selection = entry.id
                        } label: {
                            Text(label(for: entry))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(selection == entry.id ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
                                .padding(.horizontal, AIscendTheme.Spacing.medium)
                                .padding(.vertical, AIscendTheme.Spacing.small)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(selection == entry.id ? AIscendTheme.Colors.surfaceInteractive : AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
                                )
                                .overlay(
                                    Capsule(style: .continuous)
                                        .stroke(selection == entry.id ? AIscendTheme.Colors.accentGlow.opacity(0.46) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func label(for entry: DailyPhotoEntry) -> String {
        entry.date?.formatted(.dateTime.month(.abbreviated).day()) ?? entry.ymd
    }
}

private struct DailyPhotoComparisonImage: View {
    let entry: DailyPhotoEntry
    @ObservedObject var store: DailyPhotoStore

    var body: some View {
        ZStack {
            DailyPhotoImageLoadingPlaceholder(symbol: "person.crop.rectangle")

            let localURL = store.imageURL(for: entry)
            let remoteURL = localURL == nil ? entry.remotePhotoURL : nil
            if localURL != nil || remoteURL != nil {
                AIscendCachedImage(localURL: localURL, remoteURL: remoteURL, maxPixelDimension: 1_400) {
                    DailyPhotoImageLoadingPlaceholder(symbol: "person.crop.rectangle")
                }
                .id(entry.id)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }
        }
    }
}

private struct DailyPhotoImageLoadingPlaceholder: View {
    let symbol: String

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    AIscendTheme.Colors.surfaceHighlight,
                    AIscendTheme.Colors.deepPurpleBlack
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow.opacity(0.72))

                Text("Loading image")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
            .padding(AIscendTheme.Spacing.small)
        }
    }
}

extension DailyPhotoEntry {
    var remotePhotoURL: URL? {
        guard let photoUrl else {
            return nil
        }

        let trimmed = photoUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : URL(string: trimmed)
    }
}

private struct DailyPhotoEntryDetailView: View {
    @Environment(\.dismiss) private var dismiss

    let entry: DailyPhotoEntry
    @ObservedObject var store: DailyPhotoStore
    let onDelete: () -> Void

    @State private var notes = ""
    @State private var mood = ""
    @State private var weight = ""
    @State private var routineCompleted = false
    @State private var scanLinked = false
    @State private var linkedScanScore = ""
    @State private var confirmingDelete = false

    var body: some View {
        ZStack {
            AIscendBackdrop()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    hero
                    stats
                    editor
                    actions
                }
                .padding(AIscendTheme.Spacing.screenInset)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear(perform: load)
    }

    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            DailyPhotoComparisonImage(entry: entry, store: store)

            LinearGradient(
                colors: [Color.clear, AIscendTheme.Colors.overlayDark],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                AIscendBadge(title: entry.visibilityState == .private ? "Private" : "Shared", symbol: "lock.fill", style: .accent)
                Text(entry.date?.formatted(.dateTime.weekday(.wide).month(.wide).day()) ?? entry.ymd)
                    .aiscendTextStyle(.sectionTitle)
                Text("Day \(dayNumber) since first saved photo")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            }
            .padding(AIscendTheme.Spacing.mediumLarge)
        }
        .frame(maxWidth: 460)
        .aspectRatio(DailyPhotoImageStyle.portraitAspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .frame(maxWidth: .infinity)
    }

    private var stats: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                DailyPhotoArchiveMetaPill(title: "Routine", value: routineCompleted ? "Complete" : "Open")
                DailyPhotoArchiveMetaPill(title: "Mood", value: mood.isEmpty ? "--" : mood)
                DailyPhotoArchiveMetaPill(title: "Scan", value: linkedScanScore.isEmpty ? "--" : linkedScanScore)
            }

            VStack(spacing: AIscendTheme.Spacing.small) {
                DailyPhotoArchiveMetaPill(title: "Routine", value: routineCompleted ? "Complete" : "Open")
                DailyPhotoArchiveMetaPill(title: "Mood", value: mood.isEmpty ? "--" : mood)
                DailyPhotoArchiveMetaPill(title: "Scan", value: linkedScanScore.isEmpty ? "--" : linkedScanScore)
            }
        }
    }

    private var editor: some View {
        DailyPhotoSheetCard {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                Text("Entry notes")
                    .aiscendTextStyle(.cardTitle)

                TextEditor(text: $notes)
                    .frame(minHeight: 120)
                    .scrollContentBackground(.hidden)
                    .aiscendInputField()

                TextField("Mood", text: $mood)
                    .aiscendInputField()

                TextField("Weight", text: $weight)
                    .keyboardType(.decimalPad)
                    .aiscendInputField()

                TextField("Linked scan score", text: $linkedScanScore)
                    .keyboardType(.decimalPad)
                    .aiscendInputField()

                Toggle("Routine completed", isOn: $routineCompleted)
                    .tint(AIscendTheme.Colors.accentGlow)

                Toggle("Linked to scan history", isOn: $scanLinked)
                    .tint(AIscendTheme.Colors.accentGlow)
            }
        }
    }

    private var actions: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            Button {
                store.updateEntryMetadata(
                    entry,
                    notes: notes,
                    mood: mood,
                    weight: Double(weight.trimmingCharacters(in: .whitespacesAndNewlines)),
                    routineCompleted: routineCompleted,
                    scanLinked: scanLinked,
                    linkedScanScore: Double(linkedScanScore.trimmingCharacters(in: .whitespacesAndNewlines))
                )
                dismiss()
            } label: {
                AIscendButtonLabel(title: "Save Entry", leadingSymbol: "checkmark.circle.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))

            Button(role: .destructive) {
                confirmingDelete = true
            } label: {
                AIscendButtonLabel(title: "Delete Photo", leadingSymbol: "trash.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .destructive))
            .confirmationDialog("Delete this photo?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete Photo", role: .destructive) {
                    onDelete()
                    dismiss()
                }
            } message: {
                Text("It's removed from this phone and your backup. This can't be undone.")
            }
        }
    }

    private var dayNumber: Int {
        let entries = store.sortedEntries(order: .oldestFirst)
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else {
            return 1
        }
        return index + 1
    }

    private func load() {
        let freshEntry = store.entriesByDay[entry.id] ?? entry
        notes = freshEntry.notes
        mood = freshEntry.mood ?? ""
        weight = freshEntry.weight.map { String(format: "%.1f", $0) } ?? ""
        routineCompleted = freshEntry.routineCompleted
        scanLinked = freshEntry.scanLinked
        linkedScanScore = freshEntry.linkedScanScore.map { String(format: "%.1f", $0) } ?? ""
    }
}

private extension UIImage {
    func aiscendDailyPhotoCropped(maxPixelDimension: CGFloat = 1_600) -> UIImage? {
        guard size.width > 0, size.height > 0 else {
            return nil
        }

        let cropRect = aiscendDailyPhotoCropRect
        let longestSide = max(cropRect.width, cropRect.height)
        let scale = min(1, maxPixelDimension / longestSide)
        let targetSize = CGSize(width: cropRect.width * scale, height: cropRect.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            draw(
                in: CGRect(
                    x: -cropRect.minX * scale,
                    y: -cropRect.minY * scale,
                    width: size.width * scale,
                    height: size.height * scale
                )
            )
        }
    }

    private var aiscendDailyPhotoCropRect: CGRect {
        let targetAspectRatio = DailyPhotoImageStyle.portraitAspectRatio
        let currentAspectRatio = size.width / size.height

        if currentAspectRatio > targetAspectRatio {
            let targetWidth = size.height * targetAspectRatio
            return CGRect(
                x: (size.width - targetWidth) / 2,
                y: 0,
                width: targetWidth,
                height: size.height
            )
        }

        let targetHeight = size.width / targetAspectRatio
        return CGRect(
            x: 0,
            y: (size.height - targetHeight) / 2,
            width: size.width,
            height: targetHeight
        )
    }
}

private struct DailyPhotoArchiveMetaPill: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

            Text(value)
                .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            Capsule(style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.82))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

#Preview {
    DailyPhotoArchiveView(store: DailyPhotoStore(), onDismiss: {})
}

/// Says where the photo goes, before it is taken. Must match `DailyPhotoStore.backsUpPhotos`.
struct DailyPhotoPrivacyLine: View {
    let backsUp: Bool

    var body: some View {
        Label(
            backsUp
                ? "Backed up privately to your account while backup is on. Turn it off in Routine › My plan › Weekly check-in."
                : "Stays on this iPhone. AIscend doesn't upload it unless you turn on backup or pick it for Ratings.",
            systemImage: backsUp ? "icloud.fill" : "iphone"
        )
        .font(.system(size: 13, weight: .medium, design: .rounded))
        .foregroundStyle(AIscendTheme.Colors.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("daily-photo-privacy-line")
    }
}
