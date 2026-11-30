//
//  SkinLabsScanSteps.swift
//  AIscend
//
//  Skin Labs' own capture and loading screens, shared by the Premium and free
//  flows: Cendi's short intro, a one-screen photo step and the scan loader
//  that maps the face region by region with an honest ETA.
//

import PhotosUI
import SwiftUI
import UIKit

// MARK: - Capture step

/// Cendi's intro (first visit only), then the photo step.
struct SkinLabsCaptureStep: View {
    static let introSeenKey = "skinLabs.introSeen"

    let isPremium: Bool
    let image: UIImage?
    let photoStatus: String
    let onPickImage: (UIImage, Data) -> Void
    let onContinue: (() -> Void)?
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsIntro = !UserDefaults.standard.bool(forKey: SkinLabsCaptureStep.introSeenKey)

    var body: some View {
        ZStack {
            if showsIntro {
                SkinLabsIntroView(isPremium: isPremium, onClose: onClose) {
                    UserDefaults.standard.set(true, forKey: Self.introSeenKey)
                    showsIntro = false
                }
                .transition(.opacity)
            } else {
                SkinLabsPhotoStep(
                    image: image,
                    photoStatus: photoStatus,
                    onPickImage: onPickImage,
                    onContinue: onContinue,
                    onClose: onClose
                )
                .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: showsIntro)
    }
}

/// A big Cendi introduces Skin Labs in four short typed beats.
private struct SkinLabsIntroView: View {
    let isPremium: Bool
    let onClose: () -> Void
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var beat = 0
    @State private var cue: CendiCue? = CendiCue(.wave, then: .happiness)
    @State private var isTalking = false
    @State private var talkTask: Task<Void, Never>?

    private struct Beat {
        let line: String
        let symbol: String
        let takeaway: String
        let act: CendiAct
    }

    private var beats: [Beat] {
        if isPremium {
            return [
                Beat(line: "Welcome to Skin Labs. I read one clear front photo of your skin.", symbol: "camera.fill", takeaway: "1 front photo", act: .wave),
                Beat(line: "I check cosmetic signals zone by zone: texture, pores, tone, redness, shine and dryness.", symbol: "square.grid.3x3.topleft.filled", takeaway: "6 skin signals", act: .demonstrateScan),
                Beat(line: "You get a routine matched to your skin, with apply, wait and rinse timers. Rescan to see your progress.", symbol: "timer", takeaway: "Matched routine", act: .thinkThenHappy),
                Beat(line: "It takes about 2–3 minutes. Leave the app if you like. I keep going and show progress on your Lock Screen.", symbol: "lock.iphone", takeaway: "Runs in background", act: .reassure)
            ]
        }
        return [
            Beat(line: "Welcome to Skin Labs. One clear front photo is all I need.", symbol: "camera.fill", takeaway: "1 front photo", act: .wave),
            Beat(line: "Your photo stays on this phone. I walk your face zone by zone in a few seconds.", symbol: "lock.shield.fill", takeaway: "Stays on device", act: .demonstrateScan),
            Beat(line: "You get a free starter routine with apply, wait and rinse timers.", symbol: "timer", takeaway: "Starter routine", act: .thinkThenHappy),
            Beat(line: "Premium adds your full skin scores, a routine matched to your skin and progress over time.", symbol: "sparkles", takeaway: "Full report", act: .acknowledge)
        ]
    }

    private var isLastBeat: Bool { beat == beats.count - 1 }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            VStack(spacing: AIscendTheme.Spacing.medium) {
                HStack {
                    AIscendBadge(title: "Skin Labs", symbol: "sparkles", style: .accent)
                    Spacer()
                    if !isLastBeat {
                        Button("Skip", action: onDone)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .frame(minWidth: 44, minHeight: 44)
                            .accessibilityIdentifier("skin-labs-intro-skip")
                    }
                    SkinLabsCloseButton(action: onClose)
                }

                Spacer(minLength: 0)

                CendiCharacter(size: 170, cue: cue, expression: .happiness, outfit: .skin, isTalking: isTalking)
                    .frame(height: 210)
                    .accessibilityLabel("Cendi")

                CendiBubble(text: beats[beat].line, fontSize: 19, tailEdge: .top, alignment: .center)

                takeaways

                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    ForEach(beats.indices, id: \.self) { index in
                        Capsule()
                            .fill(index <= beat ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted.opacity(0.35))
                            .frame(width: index == beat ? 22 : 7, height: 7)
                    }
                }
                .accessibilityHidden(true)

