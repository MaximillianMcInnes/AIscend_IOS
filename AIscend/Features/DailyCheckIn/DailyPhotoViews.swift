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

    @ObservedObject var store: DailyPhotoStore
    let onDismiss: () -> Void

    @State private var selectedItem: PhotosPickerItem?
    @State private var isSaving = false
    @State private var feedbackMessage: String?
    @State private var showingPhotoLibrary = false
    @State private var cameraAlert: DailyPhotoCameraAlert?
    @StateObject private var camera = DailyPhotoCameraModel()
    /// Set once camera access is granted; the frame then shows the live front camera.
    @State private var cameraEnabled = false
    @State private var isRetaking = false
    @AppStorage("dailyPhoto.showsLastPhotoGhost") private var showsGhost = true

    private var canUseCamera: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    private var todayLabel: String {
        Date.now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }

    private var cameraButtonTitle: String {
        store.hasPhotoToday ? "Retake Photo" : "Take Photo"
    }

    private var libraryButtonTitle: String {
        store.hasPhotoToday ? "Choose Different Photo" : "Choose Photo"
    }

    /// The most recent earlier photo, ghosted in the frame so today lines up with it.
    private var lastEntry: DailyPhotoEntry? {
        store.sortedEntries().first { $0.ymd != store.todayEntry?.ymd }
    }

    /// Live camera in the frame: no photo yet today, or retaking it.
    private var showsLiveCamera: Bool {
        cameraEnabled && (store.todayEntry == nil || isRetaking)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                AIscendBackdrop()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                        topBar
                        DailyPhotoTipsRow()
                        photoFrame
                            // 3:4 across the card, but short enough to keep the buttons on screen.
                            .frame(maxHeight: max(proxy.size.height * 0.62, 320))

                        if let feedbackMessage {
                            feedbackBanner(feedbackMessage)
                        }
                    }
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, AIscendTheme.Spacing.mediumLarge)
                    .padding(.bottom, AIscendTheme.Spacing.large)
                }
                .safeAreaInset(edge: .bottom) {
                    actionBar
                }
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
            if canUseCamera, store.todayEntry == nil,
               AVCaptureDevice.authorizationStatus(for: .video) == .authorized {
                cameraEnabled = true
            }
        }
        .onChange(of: showsLiveCamera, initial: true) { _, live in
            live ? camera.start() : camera.stop()
        }
        .onDisappear { camera.stop() }
        .alert(item: $cameraAlert) { alert in
            switch alert {
            case .unavailable:
                return Alert(
                    title: Text(alert.title),
                    message: Text(alert.message),
                    dismissButton: .default(Text("Choose Photo")) {
                        openPhotoLibrary()
                    }
                )

            case .denied:
                return Alert(
                    title: Text(alert.title),
                    message: Text(alert.message),
                    primaryButton: .default(Text("Choose Photo")) {
                        openPhotoLibrary()
                    },
                    secondaryButton: .default(Text("Settings")) {
                        openAppSettings()
                    }
                )
            }
        }
        .onChange(of: selectedItem) { _, newValue in
            guard let newValue else {
                return
            }

            Task {
                await importPhoto(from: newValue)
            }
        }
    }

    private var topBar: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: 2) {
                Text(todayLabel.uppercased())
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text(store.hasPhotoToday ? "Today's photo" : "Daily photo")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }

            Spacer(minLength: 0)

            let streak = store.currentStreakDays()
            if streak > 0 {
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
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(AIscendTheme.Colors.surfaceGlass.opacity(0.88)))
            }
            .buttonStyle(.plain)
            .disabled(isSaving)
            .accessibilityLabel("Close")
        }
        .padding(.top, AIscendTheme.Spacing.small)
    }

    /// One big frame: today's photo once saved, otherwise a face guide over a ghost of
    /// the last photo so the angle and distance match.
    private var photoFrame: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(AIscendTheme.Colors.deepPurpleBlack.opacity(0.9))

            if let entry = store.todayEntry, !isRetaking {
                DailyPhotoHeroPreview(entry: entry, store: store)
            } else {
                if showsLiveCamera {
                    ScanFaceGuidedCameraPreview(session: camera.session, isMirrored: true)
                        .aiscendReplayMask()
                        .opacity(camera.isRunning ? 1 : 0)
                        .animation(.easeOut(duration: 0.2), value: camera.isRunning)
                        .accessibilityHidden(true)
                }

                // The preview is mirrored like a mirror, so the ghost is too; saved photos stay unmirrored.
                if showsGhost, let lastEntry, let url = store.imageURL(for: lastEntry) {
                    AIscendCachedImage(localURL: url, maxPixelDimension: 700) { Color.clear }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                        .scaleEffect(x: showsLiveCamera ? -1 : 1, y: 1)
                        .opacity(showsLiveCamera ? 0.28 : 0.4)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                Ellipse()
                    .stroke(
                        AIscendTheme.Colors.accentGlow.opacity(0.85),
                        style: StrokeStyle(lineWidth: 2.5, dash: [9, 7])
                    )
                    .padding(.horizontal, 64)
                    .padding(.vertical, 70)
                    .accessibilityHidden(true)

                VStack {
                    if lastEntry != nil {
                        HStack {
                            ghostToggle
                            Spacer(minLength: 0)
                        }
                        .padding(AIscendTheme.Spacing.medium)
                    }
                    Spacer()
                    Text(lastEntry == nil || !showsGhost ? "Fit your face in the oval" : "Line up with your last photo")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.black.opacity(0.45)))
                        .padding(.bottom, AIscendTheme.Spacing.medium)
                }
            }
        }
        .aspectRatio(DailyPhotoImageStyle.portraitAspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
        .overlay(alignment: .topTrailing) {
            if store.hasPhotoToday && !isRetaking {
                Label("Saved", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.success)
                    .padding(.horizontal, AIscendTheme.Spacing.small)
                    .padding(.vertical, AIscendTheme.Spacing.xSmall)
                    .background(Capsule(style: .continuous).fill(Color.black.opacity(0.55)))
                    .padding(AIscendTheme.Spacing.medium)
            }
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            // Tapping wakes the camera; only the button takes the shot.
            guard !store.hasPhotoToday || isRetaking, !isSaving, !showsLiveCamera else { return }
            if canUseCamera { startCameraCapture() } else { openPhotoLibrary() }
        }
    }

    private var ghostToggle: some View {
        Button {
            showsGhost.toggle()
        } label: {
            Label("Last photo", systemImage: showsGhost ? "eye.fill" : "eye.slash.fill")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .padding(.horizontal, 12)
                .frame(minHeight: 32)
                .background(Capsule().fill(Color.black.opacity(0.45)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(showsGhost ? "Hide last photo overlay" : "Show last photo overlay")
    }

    private var actionBar: some View {
        VStack(spacing: AIscendTheme.Spacing.xSmall) {
            if isSaving {
                SwiftUI.ProgressView("Saving today's photo...")
                    .frame(maxWidth: .infinity, alignment: .center)
            }

            if store.hasPhotoToday && !isRetaking {
                Button(action: onDismiss) {
                    AIscendButtonLabel(title: "Done", leadingSymbol: "checkmark")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .disabled(isSaving)

                HStack(spacing: AIscendTheme.Spacing.large) {
                    if canUseCamera {
                        quietButton("Retake", symbol: "camera.fill") {
                            isRetaking = true
                            startCameraCapture()
                        }
                    }
                    quietButton("Choose another", symbol: "photo", action: openPhotoLibrary)
                }
            } else {
                Button(action: canUseCamera ? startCameraCapture : openPhotoLibrary) {
                    AIscendButtonLabel(
                        title: canUseCamera ? cameraButtonTitle : libraryButtonTitle,
                        leadingSymbol: canUseCamera ? "camera.fill" : "photo.on.rectangle.angled"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .disabled(isSaving || camera.isCapturing)

                if canUseCamera {
                    quietButton("Choose from Photos", symbol: "photo", action: openPhotoLibrary)
                }
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.mediumLarge)
        .padding(.top, AIscendTheme.Spacing.small)
        .padding(.bottom, AIscendTheme.Spacing.small)
        .background(
            LinearGradient(
                colors: [
                    AIscendTheme.Colors.deepPurpleBlack.opacity(0),
                    AIscendTheme.Colors.deepPurpleBlack.opacity(0.96)
                ],
                startPoint: .top,
                endPoint: .center
            )
            .ignoresSafeArea()
        )
    }

    private func quietButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .disabled(isSaving)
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
        selectedItem = nil
        showingPhotoLibrary = true
    }

    private func startCameraCapture() {
        guard canUseCamera else {
            cameraAlert = .unavailable
            return
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            if showsLiveCamera && camera.isRunning {
                AIscendHaptics.lightTap()
                camera.capture { image in
                    guard let image else {
                        feedbackMessage = "That photo could not be captured. Try again."
                        return
                    }
                    Task { await saveCapturedImage(image) }
                }
            } else {
                cameraEnabled = true
            }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    if granted {
                        cameraEnabled = true
                    } else {
                        cameraAlert = .denied
                    }
                }
            }
        case .denied, .restricted:
            cameraAlert = .denied
        @unknown default:
            cameraAlert = .unavailable
        }
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else {
            return
        }

        openURL(url)
    }

    @MainActor
    private func importPhoto(from item: PhotosPickerItem) async {
        defer {
            selectedItem = nil
        }

        do {
            isSaving = true
            feedbackMessage = nil

            guard let data = try await item.loadTransferable(type: Data.self) else {
                feedbackMessage = "That photo could not be loaded."
                isSaving = false
                return
            }

            guard let compressedData = await Task.detached(priority: .userInitiated, operation: {
                UIImage(data: data)?.aiscendDailyPhotoJPEGData()
            }).value else {
                feedbackMessage = "That photo format is not supported."
                isSaving = false
                return
            }

            await savePhotoData(compressedData)
        } catch {
            feedbackMessage = error.localizedDescription
            isSaving = false
        }
    }

    @MainActor
    private func saveCapturedImage(_ image: UIImage) async {
        // Crop + JPEG off the main thread so the shutter never hitches the UI.
        guard let compressedData = await Task.detached(priority: .userInitiated, operation: {
            image.aiscendDailyPhotoJPEGData()
        }).value else {
            feedbackMessage = "That photo format is not supported."
            return
        }

        await savePhotoData(compressedData)
    }

    @MainActor
    private func savePhotoData(_ data: Data) async {
        do {
            isSaving = true
            feedbackMessage = nil

            _ = try store.saveTodayPhoto(data: data)
            feedbackMessage = "Today's photo was saved locally."
            isSaving = false
            isRetaking = false

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                onDismiss()
            }
        } catch {
            feedbackMessage = error.localizedDescription
            isSaving = false
        }
    }
}

/// Live front camera for the daily photo frame. Every session call runs on `sessionQueue`
/// and the photo is decoded on AVFoundation's queue, so the main thread only draws.
final class DailyPhotoCameraModel: NSObject, ObservableObject {
    let session = AVCaptureSession()
    @Published private(set) var isRunning = false
    @Published private(set) var isCapturing = false

    private let sessionQueue = DispatchQueue(label: "uk.co.aiscend.daily-photo.camera")
    private let photoOutput = AVCapturePhotoOutput()
    private var didConfigure = false
    private var onPhoto: ((UIImage?) -> Void)?

    func start() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            dispatchPrecondition(condition: .notOnQueue(.main))
            guard self.configureIfNeeded() else { return }
            if !self.session.isRunning { self.session.startRunning() }
            let running = self.session.isRunning
            DispatchQueue.main.async { self.isRunning = running }
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
            DispatchQueue.main.async { self.isRunning = false }
        }
    }

    func capture(_ completion: @escaping (UIImage?) -> Void) {
        guard isRunning, !isCapturing else { return }
        isCapturing = true
        onPhoto = completion
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
        }
    }

    private func configureIfNeeded() -> Bool {
        guard !didConfigure else { return true }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        // 4:3 sensor output, so the 3:4 preview shows exactly what gets saved.
        session.sessionPreset = .photo

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input),
              session.canAddOutput(photoOutput) else {
            return false
        }
        session.addInput(input)
        session.addOutput(photoOutput)
        if let connection = photoOutput.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90 // portrait
        }
        didConfigure = true
        return true
    }
}

