//
//  SkinLabsFreeScanFlowView.swift
//  AIscend
//
//  Free-tier Skin Labs scan. The photo never leaves the device and no analysis
//  runs: Vision maps the face on device (landmarks, then each skin zone, about
//  20 s), then the user lands on a locked results page
//  whose only unlocked action is building a generic routine from preferences.
//

import SwiftUI
import UIKit

/// Routes a Skin Labs scan request to the real analysis for Premium and the
/// local free flow for everyone else.
struct SkinLabsScanEntryView: View {
    @StateObject private var premiumAccess = PremiumAccessManager.shared
    @StateObject private var presence = ScanFlowPresence(.skinLabs)

    let userID: String?
    let onOpenRoutine: () -> Void
    let onDismiss: () -> Void

    init(
        userID: String? = nil,
        onOpenRoutine: @escaping () -> Void = {},
        onDismiss: @escaping () -> Void
    ) {
        self.userID = userID
        self.onOpenRoutine = onOpenRoutine
        self.onDismiss = onDismiss
    }

    var body: some View {
        if premiumAccess.isPremium {
            SkinAnalysisFlowView(onOpenRoutine: onOpenRoutine, onDismiss: onDismiss)
        } else {
            SkinLabsFreeScanFlowView(userID: userID, onOpenRoutine: onOpenRoutine, onDismiss: onDismiss)
        }
    }
}

private enum SkinLabsFreeScanPhase: Equatable {
    case capture
    case scanning
    case results
}

private enum SkinLabsFreeScanStage: Int, CaseIterable {
    case checkingPhoto
    case placingLandmarks
    case mappingZones
    case preparingResults

    var title: String {
        switch self {
        case .checkingPhoto: "Checking your photo"
        case .placingLandmarks: "Placing face landmarks"
        case .mappingZones: "Mapping skin zones"
        case .preparingResults: "Preparing your results"
        }
    }

    var symbol: String {
        switch self {
        case .checkingPhoto: "checkmark.shield.fill"
        case .placingLandmarks: "point.3.connected.trianglepath.dotted"
        case .mappingZones: "face.dashed"
        case .preparingResults: "sparkles"
        }
    }

    var cendiLine: String {
        switch self {
        case .checkingPhoto: "Making sure your face is clear and well lit."
        case .placingLandmarks: "Tracing your brows, eyes, nose, lips and jawline."
        case .mappingZones: "Mapping your skin zones one by one."
        case .preparingResults: "Putting your results together."
        }
    }

    /// Pacing for the on-device map, about 22 s with all five zones: slow
    /// enough to watch each part land, never padded with a step that isn't drawn.
    static let minimumCheckSeconds: TimeInterval = 2.5
    static let landmarkSeconds: TimeInterval = 4.5
    static let secondsPerZone: TimeInterval = 2.4
    static let preparingSeconds: TimeInterval = 2.5

    static func totalSeconds(zoneCount: Int, checkSeconds: TimeInterval = minimumCheckSeconds) -> TimeInterval {
        max(checkSeconds, minimumCheckSeconds) + landmarkSeconds + secondsPerZone * Double(max(zoneCount, 1)) + preparingSeconds
    }
}