                Button(action: advance) {
                    AIscendButtonLabel(title: isLastBeat ? "Choose My Photo" : "Next", trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("skin-labs-intro-next")
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, AIscendTheme.Spacing.xSmall)
            .padding(.bottom, AIscendTheme.Spacing.medium)
            .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8), value: beat)
        }
        .onAppear { talk() }
        .onDisappear { talkTask?.cancel() }
    }

    /// What the user has heard so far, one chip per beat, laid out from the start so nothing reflows.
    private var takeaways: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AIscendTheme.Spacing.xSmall) {
            ForEach(beats.indices, id: \.self) { index in
                Label(beats[index].takeaway, systemImage: beats[index].symbol)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background(Capsule().fill(AIscendTheme.Colors.accentGlow.opacity(0.14)))
                    .overlay(Capsule().stroke(AIscendTheme.Colors.accentGlow.opacity(0.3), lineWidth: 1))
                    .opacity(index <= beat ? 1 : 0)
                    .scaleEffect(index <= beat || reduceMotion ? 1 : 0.9)
                    .accessibilityHidden(index > beat)
            }
        }
    }

    private func advance() {
        AIscendHaptics.softImpact()
        guard !isLastBeat else {
            onDone()
            return
        }
        beat += 1
        cue = CendiCue(beats[beat].act, then: .happiness)
        talk()
    }

    /// The jaw flaps while the bubble types (48 characters a second in CendiTypewriterText).
    private func talk() {
        talkTask?.cancel()
        guard !reduceMotion else { return }
        let seconds = Double(beats[beat].line.count) / 48
        isTalking = true
        talkTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            isTalking = false
        }
    }
}

/// One screen, no scrolling: header, a large 3:4 photo, rule chips and the actions.
private struct SkinLabsPhotoStep: View {
    let image: UIImage?
    let photoStatus: String
    let onPickImage: (UIImage, Data) -> Void
    let onContinue: (() -> Void)?
    let onClose: () -> Void

    @State private var pickerItem: PhotosPickerItem?
    @State private var showsCamera = false
    @State private var isLoading = false
    @State private var importError: String?
    @State private var importTask: Task<Void, Never>?

    private var canUseCamera: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    private let rules: [(symbol: String, title: String)] = [
        ("sun.max.fill", "Even light"),
        ("face.smiling", "Full face"),
        ("sunglasses.fill", "No shades"),
        ("wand.and.stars", "No filters")
    ]

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            VStack(spacing: AIscendTheme.Spacing.small) {
                header

                GeometryReader { geometry in
                    let width = min(geometry.size.width, geometry.size.height * 0.75)
                    photoFrame
                        .frame(width: width, height: width / 0.75)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    ForEach(rules, id: \.title) { rule in
                        VStack(spacing: 4) {
                            Image(systemName: rule.symbol)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            Text(rule.title)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AIscendTheme.Spacing.xSmall)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(AIscendTheme.Colors.surfaceGlass))
                    }
                }
                .accessibilityElement(children: .combine)

