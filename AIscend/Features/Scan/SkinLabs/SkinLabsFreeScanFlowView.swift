//
//  SkinLabsFreeScanFlowView.swift
//  AIscend
//
//  Free-tier Skin Labs scan. The photo never leaves the device and no analysis
//  runs: after a short scan sequence the user lands on a locked results page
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
    case mappingRegions
    case readingSignals
    case preparingResults

    var title: String {
        switch self {
        case .checkingPhoto: "Checking your photo"
        case .mappingRegions: "Mapping facial regions"
        case .readingSignals: "Reading skin signals"
        case .preparingResults: "Preparing your results"
        }
    }

    var symbol: String {
        switch self {
        case .checkingPhoto: "checkmark.shield.fill"
        case .mappingRegions: "face.dashed"
        case .readingSignals: "waveform.path.ecg"
        case .preparingResults: "sparkles"
        }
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
    @State private var usesFaceScanPhoto = false
    @State private var stage: SkinLabsFreeScanStage = .checkingPhoto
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
            usesFaceScanPhoto = true
        }
        .onDisappear { scanTask?.cancel() }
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
        ScanCapturePageView(
            title: "Choose a clear skin photo",
            subtitle: "Face the camera directly in natural, even light. Keep your full face visible and avoid sunglasses, heavy obstructions, beauty filters, and edited photos.",
            image: selectedImage,
            symbol: "face.smiling",
            guide: .front,
            buttonTitle: selectedImage == nil ? "Choose Photo" : "Choose Another",
            stepTitle: selectedImage == nil
                ? "Photo needed"
                : (usesFaceScanPhoto ? "Using your face scan photo" : "Ready to scan"),
            flowTitle: "Skin Labs",
            showsSideProfileStep: false,
            cropsPhotoToPortrait: true,
            validatesFaceOnImport: true,
            fitsPhotoInFrame: false,
            onBack: nil,
            onClose: dismiss,
            onPickImage: { image, _ in
                selectedImage = image
                usesFaceScanPhoto = false
            },
            onContinue: selectedImage == nil ? nil : startScan,
            continueTitle: "Scan My Skin",
            footnote: "Your photo stays on this device."
        )
    }

    private var scanningScreen: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    HStack {
                        AIscendBadge(title: "Skin Labs", symbol: "scope", style: .accent)
                        Spacer()
                        closeButton
                    }

                    SkinLabsFreeScannerVisual(image: selectedImage, stage: stage)

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        Text("Scanning your skin")
                            .aiscendTextStyle(.screenTitle)
                        Text(stage.title)
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                            .contentTransition(.opacity)
                        SwiftUI.ProgressView(value: progress)
                            .tint(AIscendTheme.Colors.accentGlow)
                            .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: progress)
                            .accessibilityLabel("Scan progress")
                            .accessibilityValue("Step \(stage.rawValue + 1) of \(SkinLabsFreeScanStage.allCases.count)")
                    }

                    DashboardGlassCard(tone: .standard) {
                        VStack(spacing: 0) {
                            ForEach(SkinLabsFreeScanStage.allCases, id: \.rawValue) { item in
                                stageRow(item)
                                if item != .preparingResults {
                                    Divider().overlay(AIscendTheme.Colors.borderSubtle)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
        }
    }

    private func stageRow(_ item: SkinLabsFreeScanStage) -> some View {
        let isComplete = item.rawValue < stage.rawValue
        let isCurrent = item == stage
        return HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: isComplete ? "checkmark.circle.fill" : item.symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(isComplete ? AIscendTheme.Colors.success : (isCurrent ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted))
                .frame(width: 28)
            Text(item.title)
                .aiscendTextStyle(.secondaryBody, color: isCurrent ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
            Spacer()
            if isCurrent {
                SwiftUI.ProgressView()
                    .controlSize(.small)
                    .tint(AIscendTheme.Colors.accentGlow)
            }
        }
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }

    private var closeButton: some View {
        Button(action: dismiss) {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .frame(width: 44, height: 44)
                .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close Skin Labs")
    }

    private var progress: Double {
        Double(stage.rawValue + 1) / Double(SkinLabsFreeScanStage.allCases.count)
    }

    private func startScan() {
        scanTask?.cancel()
        stage = .checkingPhoto
        phase = .scanning
        AIscendHaptics.softImpact()

        scanTask = Task { @MainActor in
            let stageDuration: UInt64 = reduceMotion ? 700_000_000 : 2_200_000_000
            for item in SkinLabsFreeScanStage.allCases {
                guard !Task.isCancelled else { return }
                stage = item
                try? await Task.sleep(nanoseconds: stageDuration)
            }
            guard !Task.isCancelled else { return }
            AIscendHaptics.success()
            phase = .results
        }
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

private struct SkinLabsFreeScannerVisual: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let image: UIImage?
    let stage: SkinLabsFreeScanStage

    var body: some View {
        Group {
            if reduceMotion {
                scanner(at: 0)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                    scanner(at: timeline.date.timeIntervalSinceReferenceDate)
                }
            }
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .frame(maxWidth: 360)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.34), lineWidth: 1)
        }
        .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.20), radius: 24, y: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Skin scan in progress")
    }

    private func scanner(at time: TimeInterval) -> some View {
        GeometryReader { geometry in
            let animationTime = time.truncatingRemainder(dividingBy: 60)
            let scanPosition = reduceMotion ? 0.5 : (sin(animationTime * 0.9) + 1) / 2

            ZStack {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                } else {
                    AIscendTheme.Colors.surfaceMuted
                }

                LinearGradient(
                    colors: [Color.black.opacity(0.22), AIscendTheme.Colors.appBackground.opacity(0.76)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                Circle()
                    .trim(from: 0.06, to: 0.72)
                    .stroke(
                        AngularGradient(colors: [.clear, AIscendTheme.Colors.accentGlow, .clear], center: .center),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round)
                    )
                    .frame(width: 190, height: 190)
                    .rotationEffect(.degrees(reduceMotion ? -35 : animationTime * 24))

                Image(systemName: stage.symbol)
                    .font(.system(size: 48, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .contentTransition(.symbolEffect(.replace))

                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [.clear, AIscendTheme.Colors.accentGlow.opacity(0.85), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: 2)
                    .shadow(color: AIscendTheme.Colors.accentGlow, radius: 8)
                    .position(x: geometry.size.width / 2, y: 26 + ((geometry.size.height - 52) * scanPosition))
            }
        }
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