extension DailyPhotoCameraModel: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let image = error == nil ? photo.fileDataRepresentation().flatMap { UIImage(data: $0) } : nil
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isCapturing = false
            self.onPhoto?(image)
            self.onPhoto = nil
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
            if let url = store.imageURL(for: entry) {
                AIscendCachedImage(localURL: url, maxPixelDimension: 900) {
                    Color.clear
                }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            }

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

private struct DailyPhotoThumbnailTile: View {
    let entry: DailyPhotoEntry
    @ObservedObject var store: DailyPhotoStore

    private var label: String {
        if let date = DailyPhotoStore.date(from: entry.ymd) {
            return date.formatted(.dateTime.day().month(.abbreviated))
        }

        return entry.ymd
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.62))

                if let url = store.imageURL(for: entry) {
                    AIscendCachedImage(localURL: url, maxPixelDimension: 360) {
                        Color.clear
                    }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                } else {
                    Image(systemName: "camera.aperture")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
            }
            .aspectRatio(DailyPhotoImageStyle.portraitAspectRatio, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

            Text(label)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private enum DailyPhotoCameraAlert: Int, Identifiable {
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

private enum DailyPhotoArchiveMode: String, CaseIterable, Identifiable {
    case timeline
    case grid
    case compare
    case progress

    var id: String { rawValue }

    var title: String {
        switch self {
        case .timeline: "Timeline"
        case .grid: "Grid"
        case .compare: "Compare"
        case .progress: "Progress"
        }
    }

    var symbol: String {
        switch self {
        case .timeline: "point.3.connected.trianglepath.dotted"
        case .grid: "square.grid.2x2.fill"
        case .compare: "rectangle.split.2x1.fill"
        case .progress: "chart.xyaxis.line"
        }
    }
}

private struct DailyPhotoTimelineDay: Identifiable {
    enum State {
        case today
        case uploaded(DailyPhotoEntry)
        case missed
        case future
    }

    let date: Date
    let state: State

    var id: String {
        DailyPhotoStore.ymd(for: date)
    }
}

struct DailyPhotoArchiveView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ObservedObject var store: DailyPhotoStore
    var isPremium: Bool = false
    var onRequestPremiumFeature: (AIScendPremiumFeature, String) -> Void = { _, _ in }
    let onDismiss: () -> Void

    @State private var selectedEntryID: DailyPhotoEntry.ID?
    @State private var selectedDetailEntry: DailyPhotoEntry?
    @State private var showingCaptureSheet = false
    @State private var sortOrder: DailyPhotoSortOrder = .newestFirst
    @State private var mode: DailyPhotoArchiveMode = .timeline
    @State private var comparisonStartID: DailyPhotoEntry.ID?
    @State private var comparisonEndID: DailyPhotoEntry.ID?
    @State private var comparisonReveal: Double = 0.5

    private let columns = [
        GridItem(.flexible(), spacing: AIscendTheme.Spacing.medium),
        GridItem(.flexible(), spacing: AIscendTheme.Spacing.medium)
    ]

    private var sortedEntries: [DailyPhotoEntry] {
        store.sortedEntries(order: sortOrder)
    }

    private var featuredEntry: DailyPhotoEntry? {
        if let selectedEntryID,
           let selectedEntry = sortedEntries.first(where: { $0.id == selectedEntryID })
        {
            return selectedEntry
        }

        return sortedEntries.first
    }

    private var timelineDays: [DailyPhotoTimelineDay] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let oldestDate = sortedEntries.compactMap(\.date).min() ?? today
        let startDate = max(calendar.date(byAdding: .day, value: -29, to: today) ?? today, calendar.startOfDay(for: oldestDate))
        let dayCount = calendar.dateComponents([.day], from: startDate, to: today).day ?? 0
        let pastDays = (0...max(dayCount, 0)).compactMap { offset -> DailyPhotoTimelineDay? in
            guard let date = calendar.date(byAdding: .day, value: offset, to: startDate) else {
                return nil
            }
            let key = DailyPhotoStore.ymd(for: date)
            if let entry = store.entry(for: date) {
                return DailyPhotoTimelineDay(date: date, state: .uploaded(entry))
            }
            if key == DailyPhotoStore.ymd(for: today) {
                return DailyPhotoTimelineDay(date: date, state: .today)
            }
            return DailyPhotoTimelineDay(date: date, state: .missed)
        }

        let futureDays = (1...3).compactMap { offset -> DailyPhotoTimelineDay? in
            guard let date = calendar.date(byAdding: .day, value: offset, to: today) else {
                return nil
            }
            return DailyPhotoTimelineDay(date: date, state: .future)
        }

        return (pastDays + futureDays).reversed()
    }

    private var uploadCompletionText: String {
        let failedCount = sortedEntries.filter { $0.uploadState == .failed }.count
        if failedCount > 0 {
            return "\(failedCount) waiting"
        }
        if store.isSyncing {
            return "Syncing"
        }
        return "Synced"
    }

    private var consistencyPercent: Int {
        guard !timelineDays.isEmpty else { return 0 }
        let trackedDays = timelineDays.filter {
            if case .future = $0.state { return false }
            return true
        }
        guard !trackedDays.isEmpty else { return 0 }
        let uploaded = trackedDays.filter {
            if case .uploaded = $0.state { return true }
            return false
        }
        return Int((Double(uploaded.count) / Double(trackedDays.count) * 100).rounded())
    }

    private var comparisonStartEntry: DailyPhotoEntry? {
        guard let comparisonStartID else {
            return sortedEntries.last
        }

        return sortedEntries.first(where: { $0.id == comparisonStartID }) ?? sortedEntries.last
    }

    private var comparisonEndEntry: DailyPhotoEntry? {
        guard let comparisonEndID else {
            return sortedEntries.first
        }

        return sortedEntries.first(where: { $0.id == comparisonEndID }) ?? sortedEntries.first
    }

    private var captureButtonTitle: String {
        store.hasPhotoToday ? "Update Today's Photo" : "Take Today's Photo"
    }

    private var captureButtonSymbol: String {
        store.hasPhotoToday ? "camera.fill" : "camera.aperture"
    }

    private var captureCountLabel: String {
        store.captureCount == 1 ? "1 capture" : "\(store.captureCount) captures"
    }

    private var streakLabel: String {
        "\(store.currentStreakDays())-day run"
    }

    private var timelineLead: String {
        switch sortOrder {
        case .newestFirst:
            return "Newest photos stay on top so today's momentum is easiest to read."
        case .oldestFirst:
            return "Oldest photos rise first so you can watch the archive build from day one."
        }
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xLarge) {
                    topBar

                    if let featuredEntry {
                        heroCard(featuredEntry)
                        modeSwitcher

                        switch mode {
                        case .timeline:
                            timelineCard
                        case .grid:
                            gridCard(selectedEntryID: featuredEntry.id)
                        case .compare:
                            comparisonCard
                        case .progress:
                            progressDashboard
                        }
                    } else {
                        emptyStateCard
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .onAppear {
            if selectedEntryID == nil {
                selectedEntryID = sortedEntries.first?.id
            }
            comparisonStartID = comparisonStartID ?? sortedEntries.last?.id
            comparisonEndID = comparisonEndID ?? sortedEntries.first?.id
        }
        .onChange(of: sortOrder) { _, _ in
            guard let currentSelection = selectedEntryID,
                  sortedEntries.contains(where: { $0.id == currentSelection }) else {
                selectedEntryID = sortedEntries.first?.id
                return
            }

            selectedEntryID = currentSelection
        }
        .fullScreenCover(isPresented: $showingCaptureSheet) {
            DailyPhotoCaptureSheet(
                store: store,
                onDismiss: {
                    selectedEntryID = store.todayEntry?.id ?? selectedEntryID
                    comparisonEndID = store.todayEntry?.id ?? comparisonEndID
                    showingCaptureSheet = false
                }
            )
        }
        .sheet(item: $selectedDetailEntry) { entry in
            DailyPhotoEntryDetailView(
                entry: entry,
                store: store,
                onDelete: {
                    selectedDetailEntry = nil
                    store.deleteEntry(entry)
                }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    private var topBar: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    AIscendTopBarButton(symbol: "chevron.left", action: onDismiss)

                    AIscendBadge(
                        title: "Daily Photos",
                        symbol: "camera.aperture",
                        style: .accent
                    )
                }

                Text("Your visual streak, comparisons, and progress signals in one calm timeline.")
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            AIscendTopBarButton(
                symbol: store.hasPhotoToday ? "camera.rotate.fill" : "camera.fill",
                highlighted: true,
                action: { showingCaptureSheet = true }
            )
        }
    }

    private func heroCard(_ entry: DailyPhotoEntry) -> some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                AIscendSectionHeader(
                    eyebrow: "Photo timeline",
                    title: archiveHeroTitle(for: entry),
                    subtitle: timelineLead
                )

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        DailyPhotoArchiveMetaPill(title: "Saved", value: captureCountLabel)
                        DailyPhotoArchiveMetaPill(title: "Current streak", value: streakLabel)
                        DailyPhotoArchiveMetaPill(title: "Cloud", value: uploadCompletionText)
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        DailyPhotoArchiveMetaPill(title: "Saved", value: captureCountLabel)
                        DailyPhotoArchiveMetaPill(title: "Current streak", value: streakLabel)
                        DailyPhotoArchiveMetaPill(title: "Cloud", value: uploadCompletionText)
                    }
                }

                DailyPhotoSortToggle(value: sortOrder) { option in
                    if reduceMotion {
                        sortOrder = option
                    } else {
                        withAnimation(AIscendTheme.Motion.reveal) {
                            sortOrder = option
                        }
                    }
                }

                DailyPhotoArchiveHero(entry: entry, store: store)
                    .onTapGesture {
                        selectedDetailEntry = entry
                    }

                VStack(spacing: AIscendTheme.Spacing.small) {
                    Button(action: { showingCaptureSheet = true }) {
                        AIscendButtonLabel(title: captureButtonTitle, leadingSymbol: captureButtonSymbol)
                    }
                    .buttonStyle(AIscendButtonStyle(variant: store.hasPhotoToday ? .secondary : .primary))

                    Button(action: {
                        if let firstEntry = sortedEntries.first {
                            select(firstEntry)
                        }
                    }) {
                        AIscendButtonLabel(
                            title: sortOrder == .newestFirst ? "Jump to Latest" : "Jump to First",
                            leadingSymbol: sortOrder == .newestFirst ? "arrow.up.forward.square.fill" : "clock.arrow.circlepath"
                        )
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .ghost))
                }
            }
        }
    }

    private var modeSwitcher: some View {
        HStack(spacing: 6) {
            ForEach(DailyPhotoArchiveMode.allCases) { option in
                Button {
                    if reduceMotion {
                        mode = option
                    } else {
                        withAnimation(AIscendTheme.Motion.reveal) {
                            mode = option
                        }
                    }
                } label: {
                    VStack(spacing: AIscendTheme.Spacing.xxSmall) {
                        Image(systemName: option.symbol)
                            .font(.system(size: 13, weight: .semibold))
                        Text(option.title)
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(mode == option ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(mode == option ? AIscendTheme.Colors.surfaceInteractive : AIscendTheme.Colors.surfaceHighlight.opacity(0.52))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(mode == option ? AIscendTheme.Colors.accentGlow.opacity(0.48) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.black.opacity(0.24))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }

    private var timelineCard: some View {
        DashboardGlassCard {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                AIscendSectionHeader(
                    eyebrow: "Evolution timeline",
                    title: "The last \(min(timelineDays.count, 33)) days",
                    subtitle: "Photos, missed days, routine badges, mood chips, scan snapshots, and upcoming placeholders sit in one vertical rhythm."
                )

                VStack(spacing: AIscendTheme.Spacing.medium) {
                    ForEach(timelineDays) { day in
                        DailyPhotoTimelineCard(day: day, store: store) { entry in
                            selectedEntryID = entry.id
                            selectedDetailEntry = entry
                        }
                    }
                }
            }
        }
    }

    private func gridCard(selectedEntryID: DailyPhotoEntry.ID) -> some View {
        DashboardGlassCard {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                AIscendSectionHeader(
                    eyebrow: "Date grid",
                    title: "Every saved day at a glance",
                    subtitle: sortOrder == .newestFirst
                        ? "The grid is now ordered from newest to oldest, so your latest changes stay visible first."
                        : "The grid is now ordered from oldest to newest, so the archive reads like a timeline."
                )

                LazyVGrid(columns: columns, spacing: AIscendTheme.Spacing.medium) {
                    ForEach(sortedEntries) { entry in
                        Button {
                            select(entry)
                            selectedDetailEntry = entry
                        } label: {
                            DailyPhotoArchiveGridTile(
                                entry: entry,
                                store: store,
                                isSelected: entry.id == selectedEntryID
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var comparisonCard: some View {
        DashboardGlassCard {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                AIscendSectionHeader(
                    eyebrow: "Before / after",
                    title: "Build a progress comparison",
                    subtitle: "Choose two saved days and drag the reveal to feel the change instead of just reading it."
                )

                if sortedEntries.count < 2 {
                    DailyPhotoComparisonEmpty()
                } else if let start = comparisonStartEntry, let end = comparisonEndEntry {
                    DailyPhotoComparisonPicker(
                        title: "Start",
                        entries: sortedEntries,
                        selection: Binding(
                            get: { comparisonStartID ?? start.id },
                            set: { comparisonStartID = $0 }
                        )
                    )

                    DailyPhotoComparisonPicker(
                        title: "End",
                        entries: sortedEntries,
                        selection: Binding(
                            get: { comparisonEndID ?? end.id },
                            set: { comparisonEndID = $0 }
                        )
                    )

                    DailyPhotoComparisonStage(
                        start: start,
                        end: end,
                        reveal: comparisonReveal,
                        store: store
                    )

                    Slider(value: $comparisonReveal, in: 0.1...0.9)
                        .tint(AIscendTheme.Colors.accentGlow)

                    DailyPhotoComparisonContext(start: start, end: end, store: store)
                }
            }
        }
    }

    private var progressDashboard: some View {
        DashboardGlassCard {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                AIscendSectionHeader(
                    eyebrow: "Evolution dashboard",
                    title: "Consistency is the story",
                    subtitle: "This turns your daily photos into progress signals without judging the missed days."
                )

                LazyVGrid(columns: columns, spacing: AIscendTheme.Spacing.medium) {
                    DailyPhotoProgressTile(title: "Upload streak", value: "\(store.currentStreakDays())d", symbol: "flame.fill", tint: AIscendTheme.Colors.accentAmber)
                    DailyPhotoProgressTile(title: "Consistency", value: "\(consistencyPercent)%", symbol: "target", tint: AIscendTheme.Colors.accentMint)
                    DailyPhotoProgressTile(title: "Timeline", value: "\(store.captureCount)", symbol: "photo.stack.fill", tint: AIscendTheme.Colors.accentCyan)
                    DailyPhotoProgressTile(title: "Milestone", value: nextMilestoneText, symbol: "sparkles", tint: AIscendTheme.Colors.accentGlow)
                }

                if isPremium {
                    DailyPhotoInsightCard(
                        title: "AI insight preview",
                        message: insightSummary
                    )
                } else {
                    DailyPhotoPremiumInsightLock {
                        onRequestPremiumFeature(.dailyPhotoProgress, "daily-photo-ai-insights")
                    }
                }

                DailyPhotoHeatmap(days: timelineDays)
            }
        }
    }

    private var nextMilestoneText: String {
        let count = store.captureCount
        if count < 7 { return "\(7 - count) to 7" }
        if count < 14 { return "\(14 - count) to 14" }
        if count < 30 { return "\(30 - count) to 30" }
        if count < 100 { return "\(100 - count) to 100" }
        return "100+"
    }

    private var insightSummary: String {
        if store.captureCount == 0 {
            return "Your first photo will start the monthly consistency story."
        }
        return "You uploaded \(store.captureCount) daily photos. Current timeline completion is \(consistencyPercent)%, with a \(store.currentStreakDays())-day active streak."
    }

    private var emptyStateCard: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                AIscendSectionHeader(
                    eyebrow: "Visual archive",
                    title: "Your daily photo grid will build itself from here",
                    subtitle: "Save the first photo and this screen will turn into a sorted archive with full previews and dated tiles."
                )

                HStack(spacing: AIscendTheme.Spacing.medium) {
                    AIscendIconOrb(symbol: "camera.aperture", accent: .dawn, size: 54)

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                        Text("Nothing saved yet")
                            .aiscendTextStyle(.cardTitle)

                        Text("A single photo is enough to start the archive and give the home widget something real to preview.")
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    }
                }
                .padding(AIscendTheme.Spacing.mediumLarge)
                .background(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                        .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.7))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                        .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                )

                Button(action: { showingCaptureSheet = true }) {
                    AIscendButtonLabel(title: "Take Your First Daily Photo", leadingSymbol: "camera.aperture")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            }
        }
    }

    private func archiveHeroTitle(for entry: DailyPhotoEntry) -> String {
        guard let date = DailyPhotoStore.date(from: entry.ymd) else {
            return entry.ymd
        }

        return date.formatted(.dateTime.weekday(.wide).month(.wide).day())
    }

    private func select(_ entry: DailyPhotoEntry) {
        if reduceMotion {
            selectedEntryID = entry.id
        } else {
            withAnimation(AIscendTheme.Motion.reveal) {
                selectedEntryID = entry.id
            }
        }
    }
}

private struct DailyPhotoSortToggle: View {
    let value: DailyPhotoSortOrder
    let onChange: (DailyPhotoSortOrder) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(DailyPhotoSortOrder.allCases) { option in
                Button {
                    onChange(option)
                } label: {
                    VStack(spacing: 2) {
                        Text(option.title)
                            .aiscendTextStyle(.caption, color: value == option ? .white : AIscendTheme.Colors.textSecondary)

                        Text(option == .newestFirst ? "Latest first" : "Earliest first")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(value == option ? Color.white.opacity(0.82) : AIscendTheme.Colors.textMuted)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .padding(.horizontal, AIscendTheme.Spacing.small)
                    .background(
                        Capsule(style: .continuous)
                            .fill(
                                value == option
                                    ? LinearGradient(
                                        colors: [
                                            AIscendTheme.Colors.accentPrimary,
                                            AIscendTheme.Colors.accentDeep
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                    : LinearGradient(
                                        colors: [
                                            AIscendTheme.Colors.surfaceHighlight.opacity(0.9),
                                            AIscendTheme.Colors.surfaceMuted.opacity(0.88)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                            )
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(
                                value == option ? AIscendTheme.Colors.accentGlow.opacity(0.54) : AIscendTheme.Colors.borderSubtle,
                                lineWidth: 1
                            )
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.accessibilityLabel)
            }
        }
        .padding(5)
        .background(
            Capsule(style: .continuous)
                .fill(Color.black.opacity(0.26))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct DailyPhotoArchiveHero: View {
    let entry: DailyPhotoEntry
    @ObservedObject var store: DailyPhotoStore

    private var timestampLabel: String {
        entry.createdAt.formatted(date: .abbreviated, time: .shortened)
    }

    private var isToday: Bool {
        entry.id == DailyPhotoStore.ymd(for: .now)
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.62))

            if let url = store.imageURL(for: entry) {
                AIscendCachedImage(localURL: url, maxPixelDimension: 1_000) {
                    Color.clear
                }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            }

            LinearGradient(
                colors: [
                    AIscendTheme.Colors.mediaScrimTop,
                    AIscendTheme.Colors.mediaScrimBottom
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                if isToday {
                    AIscendBadge(title: "Today", symbol: "sun.max.fill", style: .success)
                }

                Text(timestampLabel)
                    .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)

                Text("Stored locally and ready to compare against the rest of your grid.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            }
            .padding(AIscendTheme.Spacing.mediumLarge)
        }
        .frame(maxWidth: 420)
        .aspectRatio(DailyPhotoImageStyle.portraitAspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .frame(maxWidth: .infinity)
    }
}

private struct DailyPhotoArchiveGridTile: View {
    let entry: DailyPhotoEntry
    @ObservedObject var store: DailyPhotoStore
    let isSelected: Bool

    private var dayLabel: String {
        guard let date = DailyPhotoStore.date(from: entry.ymd) else {
            return entry.ymd
        }

        return date.formatted(.dateTime.day())
    }

    private var monthLabel: String {
        guard let date = DailyPhotoStore.date(from: entry.ymd) else {
            return ""
        }

        return date.formatted(.dateTime.month(.abbreviated).weekday(.abbreviated))
    }

    private var isToday: Bool {
        entry.id == DailyPhotoStore.ymd(for: .now)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.68))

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
                        AIscendTheme.Colors.overlayDark.opacity(0.74)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                if isToday {
                    AIscendBadge(title: "Today", symbol: "sun.max.fill", style: .success)
                        .padding(AIscendTheme.Spacing.small)
                }
            }
            .aspectRatio(DailyPhotoImageStyle.portraitAspectRatio, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(AIscendTheme.Colors.accentGlow.opacity(0.52), lineWidth: 1.4)
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.xSmall) {
                Text(dayLabel)
                    .font(.system(size: 30, weight: .bold, design: .default))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()

                Text(monthLabel.uppercased())
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .lineLimit(1)
            }
        }
    }
}

private struct DailyPhotoTimelineCard: View {
    let day: DailyPhotoTimelineDay
    @ObservedObject var store: DailyPhotoStore
    let onOpen: (DailyPhotoEntry) -> Void

    private var dateLabel: String {
        day.date.formatted(.dateTime.month(.abbreviated).day())
    }

    private var weekdayLabel: String {
        day.date.formatted(.dateTime.weekday(.abbreviated))
    }

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 12, height: 12)
                    .shadow(color: dotColor.opacity(0.34), radius: 10, x: 0, y: 0)

                Rectangle()
                    .fill(AIscendTheme.Colors.borderSubtle)
                    .frame(width: 1, height: 118)
            }

            content
        }
    }

    @ViewBuilder
    private var content: some View {
        switch day.state {
        case .uploaded(let entry):
            Button {
                onOpen(entry)
            } label: {
                HStack(spacing: AIscendTheme.Spacing.medium) {
                    DailyPhotoMiniImage(entry: entry, store: store)

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        HStack(spacing: AIscendTheme.Spacing.small) {
                            AIscendBadge(title: "Uploaded", symbol: "checkmark.circle.fill", style: .success)
                            if entry.routineCompleted {
                                AIscendBadge(title: "Routine", symbol: "figure.strengthtraining.traditional", style: .accent)
                            }
                        }

                        Text("\(weekdayLabel), \(dateLabel)")
                            .aiscendTextStyle(.cardTitle)

                        HStack(spacing: AIscendTheme.Spacing.small) {
                            if let mood = entry.mood, !mood.isEmpty {
                                DailyPhotoTinyChip(text: mood, symbol: "face.smiling")
                            }
                            if let score = entry.linkedScanScore {
                                DailyPhotoTinyChip(text: "Scan \(Int(score.rounded()))", symbol: "waveform.path.ecg")
                            }
                            DailyPhotoTinyChip(text: uploadText(for: entry), symbol: uploadSymbol(for: entry))
                        }
                    }

                    Spacer(minLength: 0)
                }
                .padding(AIscendTheme.Spacing.medium)
                .background(cardBackground)
                .overlay(cardStroke)
            }
            .buttonStyle(.plain)

        case .today:
            DailyPhotoPlaceholderTimelineCard(
                title: "No photo today.",
                subtitle: "Keep your streak alive with one clean frame.",
                dateLabel: "\(weekdayLabel), \(dateLabel)",
                symbol: "camera.aperture",
                tint: AIscendTheme.Colors.accentGlow
            )

        case .missed:
            DailyPhotoPlaceholderTimelineCard(
                title: "Missed day",
                subtitle: "No judgement. Tomorrow can still keep momentum warm.",
                dateLabel: "\(weekdayLabel), \(dateLabel)",
                symbol: "moon.zzz.fill",
                tint: AIscendTheme.Colors.textMuted
            )

        case .future:
            DailyPhotoPlaceholderTimelineCard(
                title: "Future placeholder",
                subtitle: "Ready when the day arrives.",
                dateLabel: "\(weekdayLabel), \(dateLabel)",
                symbol: "sparkles",
                tint: AIscendTheme.Colors.accentCyan
            )
        }
    }

    private var dotColor: Color {
        switch day.state {
        case .uploaded:
            AIscendTheme.Colors.success
        case .today:
            AIscendTheme.Colors.accentGlow
        case .missed:
            AIscendTheme.Colors.textMuted
        case .future:
            AIscendTheme.Colors.accentCyan
        }
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.76))
    }

    private var cardStroke: some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
    }

    private func uploadText(for entry: DailyPhotoEntry) -> String {
        switch entry.uploadState {
        case .localOnly: "Local"
        case .uploading: "Syncing"
        case .synced: "Synced"
        case .failed: "Retrying"
        }
    }

    private func uploadSymbol(for entry: DailyPhotoEntry) -> String {
        switch entry.uploadState {
        case .localOnly: "iphone"
        case .uploading: "arrow.triangle.2.circlepath"
        case .synced: "icloud.fill"
        case .failed: "icloud.slash.fill"
        }
    }
}