                actions
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, AIscendTheme.Spacing.mediumLarge)
            .padding(.top, AIscendTheme.Spacing.xSmall)
            .padding(.bottom, AIscendTheme.Spacing.xSmall)
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            pickerItem = nil
            isLoading = true
            importTask?.cancel()
            importTask = Task {
                guard let data = try? await item.loadTransferable(type: Data.self) else {
                    reject("AIscend could not load that photo.")
                    return
                }
                await accept(UIImage.aiscendPreparedScanImage(from: data, cropToPortrait: true, encoding: .jpeg))
            }
        }
        .onDisappear { importTask?.cancel() }
        .fullScreenCover(isPresented: $showsCamera) {
            AIscendEditedCameraPicker(
                guide: .front,
                onImagePicked: { photo in
                    showsCamera = false
                    isLoading = true
                    importTask?.cancel()
                    importTask = Task {
                        let prepared = await Task.detached(priority: .userInitiated) {
                            photo.aiscendPreparedScanImage(cropToPortrait: true, encoding: .jpeg)
                        }.value
                        await accept(prepared)
                    }
                },
                onCancel: { showsCamera = false }
            )
            .ignoresSafeArea()
        }
        .alert(
            "Try another photo",
            isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "")
        }
    }

    private var header: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            CendiView(mood: .happy, size: 44, outfit: .skincare, isInteractive: false)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text("Choose a clear skin photo")
                    .font(.system(size: 19, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("Skin Labs · \(photoStatus)")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            SkinLabsCloseButton(action: onClose)
        }
    }

    private var photoFrame: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                AIscendTheme.Colors.surfaceMuted
                VStack(spacing: AIscendTheme.Spacing.small) {
                    Image(systemName: "face.dashed")
                        .font(.system(size: 64, weight: .light))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    Text("Add a clear, front-on photo")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                }
            }
            if isLoading {
                Color.black.opacity(0.45)
                SwiftUI.ProgressView().tint(.white).controlSize(.large)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(image == nil ? 0.25 : 0.5), lineWidth: 1.5)
        }
        .overlay(alignment: .topLeading) {
            if image != nil {
                Label("Photo ready", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .padding(.horizontal, AIscendTheme.Spacing.small)
                    .padding(.vertical, AIscendTheme.Spacing.xSmall)
                    .background(Capsule().fill(.ultraThinMaterial))
                    .padding(AIscendTheme.Spacing.small)
            }
        }
        .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.22), radius: 24, y: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(image == nil ? "No photo yet" : "Your skin photo")
    }

    private var actions: some View {
        VStack(spacing: AIscendTheme.Spacing.xSmall) {
            if image != nil, let onContinue {
                Button(action: onContinue) {
                    AIscendButtonLabel(title: "Scan My Skin", trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("skin-labs-scan-my-skin")
            }

            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                if canUseCamera {
                    Button { showsCamera = true } label: {
                        AIscendButtonLabel(title: image == nil ? "Take Photo" : "Retake", leadingSymbol: "camera.fill")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: image == nil ? .primary : .secondary))
                }

                PhotosPicker(selection: $pickerItem, matching: .images, preferredItemEncoding: .compatible) {
                    AIscendButtonLabel(title: image == nil ? "Upload" : "Replace", leadingSymbol: "photo.on.rectangle")
                }
                .buttonStyle(AIscendButtonStyle(variant: image == nil && !canUseCamera ? .primary : .secondary))
            }
        }
        .disabled(isLoading)
    }

    /// Same checks as the face scan capture: JPEG for the skin API, one clear face.
    private func accept(_ prepared: (image: UIImage, data: Data)?) async {
        guard !Task.isCancelled else { return }
        guard let prepared else {
            reject("That photo format is not supported.")
            return
        }
        if let issue = await ScanPhotoLocalCheck.issue(in: prepared.image, slot: .front) {
            guard !Task.isCancelled else { return }
            reject(issue)
            return
        }
        guard !Task.isCancelled else { return }
        onPickImage(prepared.image, prepared.data)
        AIscendHaptics.softImpact()
        isLoading = false
    }

    private func reject(_ message: String) {
        isLoading = false
        AIscendHaptics.warning()
        importError = message
    }
}

// MARK: - Loader

struct SkinLabsLoaderStep: Hashable {
    let title: String
    let symbol: String
}