struct SkinLabsFreeScanFlowView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var premiumAccess = PremiumAccessManager.shared

    let userID: String?
    let onOpenRoutine: () -> Void
    let onDismiss: () -> Void

    @State private var phase: SkinLabsFreeScanPhase = .capture
    @State private var selectedImage: UIImage?
    @State private var selectedImageData: Data?
    @State private var facePresentation: ProcessedFacePresentation?
    @State private var regionAnchors: [SkinFaceRegionAnchor] = []
    @State private var scanStartedAt: Date?
    @State private var usesFaceScanPhoto = false
    @State private var stage: SkinLabsFreeScanStage = .checkingPhoto
    @State private var mapScript = SkinLabsMapScript()
    @State private var mapFailed = false
    /// How long the on-device photo check really took, so the countdown stays honest.
    @State private var checkSeconds = SkinLabsFreeScanStage.minimumCheckSeconds
    @State private var scanTask: Task<Void, Never>?
    @State private var showsRoutineBuilder = false
    @State private var opensRoutineAfterBuilderDismissal = false
    @State private var premiumOffer: AIScendPremiumPaywallPresentation?

    init(
        userID: String? = nil,
        onOpenRoutine: @escaping () -> Void = {},
        onDismiss: @escaping () -> Void
    ) {
        self.userID = userID
        self.onOpenRoutine = onOpenRoutine
        self.onDismiss = onDismiss
    }

    var body: some View {
        ZStack {
            switch phase {
            case .capture:
                captureScreen
                    .transition(.opacity)
            case .scanning:
                scanningScreen
                    .transition(.opacity)
            case .results:
                SkinLabsFreeResultsScreen(
                    image: selectedImage,
                    onGetRoutine: getRoutine,
                    onUnlock: presentPaywall,
                    onClose: dismiss
                )
                .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
        }
        .preferredColorScheme(.dark)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.32), value: phase)
        .task {
            // Opened from face scan results: start with that scan's front photo.
            guard let photo = await SkinLabsFaceScanHandoff.takeRequestedPhoto(),
                  phase == .capture, selectedImage == nil
            else { return }
            selectedImage = photo.image
            selectedImageData = photo.data
            usesFaceScanPhoto = true
        }
        .onDisappear { scanTask?.cancel() }
        .alert("I couldn't find your face", isPresented: $mapFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Try a front-facing photo in clear, even light, with your whole face in frame.")
        }
        .fullScreenCover(
            isPresented: $showsRoutineBuilder,
            onDismiss: {
                guard opensRoutineAfterBuilderDismissal else { return }
                opensRoutineAfterBuilderDismissal = false
                onOpenRoutine()
            }
        ) {
            SkinCareRoutineBuilderFlowView(
                scan: nil,
                userID: userID,
                onContinue: {
                    opensRoutineAfterBuilderDismissal = true
                    showsRoutineBuilder = false
                },
                onDismiss: { showsRoutineBuilder = false }
            )
        }
        .fullScreenCover(item: $premiumOffer) { presentation in
            AIScendPremiumPaywallView(
                presentation: presentation,
                onDismiss: { premiumOffer = nil },
                onPurchase: { id in
                    await premiumAccess.purchase(productID: id)
                },
                onRestore: {
                    await premiumAccess.restorePurchases()
                }
            )
        }
    }

    private var captureScreen: some View {
        SkinLabsCaptureStep(
            isPremium: false,
            image: selectedImage,
            photoStatus: selectedImage == nil
                ? "Photo needed"
                : (usesFaceScanPhoto ? "Using your face scan photo" : "Ready to scan"),
            onPickImage: { image, data in
                selectedImage = image
                selectedImageData = data
                usesFaceScanPhoto = false
            },
            onContinue: selectedImage == nil ? nil : startScan,
            onClose: dismiss
        )
    }

    private var zones: [SkinLabsMapZone] { SkinLabsMapZone.available(in: regionAnchors) }

    private var cendiLine: String {
        if stage == .mappingZones, let index = mapScript.activeZone, zones.indices.contains(index) {
            return zones[index].cendiLine
        }
        return stage.cendiLine
    }

    private var scanningScreen: some View {
        SkinLabsScanLoaderView(
            headline: "Scanning your skin",
            cendiLine: cendiLine,
            // Anchors are relative to the Vision face crop, so draw on that once it exists.
            image: facePresentation.map { UIImage(cgImage: $0.displayImage) } ?? selectedImage,
            anchors: regionAnchors,
            landmarks: facePresentation?.landmarkContours ?? [],
            mapScript: mapScript,
            steps: SkinLabsFreeScanStage.allCases.map { SkinLabsLoaderStep(title: $0.title, symbol: $0.symbol) },
            currentStep: stage.rawValue,
            startedAt: scanStartedAt,
            duration: SkinLabsFreeScanStage.totalSeconds(zoneCount: zones.isEmpty ? SkinLabsMapZone.allCases.count : zones.count, checkSeconds: checkSeconds),
            isPaused: false,
            isRunningLong: false,
            onClose: dismiss
        ) {
            EmptyView()
        }
    }

    private func startScan() {
        scanTask?.cancel()
        stage = .checkingPhoto
        scanStartedAt = .now
        facePresentation = nil
        regionAnchors = []
        mapScript = SkinLabsMapScript()
        checkSeconds = SkinLabsFreeScanStage.minimumCheckSeconds
        phase = .scanning
        AIscendHaptics.softImpact()

        let data = selectedImageData
        scanTask = Task { @MainActor in
            let started = Date.now
            // Local Vision mapping only, for the landmark and zone map; nothing is uploaded.
            if let data {
                do {
                    let result = try await SkinLabsLocalFaceMapping.map(data)
                    facePresentation = result.presentation
                    regionAnchors = result.anchors
                } catch {
                    SkinAnalysisDiagnostics.landmark("local_mapping_failed", "flow=free error=\(error)")
                }
            }
            let checked = Date.now.timeIntervalSince(started)
            checkSeconds = checked
            guard await pause(SkinLabsFreeScanStage.minimumCheckSeconds - checked) else { return }
            guard facePresentation != nil, !zones.isEmpty else {
                // No face to map: ask for a clearer photo instead of drawing a map that isn't there.
                AIscendHaptics.warning()
                phase = .capture
                mapFailed = true
                return
            }

            stage = .placingLandmarks
            mapScript.showsLandmarks = true
            AIscendHaptics.selection()
            guard await pause(SkinLabsFreeScanStage.landmarkSeconds) else { return }

            stage = .mappingZones
            for index in zones.indices {
                mapScript.activeZone = index
                AIscendHaptics.selection()
                guard await pause(SkinLabsFreeScanStage.secondsPerZone) else { return }
                mapScript.mappedZones = index + 1
            }
            mapScript.activeZone = nil

            stage = .preparingResults
            guard await pause(SkinLabsFreeScanStage.preparingSeconds) else { return }
            AIscendHaptics.success()
            phase = .results
        }
    }

    /// Sleeps for the step; false once the scan was cancelled.
    private func pause(_ seconds: TimeInterval) async -> Bool {
        if seconds > 0 { try? await Task.sleep(for: .seconds(seconds)) }
        return !Task.isCancelled
    }

    private func getRoutine() {
        AIscendHaptics.softImpact()
        showsRoutineBuilder = true
    }

    private func presentPaywall() {
        premiumOffer = PaywallRouter.shared.makePresentation(
            feature: .personalisedSkinRoutine,
            placement: AIScendPremiumFeature.personalisedSkinRoutine.canonicalPaywallPlacement,
            source: "skin_labs_free_scan_results"
        )
    }

    private func dismiss() {
        scanTask?.cancel()
        onDismiss()
    }
}