private struct DailyPhotoPlaceholderTimelineCard: View {
    let title: String
    let subtitle: String
    let dateLabel: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 54, height: 54)
                .background(Circle().fill(tint.opacity(0.13)))

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(dateLabel)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                Text(title)
                    .aiscendTextStyle(.cardTitle)
                Text(subtitle)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            }

            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.74))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct DailyPhotoMiniImage: View {
    let entry: DailyPhotoEntry
    @ObservedObject var store: DailyPhotoStore

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceInteractive)

            if store.imageURL(for: entry) != nil || entry.remotePhotoURL != nil {
                AIscendCachedImage(localURL: store.imageURL(for: entry), remoteURL: entry.remotePhotoURL, maxPixelDimension: 420) {
                    DailyPhotoImageLoadingPlaceholder(symbol: "photo")
                }
                .frame(width: 72, height: 96)
                .clipped()
            } else {
                Image(systemName: "photo")
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
        }
        .frame(width: 72, height: 96)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct DailyPhotoTinyChip: View {
    let text: String
    let symbol: String

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(AIscendTheme.Colors.textSecondary)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Capsule(style: .continuous).fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.9)))
    }
}

private struct DailyPhotoComparisonEmpty: View {
    var body: some View {
        DailyPhotoPlaceholderTimelineCard(
            title: "Two photos unlock comparison.",
            subtitle: "Save another day to open side-by-side, reveal, and progress context.",
            dateLabel: "Before / after",
            symbol: "rectangle.split.2x1",
            tint: AIscendTheme.Colors.accentGlow
        )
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

private struct DailyPhotoComparisonStage: View {
    let start: DailyPhotoEntry
    let end: DailyPhotoEntry
    let reveal: Double
    @ObservedObject var store: DailyPhotoStore

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                DailyPhotoComparisonImage(entry: start, store: store)

                DailyPhotoComparisonImage(entry: end, store: store)
                    .frame(width: proxy.size.width * reveal)
                    .clipped()

                Rectangle()
                    .fill(AIscendTheme.Colors.accentGlow)
                    .frame(width: 2)
                    .offset(x: proxy.size.width * reveal)
                    .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.8), radius: 12, x: 0, y: 0)