/// The scan in progress: the photo mapped region by region, Cendi narrating the
/// current step, a smooth progress bar with a countdown that turns into
/// "Almost done" instead of sitting at 0:00, and the step list.
struct SkinLabsScanLoaderView<Extra: View>: View {
    let headline: String
    let cendiLine: String
    let image: UIImage?
    let anchors: [SkinFaceRegionAnchor]
    var landmarks: [[NormalizedFacePoint]] = []
    /// Set by a paced scan so the map draws in step with the Cendi line.
    var mapScript: SkinLabsMapScript? = nil
    let steps: [SkinLabsLoaderStep]
    /// Nil before the step schedule starts (preparing, uploading, reconnecting).
    let currentStep: Int?
    /// When the schedule started; nil shows the total estimate instead of a countdown.
    let startedAt: Date?
    let duration: TimeInterval
    let isPaused: Bool
    let isRunningLong: Bool
    let onClose: () -> Void
    @ViewBuilder let extra: Extra

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            VStack(spacing: 0) {
                // Outside the ScrollView so nothing scrolls under the status bar.
                HStack {
                    AIscendBadge(title: "Skin Labs", symbol: "scope", style: .accent)
                    Spacer()
                    SkinLabsCloseButton(action: onClose)
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.xSmall)
                .padding(.bottom, AIscendTheme.Spacing.small)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        SkinLabsRegionMapView(image: image, anchors: anchors, landmarks: landmarks, script: mapScript, isActive: !isPaused)

                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                            Text(headline)
                                .aiscendTextStyle(.screenTitle)
                                .fixedSize(horizontal: false, vertical: true)
                            HStack(alignment: .center, spacing: AIscendTheme.Spacing.xSmall) {
                                CendiView(
                                    mood: isPaused ? .waiting : .scanning,
                                    size: 58,
                                    state: isPaused ? .idle : .thinking,
                                    outfit: .skincare,
                                    isInteractive: false
                                )
                                .frame(width: 64, height: 64)
                                CendiBubble(text: cendiLine, fontSize: 15)
                            }
                        }

                        progress

                        extra

                        DashboardGlassCard(tone: .standard) {
                            VStack(spacing: 0) {
                                ForEach(steps.indices, id: \.self) { index in
                                    stepRow(index)
                                    if index < steps.count - 1 {
                                        Divider().overlay(AIscendTheme.Colors.borderSubtle)
                                    }
                                }
                            }
                        }
                        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.8), value: currentStep)
                    }
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.bottom, AIscendTheme.Spacing.xxLarge)
                }
            }
        }
    }

    private var progress: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let value = Self.progress(at: context.date, startedAt: isPaused ? nil : startedAt, duration: duration)
            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                SwiftUI.ProgressView(value: value)
                    .tint(AIscendTheme.Colors.accentGlow)
                    .animation(reduceMotion ? nil : .linear(duration: 1), value: value)
                    .accessibilityLabel("Estimated scan progress")
                HStack {
                    Text("Step \((currentStep ?? 0) + 1) of \(steps.count)")
                    Spacer()
                    Text(Self.etaText(at: context.date, startedAt: isPaused ? nil : startedAt, duration: duration, isRunningLong: isRunningLong))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                        .animation(reduceMotion ? nil : .default, value: context.date)
                }
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .lineLimit(1)
            }
        }
    }

    private func stepRow(_ index: Int) -> some View {
        let step = steps[index]
        let current = currentStep ?? -1
        let isComplete = index < current
        let isCurrent = index == current
        return HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: isComplete ? "checkmark.circle.fill" : step.symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(isComplete ? AIscendTheme.Colors.success : (isCurrent ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted))
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.pulse, isActive: isCurrent && !isPaused && !reduceMotion)
                .frame(width: 28)
            Text(step.title)
                .aiscendTextStyle(.secondaryBody, color: isCurrent ? AIscendTheme.Colors.textPrimary : (isComplete ? AIscendTheme.Colors.textSecondary : AIscendTheme.Colors.textMuted))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer()
            if isCurrent && !isPaused {
                SwiftUI.ProgressView()
                    .controlSize(.small)
                    .tint(AIscendTheme.Colors.accentGlow)
            }
        }
        .frame(minHeight: 50)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isComplete ? "Done" : (isCurrent ? "In progress" : "Waiting"))
    }

    /// Time-based so the bar keeps creeping between steps; stops short of full until the result lands.
    static func progress(at date: Date, startedAt: Date?, duration: TimeInterval) -> Double {
        guard let startedAt, duration > 0 else { return 0.04 }
        return min(max(date.timeIntervalSince(startedAt) / duration, 0.02), 0.97)
    }

    static func etaText(at date: Date, startedAt: Date?, duration: TimeInterval, isRunningLong: Bool) -> String {
        if isRunningLong { return "Taking a little longer" }
        guard let startedAt else {
            return "About " + Duration.seconds(duration).formatted(.units(allowed: [.minutes, .seconds], width: .abbreviated))
        }
        let remaining = Int((duration - date.timeIntervalSince(startedAt)).rounded(.up))
        guard remaining > 3 else { return "Almost done" }
        return String(format: "About %d:%02d left", remaining / 60, remaining % 60)
    }
}