private struct SkinLabsFreeResultsScreen: View {
    let image: UIImage?
    let onGetRoutine: () -> Void
    let onUnlock: () -> Void
    let onClose: () -> Void

    private let lockedRows = ["Skin score", "Skin age", "Acne & blemishes", "Texture", "Redness", "Under-eye", "Hydration", "Pigmentation"]

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    HStack {
                        AIscendBadge(title: "Scan complete", symbol: "checkmark.seal.fill", style: .accent)
                        Spacer()
                        Button(action: onClose) {
                            Image(systemName: "xmark")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Close Skin Labs")
                    }

                    AIscendSectionHeader(
                        eyebrow: "Skin Labs",
                        title: "Your skin results",
                        subtitle: "Detailed scores and your face map are part of Premium. Your starter routine is free."
                    )

                    photoCard

                    DashboardGlassCard(tone: .standard) {
                        VStack(spacing: 0) {
                            ForEach(lockedRows, id: \.self) { row in
                                lockedRow(row)
                                if row != lockedRows.last {
                                    Divider().overlay(AIscendTheme.Colors.borderSubtle)
                                }
                            }
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Detailed skin results are locked")

                    Button(action: onGetRoutine) {
                        AIscendButtonLabel(title: "Get Me My Routine", leadingSymbol: "wand.and.stars", trailingSymbol: "arrow.right")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                    .accessibilityIdentifier("skin-labs-free-get-routine")

                    Button(action: onUnlock) {
                        AIscendButtonLabel(title: "Unlock Full Results", leadingSymbol: "lock.open.fill")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    .accessibilityIdentifier("skin-labs-free-unlock")

                    Text("Cosmetic guidance only. Skin Labs does not diagnose skin conditions.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
            .overlay(alignment: .top) { AIscendStatusBarScrim() }
        }
        .accessibilityIdentifier("skin-labs-free-results")
    }

    private var photoCard: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 18)
            } else {
                AIscendTheme.Colors.surfaceMuted
            }
            AIscendTheme.Colors.appBackground.opacity(0.45)
            VStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text("Face map locked")
                    .aiscendTextStyle(.cardTitle)
            }
        }
        .frame(height: 220)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Face map locked")
    }

    private func lockedRow(_ title: String) -> some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Text(title)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            Spacer()
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight)
                .frame(width: 64, height: 10)
            Image(systemName: "lock.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .frame(minHeight: 48)
    }
}

#if DEBUG
#Preview {
    SkinLabsFreeScanFlowView(userID: nil, onOpenRoutine: {}, onDismiss: {})
}
#endif