                HStack {
                    comparisonBadge(start.date?.formatted(.dateTime.month(.abbreviated).day()) ?? "Start")
                    Spacer()
                    comparisonBadge(end.date?.formatted(.dateTime.month(.abbreviated).day()) ?? "End")
                }
                .padding(AIscendTheme.Spacing.medium)
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(maxWidth: 620)
        .aspectRatio(DailyPhotoImageStyle.portraitAspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .frame(maxWidth: .infinity)
    }

    private func comparisonBadge(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .padding(.horizontal, AIscendTheme.Spacing.small)
            .padding(.vertical, AIscendTheme.Spacing.xSmall)
            .background(Capsule(style: .continuous).fill(Color.black.opacity(0.48)))
    }
}

private struct DailyPhotoComparisonImage: View {
    let entry: DailyPhotoEntry
    @ObservedObject var store: DailyPhotoStore

    var body: some View {
        ZStack {
            DailyPhotoImageLoadingPlaceholder(symbol: "person.crop.rectangle")

            if store.imageURL(for: entry) != nil || entry.remotePhotoURL != nil {
                AIscendCachedImage(localURL: store.imageURL(for: entry), remoteURL: entry.remotePhotoURL, maxPixelDimension: 1_400) {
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
                    Color(hex: "171B26"),
                    Color(hex: "0A0D14")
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

private extension DailyPhotoEntry {
    var remotePhotoURL: URL? {
        guard let photoUrl else {
            return nil
        }

        let trimmed = photoUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : URL(string: trimmed)
    }
}

private struct DailyPhotoComparisonContext: View {
    let start: DailyPhotoEntry
    let end: DailyPhotoEntry
    @ObservedObject var store: DailyPhotoStore

    private var daysApart: Int {
        guard let startDate = start.date, let endDate = end.date else {
            return 0
        }
        return abs(Calendar.current.dateComponents([.day], from: startDate, to: endDate).day ?? 0)
    }

    private var weightChange: String {
        guard let startWeight = start.weight, let endWeight = end.weight else {
            return "--"
        }
        let delta = endWeight - startWeight
        return String(format: "%+.1f", delta)
    }

    private var scanDelta: String {
        guard let startScore = start.linkedScanScore, let endScore = end.linkedScanScore else {
            return "--"
        }
        return String(format: "%+.1f", endScore - startScore)
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                DailyPhotoArchiveMetaPill(title: "Days apart", value: "\(daysApart)")
                DailyPhotoArchiveMetaPill(title: "Weight", value: weightChange)
                DailyPhotoArchiveMetaPill(title: "Scan delta", value: scanDelta)
            }

            VStack(spacing: AIscendTheme.Spacing.small) {
                DailyPhotoArchiveMetaPill(title: "Days apart", value: "\(daysApart)")
                DailyPhotoArchiveMetaPill(title: "Weight", value: weightChange)
                DailyPhotoArchiveMetaPill(title: "Scan delta", value: scanDelta)
            }
        }
    }
}

private struct DailyPhotoProgressTile: View {
    let title: String
    let value: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background(Circle().fill(tint.opacity(0.14)))

            Text(value)
                .aiscendTextStyle(.sectionTitle)

            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct DailyPhotoInsightCard: View {
    let title: String
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: "brain.head.profile", accent: .mint, size: 48)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Text(title)
                    .aiscendTextStyle(.cardTitle)

                Text(message)
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
            }
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceInteractive.opacity(0.78))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.16), lineWidth: 1)
        )
    }
}