/// The skin zones the scan maps, in the order it maps them.
enum SkinLabsMapZone: Int, CaseIterable, Sendable {
    case forehead, underEyes, nose, cheeks, chin

    var title: String {
        switch self {
        case .forehead: "Forehead"
        case .underEyes: "Under-eyes"
        case .nose: "Nose"
        case .cheeks: "Cheeks"
        case .chin: "Chin"
        }
    }

    var cendiLine: String {
        switch self {
        case .forehead: "Mapping your forehead."
        case .underEyes: "Now the skin under your eyes."
        case .nose: "Mapping your nose."
        case .cheeks: "Both cheeks next."
        case .chin: "And your chin."
        }
    }

    /// Vision regions that make up the zone; the first reliable ones win.
    var regions: [FaceSkinRegion] {
        switch self {
        case .forehead: [.forehead]
        case .underEyes: [.leftUnderEye, .rightUnderEye]
        case .nose: [.nose]
        case .cheeks: [.leftCheek, .rightCheek]
        case .chin: [.chin]
        }
    }

    /// Zone outline size as a share of the face width.
    var size: CGSize {
        switch self {
        case .forehead: CGSize(width: 0.62, height: 0.2)
        case .underEyes: CGSize(width: 0.24, height: 0.1)
        case .nose: CGSize(width: 0.18, height: 0.3)
        case .cheeks: CGSize(width: 0.26, height: 0.24)
        case .chin: CGSize(width: 0.32, height: 0.14)
        }
    }

    /// Zones that have a real Vision anchor in this photo.
    static func available(in anchors: [SkinFaceRegionAnchor]) -> [SkinLabsMapZone] {
        let found = Set(anchors.filter(\.isReliable).map(\.region))
        return allCases.filter { zone in zone.regions.contains { found.contains($0) } }
    }
}

/// What a paced scan has drawn so far. Nil on the map means it runs on its own clock.
struct SkinLabsMapScript: Equatable {
    var showsLandmarks = false
    /// Zones fully mapped, as an index into `SkinLabsMapZone.available(in:)`.
    var mappedZones = 0
    var activeZone: Int?
}

/// The photo with Vision's landmark outlines tracing in, then each skin zone
/// outlined and labelled one after another. Without a script (the long Premium
/// wait) the landmarks show at once and the zones cycle.
private struct SkinLabsRegionMapView: View {
    let image: UIImage?
    let anchors: [SkinFaceRegionAnchor]
    let landmarks: [[NormalizedFacePoint]]
    let script: SkinLabsMapScript?
    let isActive: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private static let secondsPerZone = 1.6

