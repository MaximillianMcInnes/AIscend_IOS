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
        .frame(height: 118)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(
                    emphasizesToday ? AIscendTheme.Colors.accentGlow.opacity(0.44) : AIscendTheme.Colors.borderSubtle,
                    lineWidth: 1
                )
        )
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
            .frame(height: 118)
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
    @State private var showingCameraCapture = false
    @State private var cameraAlert: DailyPhotoCameraAlert?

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

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                AIscendBackdrop()
                DashboardAmbientLayer()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        topBar(topInset: geometry.safeAreaInsets.top)
                        headerSection

                        if let feedbackMessage {
                            feedbackBanner(feedbackMessage)
                        }

                        previewCard
                    }
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, AIscendTheme.Spacing.mediumLarge)
                    .padding(.bottom, 144 + geometry.safeAreaInsets.bottom)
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
        .fullScreenCover(isPresented: $showingCameraCapture) {
            AIscendEditedCameraPicker(
                onImagePicked: { image in
                    showingCameraCapture = false

                    Task {
                        await saveCapturedImage(image)
                    }
                },
                onCancel: {
                    showingCameraCapture = false
                }
            )
            .ignoresSafeArea()
        }
        .alert(item: $cameraAlert) { alert in
            switch alert {
            case .unavailable:
                return Alert(
                    title: Text(alert.title),
                    message: Text(alert.message),
                    dismissButton: .default(Text("OK"))
                )

            case .denied:
                return Alert(
                    title: Text(alert.title),
                    message: Text(alert.message),
                    primaryButton: .default(Text("Settings")) {
                        openAppSettings()
                    },
                    secondaryButton: .cancel()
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

    private func topBar(topInset: CGFloat) -> some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            AIscendBrandMark(size: 44, showsWordmark: true)

            Spacer(minLength: 0)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(
                        Circle()
                            .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.88))
                    )
                    .overlay(
                        Circle()
                            .stroke(AIscendTheme.Colors.borderStrong, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .disabled(isSaving)
        }
        .padding(.top, topInset + AIscendTheme.Spacing.small)
    }

    private var headerSection: some View {
        AIscendSectionHeader(
            eyebrow: todayLabel,
            title: store.hasPhotoToday ? "Update today's photo" : "Take today's photo",
            subtitle: store.hasPhotoToday
                ? "Today's AIscend photo is saved. Keep it, retake it, or choose a better frame."
                : "Save one clean daily frame in AIscend, either from the camera or your photo library.",
            prominence: .standard
        )
    }

    private var previewTitle: String {
        store.hasPhotoToday ? "Today's Photo" : "Preview"
    }

    private var previewSubtitle: String {
        store.hasPhotoToday
            ? "Retake it if you want a better shot."
            : "Use the in-app camera or pick one from Photos."
    }

    private var previewPlaceholder: some View {
        VStack(spacing: AIscendTheme.Spacing.medium) {
            AIscendBrandMark(size: 72, showsWordmark: false)

            VStack(spacing: AIscendTheme.Spacing.xxSmall) {
                Text("No photo yet")
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)

                Text("Take a photo or select one to save today's entry.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(AIscendTheme.Spacing.large)
    }

    private var savedBadge: some View {
        Label("Saved", systemImage: "checkmark.circle.fill")
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.success)
            .padding(.horizontal, AIscendTheme.Spacing.small)
            .padding(.vertical, AIscendTheme.Spacing.xSmall)
            .background(
                Capsule(style: .continuous)
                    .fill(AIscendTheme.Colors.success.opacity(0.14))
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(AIscendTheme.Colors.success.opacity(0.30), lineWidth: 1)
            )
    }

    private var previewCard: some View {
        DailyPhotoSheetCard {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                    Text(previewTitle)
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)

                    Spacer(minLength: 0)

                    if store.hasPhotoToday {
                        savedBadge
                    }
                }

                Text(previewSubtitle)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)

                ZStack {
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    AIscendTheme.Colors.surfaceMuted.opacity(0.96),
                                    AIscendTheme.Colors.deepPurpleBlack.opacity(0.98)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )

                    if let entry = store.todayEntry {
                        DailyPhotoHeroPreview(entry: entry, store: store)
                    } else {
                        previewPlaceholder
                    }
                }
                .frame(height: 320)
                .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                        .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                )
            }
        }
    }

    private var actionBar: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            if isSaving {
                ProgressView("Saving today's photo...")
                    .frame(maxWidth: .infinity, alignment: .center)
            }

            if canUseCamera {
                VStack(spacing: AIscendTheme.Spacing.small) {
                    cameraActionButton
                    libraryActionButton
                }
            } else {
                libraryActionButton
            }

            if store.hasPhotoToday {
                Button(action: onDismiss) {
                    AIscendButtonLabel(title: "Done", leadingSymbol: "checkmark.circle.fill")
                }
                .buttonStyle(AIscendButtonStyle(variant: .ghost))
                .disabled(isSaving)
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.mediumLarge)
        .padding(.top, AIscendTheme.Spacing.small)
        .padding(.bottom, AIscendTheme.Spacing.mediumLarge)
        .background(
            LinearGradient(
                colors: [
                    AIscendTheme.Colors.deepPurpleBlack.opacity(0.12),
                    AIscendTheme.Colors.deepPurpleBlack.opacity(0.96)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        )
    }

    private var cameraActionButton: some View {
        Button(action: startCameraCapture) {
            AIscendButtonLabel(title: cameraButtonTitle, leadingSymbol: "camera.fill")
        }
        .buttonStyle(AIscendButtonStyle(variant: .primary))
        .disabled(isSaving)
    }

    private var libraryActionButton: some View {
        Group {
            if canUseCamera {
                Button(action: openPhotoLibrary) {
                    AIscendButtonLabel(title: libraryButtonTitle, leadingSymbol: "photo.on.rectangle.angled")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            } else {
                Button(action: openPhotoLibrary) {
                    AIscendButtonLabel(title: libraryButtonTitle, leadingSymbol: "photo.on.rectangle.angled")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            }
        }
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
            showingCameraCapture = true
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    if granted {
                        showingCameraCapture = true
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
                UIImage(data: data)?.jpegData(compressionQuality: 0.88)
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
        guard let compressedData = image.jpegData(compressionQuality: 0.88) else {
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

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                onDismiss()
            }
        } catch {
            feedbackMessage = error.localizedDescription
            isSaving = false
        }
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
                Text("Today's local capture")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                Text(entry.createdAt.formatted(date: .abbreviated, time: .shortened))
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
                    .frame(height: 92)

                if let url = store.imageURL(for: entry) {
                    AIscendCachedImage(localURL: url, maxPixelDimension: 360) {
                        Color.clear
                    }
                        .frame(maxWidth: .infinity)
                        .frame(height: 92)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                } else {
                    Image(systemName: "camera.aperture")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
            }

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
            "This device does not have a camera available for in-app capture."
        case .denied:
            "Allow camera access in Settings to capture today's photo without leaving the app."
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
        drawCornerBrackets(in: focusRect)
        drawInstruction(in: rect)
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
}

struct DailyPhotoArchiveView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ObservedObject var store: DailyPhotoStore
    let onDismiss: () -> Void

    @State private var selectedEntryID: DailyPhotoEntry.ID?
    @State private var showingCaptureSheet = false
    @State private var sortOrder: DailyPhotoSortOrder = .newestFirst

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
                        gridCard(selectedEntryID: featuredEntry.id)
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
                    showingCaptureSheet = false
                }
            )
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

                Text("A dedicated photo timeline without a navbar, built for quick comparison and cleaner browsing.")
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
                        DailyPhotoArchiveMetaPill(title: "Sort", value: sortOrder.accessibilityLabel)
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        DailyPhotoArchiveMetaPill(title: "Saved", value: captureCountLabel)
                        DailyPhotoArchiveMetaPill(title: "Current streak", value: streakLabel)
                        DailyPhotoArchiveMetaPill(title: "Sort", value: sortOrder.accessibilityLabel)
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
        .frame(maxWidth: .infinity)
        .frame(height: 340)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(AIscendTheme.Colors.borderStrong, lineWidth: 1)
        )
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
            .frame(height: 172)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(
                        isSelected ? AIscendTheme.Colors.accentGlow.opacity(0.52) : AIscendTheme.Colors.borderSubtle,
                        lineWidth: isSelected ? 1.4 : 1
                    )
            )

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