private struct DailyPhotoPremiumInsightLock: View {
    let onUnlock: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: "sparkles", accent: .sky, size: 48)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    Text("AI monthly insight")
                        .aiscendTextStyle(.cardTitle)

                    AIscendBadge(title: "Premium", symbol: "lock.fill", style: .locked)
                }

                Text("Timeline, grid, details, and comparisons stay free. Premium adds the AI-written monthly progress readout when you want deeper reflection.")
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)

                Button(action: onUnlock) {
                    AIscendButtonLabel(title: "Unlock AI Insight", leadingSymbol: "sparkles")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
                .padding(.top, AIscendTheme.Spacing.xSmall)
            }
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceInteractive.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct DailyPhotoHeatmap: View {
    let days: [DailyPhotoTimelineDay]

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("Calendar heatmap")
                .aiscendTextStyle(.cardTitle)

            LazyVGrid(columns: columns, spacing: 5) {
                ForEach(days.reversed()) { day in
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(color(for: day.state))
                        .aspectRatio(1, contentMode: .fit)
                }
            }
        }
    }

    private func color(for state: DailyPhotoTimelineDay.State) -> Color {
        switch state {
        case .uploaded:
            AIscendTheme.Colors.success
        case .today:
            AIscendTheme.Colors.accentGlow
        case .missed:
            AIscendTheme.Colors.surfaceHighlight
        case .future:
            AIscendTheme.Colors.accentCyan.opacity(0.25)
        }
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
                onDelete()
                dismiss()
            } label: {
                AIscendButtonLabel(title: "Delete Photo", leadingSymbol: "trash.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .destructive))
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
    func aiscendDailyPhotoJPEGData(maxPixelDimension: CGFloat = 1_600, compressionQuality: CGFloat = 0.82) -> Data? {
        guard size.width > 0, size.height > 0 else {
            return nil
        }

        let cropRect = aiscendDailyPhotoCropRect
        let longestSide = max(cropRect.width, cropRect.height)
        let scale = min(1, maxPixelDimension / longestSide)
        let targetSize = CGSize(width: cropRect.width * scale, height: cropRect.height * scale)
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let cropped = renderer.image { _ in
            draw(
                in: CGRect(
                    x: -cropRect.minX * scale,
                    y: -cropRect.minY * scale,
                    width: size.width * scale,
                    height: size.height * scale
                )
            )
        }
        return cropped.jpegData(compressionQuality: compressionQuality)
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