    private var zones: [SkinLabsMapZone] { SkinLabsMapZone.available(in: anchors) }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isActive || reduceMotion || scenePhase != .active)) { timeline in
            GeometryReader { geometry in
                content(time: timeline.date.timeIntervalSinceReferenceDate, size: geometry.size)
            }
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.4), lineWidth: 1.5)
        }
        .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.22), radius: 24, y: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(statusText(mapped: mappedCount(time: 0)))
    }

    private var showsLandmarks: Bool { script?.showsLandmarks ?? !landmarks.isEmpty }

    /// Zones done; on the free-running clock every zone counts as mapped once it has been visited.
    private func mappedCount(time: TimeInterval) -> Int {
        if let script { return min(script.mappedZones, zones.count) }
        return zones.count
    }

    private func activeZone(time: TimeInterval) -> Int? {
        if let script { return script.activeZone }
        guard !zones.isEmpty, isActive, !reduceMotion else { return nil }
        return Int(time / Self.secondsPerZone) % zones.count
    }

    private func statusText(mapped: Int) -> String {
        if image == nil || (anchors.isEmpty && landmarks.isEmpty) { return "Finding your face" }
        let zonesStarted = script.map { $0.mappedZones > 0 || $0.activeZone != nil } ?? true
        if !zones.isEmpty, zonesStarted {
            return "\(mapped) of \(zones.count) skin zones mapped"
        }
        return showsLandmarks ? "\(landmarks.reduce(0) { $0 + $1.count }) landmarks placed" : "Face found"
    }

    @ViewBuilder
    private func content(time: TimeInterval, size: CGSize) -> some View {
        let frame = imageFrame(in: size)
        let faceWidth = faceWidth(in: frame)
        let active = activeZone(time: time)
        let mapped = mappedCount(time: time)
        let pulse = (time.truncatingRemainder(dividingBy: Self.secondsPerZone)) / Self.secondsPerZone
        let sweep = reduceMotion || !isActive ? 0.5 : (sin(time.truncatingRemainder(dividingBy: 60) * 0.9) + 1) / 2

        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .clipped()
            } else {
                AIscendTheme.Colors.surfaceMuted
            }

            LinearGradient(
                colors: [Color.black.opacity(0.15), AIscendTheme.Colors.appBackground.opacity(0.55)],
                startPoint: .top,
                endPoint: .bottom
            )

            landmarkPath(in: frame)
                .trim(from: 0, to: showsLandmarks ? 1 : 0)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.75), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
                .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.8), radius: 3)
                .animation(reduceMotion || script == nil ? nil : .easeInOut(duration: 3.6), value: showsLandmarks)

            ForEach(Array(zones.enumerated()), id: \.element) { index, zone in
                let zoneActive = index == active
                let zoneMapped = index < mapped
                ForEach(zonePoints(zone, in: frame), id: \.x) { point in
                    zoneShape(zone, faceWidth: faceWidth, isActive: zoneActive, isMapped: zoneMapped, pulse: pulse)
                        .position(point)
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.78), value: active)
            .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.78), value: mapped)

            if let active, zones.indices.contains(active) {
                let zone = zones[active]
                let points = zonePoints(zone, in: frame)
                if let top = points.map(\.y).min() {
                    Text(zone.title)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(AIscendTheme.Colors.accentPrimary.opacity(0.9)))
                        .overlay(Capsule().stroke(Color.white.opacity(0.35), lineWidth: 1))
                        .position(
                            x: points.map(\.x).reduce(0, +) / CGFloat(points.count),
                            y: max(top - faceWidth * zone.size.height / 2 - 18, 16)
                        )
                        .id(zone)
                        .transition(.opacity.combined(with: .scale(scale: 0.85)))
                }
            }

            Rectangle()
                .fill(LinearGradient(colors: [.clear, AIscendTheme.Colors.accentGlow.opacity(0.85), .clear], startPoint: .leading, endPoint: .trailing))
                .frame(height: 2)
                .shadow(color: AIscendTheme.Colors.accentGlow, radius: 8)
                .position(x: size.width / 2, y: 26 + (size.height - 52) * sweep)
                .opacity(isActive && mapped < max(zones.count, 1) ? 1 : 0)

            VStack {
                Spacer()
                HStack {
                    Label(statusText(mapped: mapped), systemImage: "face.dashed")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.92))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Spacer()
                }
                .padding(.horizontal, AIscendTheme.Spacing.medium)
                .padding(.vertical, AIscendTheme.Spacing.small)
                .background(.ultraThinMaterial)
            }
        }
    }

    private func zoneShape(_ zone: SkinLabsMapZone, faceWidth: CGFloat, isActive: Bool, isMapped: Bool, pulse: Double) -> some View {
        let visible = isActive || isMapped
        let shape = Ellipse()
        return ZStack {
            shape.fill(AIscendTheme.Colors.accentGlow.opacity(isActive ? 0.22 : 0.13))
            shape.stroke(
                isActive ? Color.white.opacity(0.95) : AIscendTheme.Colors.accentGlow.opacity(0.8),
                style: StrokeStyle(lineWidth: isActive ? 2 : 1.2, dash: isMapped && !isActive ? [] : [4, 3])
            )
            if isActive && !reduceMotion {
                shape.stroke(AIscendTheme.Colors.accentGlow.opacity(0.7 * (1 - pulse)), lineWidth: 2)
                    .scaleEffect(1 + 0.25 * pulse)
            }
        }
        .frame(width: faceWidth * zone.size.width, height: faceWidth * zone.size.height)
        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(isActive ? 0.9 : 0.4), radius: isActive ? 8 : 3)
        .opacity(visible ? 1 : 0)
        .scaleEffect(visible ? 1 : 0.6)
    }

    /// Where the aspect-filled image actually sits in the container.
    private func imageFrame(in size: CGSize) -> CGRect {
        guard let image, image.size.width > 0, image.size.height > 0 else { return CGRect(origin: .zero, size: size) }
        let scale = max(size.width / image.size.width, size.height / image.size.height)
        let rendered = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        return CGRect(x: (size.width - rendered.width) / 2, y: (size.height - rendered.height) / 2, width: rendered.width, height: rendered.height)
    }

    private func point(_ x: Double, _ y: Double, in frame: CGRect) -> CGPoint {
        CGPoint(x: frame.minX + frame.width * x, y: frame.minY + frame.height * y)
    }

    /// Jaw width from the face contour, or a typical share of the crop.
    private func faceWidth(in frame: CGRect) -> CGFloat {
        let xs = (landmarks.first ?? []).map(\.x)
        guard let low = xs.min(), let high = xs.max(), high - low > 0.2 else { return frame.width * 0.6 }
        return frame.width * (high - low)
    }

    private func zonePoints(_ zone: SkinLabsMapZone, in frame: CGRect) -> [CGPoint] {
        let byRegion = Dictionary(anchors.filter(\.isReliable).map { ($0.region, $0) }, uniquingKeysWith: { $0.confidence >= $1.confidence ? $0 : $1 })
        let found = zone.regions.compactMap { byRegion[$0] }
        // Under-eyes may only come back as one combined point.
        let anchorsForZone = found.isEmpty && zone == .underEyes ? [byRegion[.underEyes]].compactMap { $0 } : found
        return anchorsForZone.map { point($0.normalizedX, $0.normalizedY, in: frame) }
    }

    private func landmarkPath(in frame: CGRect) -> Path {
        Path { path in
            for contour in landmarks {
                guard let first = contour.first else { continue }
                path.move(to: point(first.x, first.y, in: frame))
                for item in contour.dropFirst() { path.addLine(to: point(item.x, item.y, in: frame)) }
            }
        }
    }
}

// MARK: - Shared bits

struct SkinLabsCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .frame(width: 44, height: 44)
                .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close Skin Labs")
    }
}

/// On-device Vision mapping of a skin photo: the face crop and region anchors
/// the loader draws on. Independent of the remote skin model.
enum SkinLabsLocalFaceMapping {
    @MainActor
    static func map(_ data: Data) async throws -> (presentation: ProcessedFacePresentation, anchors: [SkinFaceRegionAnchor]) {
        let source = try await Task.detached(priority: .userInitiated) {
            try FacePresentationSourceLoader.decode(
                data: data,
                identifier: "skin-analysis-selection",
                maximumPixelDimension: FacePresentationOptions.skinLabs.maximumPixelDimension
            )
        }.value
        var options = FacePresentationOptions.skinLabs
        // The crop and landmarks are ready first; segmentation is optional and
        // must never hold up the map.
        options.enablesSegmentation = false
        let presentation = try await VisionFacePresentationProcessor.shared.process(
            image: source.image,
            orientation: source.orientation,
            options: options
        )
        try Task.checkCancellation()
        return (presentation, SkinLabsViewModel.anchors(from: presentation))
    }
}

#if DEBUG
/// `--skin-labs-preview`: the free Skin Labs flow on its own, with the app's
/// `tmp/skin-labs-sample.jpg` (if present) handed in like a face scan photo.
struct SkinLabsPreviewHarness: View {
    @State private var isReady = false

    var body: some View {
        Group {
            if isReady {
                SkinLabsFreeScanFlowView(onDismiss: {})
            } else {
                AIscendBackdrop()
            }
        }
        .preferredColorScheme(.dark)
        .task {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("skin-labs-sample.jpg")
            if let data = try? Data(contentsOf: url) {
                SkinLabsFaceScanHandoff.saveFrontPhoto(data)
                SkinLabsFaceScanHandoff.requestHandoff(frontRawValue: nil)
            }
            isReady = true
        }
    }
}
#endif
