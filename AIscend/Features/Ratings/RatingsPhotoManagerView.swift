import PhotosUI
import SwiftUI
import UIKit

struct RatingsPhotoManagerView: View {
    @Bindable var model: RatingsPhotoManagerViewModel
    @State private var showSourcePicker = false
    @State private var showCamera = false
    @State private var showLibrary = false
    @State private var showDailyPhotos = false
    @State private var showScanPhotos = false
    @State private var showReview = false
    @State private var libraryItem: PhotosPickerItem?

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    AIscendSectionHeader(
                        eyebrow: "Ratings photo",
                        title: "Your active portrait",
                        subtitle: "A clear, consistent photo helps community comparisons stay fair.",
                        prominence: .hero
                    )
                    currentPhotoCard
                    cooldownCard
                    validationCard
                    actionSection
                    improvementLink
                    policyExplanation
                    if let errorMessage = model.errorMessage {
                        errorCard(errorMessage)
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, AIscendTheme.Spacing.xLarge)
            }
            .refreshable { await model.load() }

            if model.isLoadingProfile && model.profile == nil {
                loadingOverlay
            }
        }
        .navigationTitle("Ratings Photo")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.load() }
        .confirmationDialog(
            "Choose a new Ratings photo",
            isPresented: $showSourcePicker,
            titleVisibility: .visible
        ) {
            Button(RatingsPhotoSource.camera.title) { openCamera() }
            Button(RatingsPhotoSource.library.title) { showLibrary = true }
            Button(RatingsPhotoSource.dailyPhoto.title) { showDailyPhotos = true }
            Button(RatingsPhotoSource.scanPhoto.title) { showScanPhotos = true }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every source receives the same on-device quality checks before activation.")
        }
        .photosPicker(isPresented: $showLibrary, selection: $libraryItem, matching: .images)
        .onChange(of: libraryItem) { _, item in
            guard let item else { return }
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                model.select(data: data, source: .library)
                showReview = model.preparedImage != nil
                libraryItem = nil
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            AIscendEditedCameraPicker(
                preferredCameraDevice: .front,
                guide: nil,
                onImagePicked: { image in
                    showCamera = false
                    model.select(image: image, source: .camera)
                    showReview = model.preparedImage != nil
                },
                onCancel: { showCamera = false }
            )
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showDailyPhotos) {
            RatingsExistingPhotoPickerView(
                title: "Choose Daily Photo",
                emptyTitle: "No daily photos yet",
                emptyDetail: "Capture a daily photo first, then it will appear here.",
                choices: model.dailyPhotoChoices
            ) { choice in
                showDailyPhotos = false
                Task {
                    if await model.select(choice: choice, source: .dailyPhoto) {
                        showReview = true
                    }
                }
            }
        }
        .sheet(isPresented: $showScanPhotos) {
            RatingsExistingPhotoPickerView(
                title: "Choose Scan Photo",
                emptyTitle: "No scan photo found",
                emptyDetail: "Complete a face scan first, then its front image will appear here.",
                choices: model.scanPhotoChoices
            ) { choice in
                showScanPhotos = false
                Task {
                    if await model.select(choice: choice, source: .scanPhoto) {
                        showReview = true
                    }
                }
            }
        }
        .sheet(isPresented: $showReview, onDismiss: {
            if !model.activationCompleted {
                model.clearPendingPhoto()
            }
        }) {
            NavigationStack {
                RatingsPhotoReviewView(model: model)
            }
            .presentationDetents([.large])
            .interactiveDismissDisabled(model.isActivating)
        }
        .accessibilityIdentifier("ratings-photo-manager-root")
    }

    @ViewBuilder
    private var currentPhotoCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack {
                Label("Current active photo", systemImage: "person.crop.rectangle.fill")
                    .aiscendTextStyle(.cardTitle)
                Spacer()
                if model.profile?.eligibleForRatings == true {
                    AIscendBadge(title: "Eligible", symbol: "checkmark.seal.fill", style: .accent)
                }
            }

            if let url = model.profile?.activePhotoURL {
                AsyncImage(url: url, transaction: Transaction(animation: .easeInOut(duration: 0.2))) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    case .failure:
                        photoPlaceholder(
                            symbol: "photo.badge.exclamationmark",
                            text: "Preview unavailable"
                        )
                    default:
                        ZStack {
                            AIscendTheme.Colors.surfaceMuted
                            SwiftUI.ProgressView().tint(AIscendTheme.Colors.accentGlow)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .aspectRatio(3 / 4, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
                .accessibilityLabel("Current active Ratings photo")
            } else {
                photoPlaceholder(
                    symbol: "person.crop.rectangle.badge.plus",
                    text: "No active Ratings photo"
                )
                .frame(maxWidth: .infinity)
                .aspectRatio(3 / 4, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
            }

            HStack {
                Text("Uploaded").aiscendTextStyle(.secondaryBody)
                Spacer()
                Text(model.profile?.photoUpdatedAt?.formatted(date: .abbreviated, time: .shortened) ?? "Not yet")
                    .aiscendTextStyle(.body)
                    .multilineTextAlignment(.trailing)
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.hero)
    }

    @ViewBuilder
    private var cooldownCard: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let remaining = model.profile?.remainingCooldown(at: context.date) ?? 0
            let isCoolingDown = remaining > 0
            AIscendPreferenceCard(
                title: isCoolingDown ? "Weekly change lock" : "Photo change available",
                subtitle: isCoolingDown
                    ? remainingText(remaining)
                    : "You can activate a new photo now.",
                symbol: isCoolingDown ? "calendar.badge.clock" : "calendar.badge.checkmark",
                accent: isCoolingDown ? .dawn : .mint
            ) {
                HStack(alignment: .top) {
                    Text("Next change")
                        .aiscendTextStyle(.secondaryBody)
                    Spacer()
                    Text(
                        model.profile?.nextPhotoChangeAt?.formatted(
                            date: .complete,
                            time: .standard
                        ) ?? "Available now"
                    )
                    .aiscendTextStyle(.body)
                    .multilineTextAlignment(.trailing)
                }
                if isCoolingDown {
                    Text("Remaining: \(remainingText(remaining))")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                        .monospacedDigit()
                }
            }
        }
    }

    private var validationCard: some View {
        let status = model.currentValidationStatus
        return AIscendLabStatusCard(
            title: "Photo validation",
            detail: validationDetail(status),
            symbol: validationSymbol(status),
            accent: status == .valid ? .mint : status == .rejected ? .dawn : .sky,
            isLoading: status == .checking
        )
    }

    private var actionSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Button {
                showSourcePicker = true
            } label: {
                AIscendButtonLabel(
                    title: "Choose a new photo",
                    leadingSymbol: "camera.fill",
                    trailingSymbol: "arrow.right"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .disabled(!model.canChoosePhoto)
            .opacity(model.canChoosePhoto ? 1 : 0.45)
            .accessibilityHint(
                model.canChoosePhoto
                    ? "Shows camera, library, daily photo, and scan photo sources."
                    : "Disabled until the seven-day photo cooldown expires."
            )

            if !model.canChoosePhoto, let profile = model.profile, !profile.canChangePhoto() {
                Label(
                    "Disabled until \(profile.nextPhotoChangeAt?.formatted(date: .abbreviated, time: .shortened) ?? "the cooldown ends")",
                    systemImage: "lock.fill"
                )
                .aiscendTextStyle(.caption)
            }
        }
    }

    private var improvementLink: some View {
        NavigationLink {
            RatingsPhotoImprovementView(
                image: nil,
                result: model.profile?.validationResult,
                items: model.improvementItems(for: model.profile?.validationResult)
            )
        } label: {
            HStack(spacing: 14) {
                AIscendIconOrb(symbol: "wand.and.rays.inverse", accent: .sky, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Photo Improvement").aiscendTextStyle(.cardTitle)
                    Text("Get local capture feedback without changing your photo.")
                        .aiscendTextStyle(.secondaryBody)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
            .padding(AIscendTheme.Spacing.large)
            .aiscendPanel(.standard)
        }
        .buttonStyle(.plain)
    }

    private var policyExplanation: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("One replacement every seven days", systemImage: "info.circle.fill")
                .aiscendTextStyle(.cardTitle)
            Text(
                "Once activated, a Ratings photo cannot be replaced for seven full days. "
                + "AIscend checks the latest Firestore profile before activation, so changing "
                + "your device clock cannot shorten the cooldown. Previous photo records remain "
                + "inactive in your history."
            )
            .aiscendTextStyle(.secondaryBody)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.muted)
    }

    private var loadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.3).ignoresSafeArea()
            VStack(spacing: 14) {
                SwiftUI.ProgressView().tint(AIscendTheme.Colors.accentGlow)
                Text("Checking your Ratings profile")
                    .aiscendTextStyle(.cardTitle)
                Text("Reading the latest cooldown from Firestore.")
                    .aiscendTextStyle(.caption)
            }
            .padding(AIscendTheme.Spacing.xLarge)
            .aiscendPanel(.hero)
            .padding(AIscendTheme.Spacing.screenInset)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Loading Ratings profile")
    }

    private func errorCard(_ message: String) -> some View {
        AIscendLabStatusCard(
            title: "Couldn’t complete that",
            detail: message,
            symbol: "exclamationmark.triangle.fill",
            accent: .dawn,
            actionTitle: model.canRetryLastAction ? "Try again" : nil,
            action: model.canRetryLastAction ? { model.retryLastAction() } : nil
        )
    }

    @ViewBuilder
    private func photoPlaceholder(symbol: String, text: String) -> some View {
        ZStack {
            LinearGradient(
                colors: [
                    AIscendTheme.Colors.surfaceMuted,
                    AIscendTheme.Colors.surfaceGlass
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            VStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 42, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text(text).aiscendTextStyle(.secondaryBody)
            }
        }
    }

    private func validationDetail(_ status: RatingsPhotoValidationStatus) -> String {
        switch status {
        case .notChecked:
            model.profile?.activePhotoId == nil
                ? "Choose a photo to run on-device Vision and Core Image checks."
                : "No saved local validation result is available for this photo."
        case .checking:
            "Checking face count, landmarks, lighting, blur, angle, framing, and resolution."
        case .valid:
            "The active photo passed local face and image-quality checks."
        case .rejected:
            "The active profile records a failed validation status. Choose a new eligible photo when available."
        }
    }

    private func validationSymbol(_ status: RatingsPhotoValidationStatus) -> String {
        switch status {
        case .notChecked: "questionmark.circle.fill"
        case .checking: "viewfinder.circle.fill"
        case .valid: "checkmark.shield.fill"
        case .rejected: "xmark.octagon.fill"
        }
    }

    private func remainingText(_ interval: TimeInterval) -> String {
        let totalHours = max(0, Int(ceil(interval / 3_600)))
        let days = totalHours / 24
        let hours = totalHours % 24
        if days == 0 { return "\(hours) \(hours == 1 ? "hour" : "hours")" }
        return "\(days) \(days == 1 ? "day" : "days"), \(hours) \(hours == 1 ? "hour" : "hours")"
    }

    private func openCamera() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            model.errorMessage = "The camera is unavailable on this device. Choose another photo source."
            model.canRetryLastAction = false
            return
        }
        showCamera = true
    }
}

private struct RatingsPhotoReviewView: View {
    @Bindable var model: RatingsPhotoManagerViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    AIscendSectionHeader(
                        eyebrow: "Local review",
                        title: "Check before activation",
                        subtitle: "Your image stays unchanged. Local validation only decides whether it can continue.",
                        prominence: .hero
                    )
                    preview
                    validation
                    improvement
                    activation
                    if let errorMessage = model.errorMessage {
                        AIscendLabStatusCard(
                            title: "Activation stopped",
                            detail: errorMessage,
                            symbol: "exclamationmark.triangle.fill",
                            accent: .dawn,
                            actionTitle: model.canRetryLastAction ? "Try again" : nil,
                            action: model.canRetryLastAction ? { model.retryLastAction() } : nil
                        )
                    }
                }
                .padding(AIscendTheme.Spacing.screenInset)
            }
        }
        .navigationTitle("Photo Review")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
                    .disabled(model.isActivating)
            }
        }
        .onChange(of: model.activationCompleted) { _, complete in
            if complete { dismiss() }
        }
    }

    @ViewBuilder
    private var preview: some View {
        if let image = model.preparedImage?.image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .aspectRatio(3 / 4, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                        .stroke(AIscendTheme.Colors.borderStrong, lineWidth: 1)
                }
                .accessibilityLabel("Selected Ratings photo")
        }
    }

    @ViewBuilder
    private var validation: some View {
        if model.isValidating {
            AIscendLabStatusCard(
                title: "Validating on device",
                detail: "Apple Vision and Core Image are checking this photo.",
                symbol: "viewfinder.circle.fill",
                accent: .sky,
                isLoading: true
            )
        } else if let result = model.validationResult {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Image(systemName: result.isValid ? "checkmark.shield.fill" : "xmark.octagon.fill")
                        .foregroundStyle(
                            result.isValid
                                ? AIscendTheme.Colors.accentMint
                                : AIscendTheme.Colors.error
                        )
                    Text(result.isValid ? "Validation passed" : "Choose a different photo")
                        .aiscendTextStyle(.cardTitle)
                    Spacer()
                    Text(result.qualityScore, format: .percent.precision(.fractionLength(0)))
                        .aiscendTextStyle(.metricCompact)
                }

                if result.isValid {
                    Text("Exactly one face was detected with acceptable framing, light, sharpness, angle, and resolution.")
                        .aiscendTextStyle(.secondaryBody)
                } else {
                    ForEach(result.rejectionReasons) { reason in
                        VStack(alignment: .leading, spacing: 3) {
                            Label(reason.title, systemImage: "exclamationmark.circle.fill")
                                .aiscendTextStyle(.body, color: AIscendTheme.Colors.error)
                            Text(reason.guidance)
                                .aiscendTextStyle(.caption)
                                .padding(.leading, 28)
                        }
                    }
                }

                measurements(result.measurements)
            }
            .padding(AIscendTheme.Spacing.large)
            .aiscendPanel(result.isValid ? .hero : .standard)
        }
    }

    private func measurements(_ value: RatingsPhotoQualityMeasurements) -> some View {
        VStack(spacing: 8) {
            measurementRow("Blur score", value.blurScore.formatted(.number.precision(.fractionLength(2))))
            measurementRow("Brightness", value.brightnessScore.formatted(.number.precision(.fractionLength(2))))
            measurementRow("Face area", value.faceAreaRatio.formatted(.percent.precision(.fractionLength(0))))
            measurementRow("Yaw", angle(value.yaw))
            measurementRow("Roll", angle(value.roll))
            measurementRow("Pitch", value.pitch.map(angle) ?? "Unavailable")
            measurementRow("Resolution", "\(value.imageWidth) × \(value.imageHeight)")
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.7))
        )
    }

    private var improvement: some View {
        NavigationLink {
            RatingsPhotoImprovementView(
                image: model.preparedImage?.image,
                result: model.validationResult,
                items: model.improvementItems(for: model.validationResult)
            )
        } label: {
            HStack {
                Label("Open Photo Improvement", systemImage: "slider.horizontal.3")
                Spacer()
                Image(systemName: "chevron.right")
            }
        }
        .buttonStyle(AIscendButtonStyle(variant: .secondary))
    }

    @ViewBuilder
    private var activation: some View {
        if model.isActivating {
            VStack(spacing: 14) {
                SwiftUI.ProgressView(value: model.activationProgress)
                    .tint(AIscendTheme.Colors.accentGlow)
                Text("Uploading and activating")
                    .aiscendTextStyle(.cardTitle)
                Text(model.activationProgress, format: .percent.precision(.fractionLength(0)))
                    .aiscendTextStyle(.metricCompact)
                    .monospacedDigit()
                Text("Keep AIscend open. The final cooldown check and photo switch happen in a Firestore transaction.")
                    .aiscendTextStyle(.caption)
                    .multilineTextAlignment(.center)
            }
            .padding(AIscendTheme.Spacing.large)
            .frame(maxWidth: .infinity)
            .aiscendPanel(.hero)
        } else {
            Button {
                Task { await model.activate() }
            } label: {
                AIscendButtonLabel(
                    title: "Activate Ratings photo",
                    leadingSymbol: "checkmark.seal.fill"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .disabled(!model.canActivate)
            .opacity(model.canActivate ? 1 : 0.45)

            Text(
                model.validationResult?.isValid == true
                    ? "Activation starts a new seven-day replacement cooldown."
                    : "Resolve every validation issue before activation."
            )
            .aiscendTextStyle(.caption)
        }
    }

    private func measurementRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).aiscendTextStyle(.caption)
            Spacer()
            Text(value).aiscendTextStyle(.body).monospacedDigit()
        }
    }

    private func angle(_ radians: Double) -> String {
        Measurement(value: radians * 180 / .pi, unit: UnitAngle.degrees)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided))
    }
}

struct RatingsPhotoImprovementView: View {
    let image: UIImage?
    let result: RatingsPhotoValidationResult?
    let items: [RatingsPhotoImprovementItem]

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    AIscendSectionHeader(
                        eyebrow: "Local coaching",
                        title: "Photo Improvement",
                        subtitle: "Capture feedback only—your image is never retouched or activated from this screen.",
                        prominence: .hero
                    )
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: .infinity)
                            .aspectRatio(4 / 3, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large))
                    }
                    ForEach(items) { item in
                        improvementCard(item)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Guidance does not bypass cooldown", systemImage: "lock.shield.fill")
                            .aiscendTextStyle(.cardTitle)
                        Text(
                            "This screen does not alter, enhance, upload, or activate an image. "
                            + "A replacement still requires a valid photo and an expired seven-day cooldown."
                        )
                        .aiscendTextStyle(.secondaryBody)
                    }
                    .padding(AIscendTheme.Spacing.large)
                    .aiscendPanel(.muted)
                }
                .padding(AIscendTheme.Spacing.screenInset)
            }
        }
        .navigationTitle("Photo Improvement")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func improvementCard(_ item: RatingsPhotoImprovementItem) -> some View {
        let accent: RoutineAccent = switch item.tone {
        case .good: .mint
        case .improve: .dawn
        case .guidance: .sky
        }
        return AIscendPreferenceCard(
            title: item.title,
            subtitle: item.detail,
            symbol: item.symbol,
            accent: accent
        ) {
            EmptyView()
        }
    }
}

private struct RatingsExistingPhotoPickerView: View {
    let title: String
    let emptyTitle: String
    let emptyDetail: String
    let choices: [RatingsExistingPhotoChoice]
    let onSelect: (RatingsExistingPhotoChoice) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                AIscendBackdrop()
                if choices.isEmpty {
                    RatingsEmptyState(
                        title: emptyTitle,
                        detail: emptyDetail,
                        symbol: "photo.on.rectangle.angled"
                    )
                    .padding(AIscendTheme.Spacing.screenInset)
                } else {
                    ScrollView {
                        LazyVStack(spacing: AIscendTheme.Spacing.medium) {
                            ForEach(choices, id: \.id) { choice in
                                Button { onSelect(choice) } label: {
                                    HStack(spacing: 14) {
                                        RatingsExistingPhotoThumbnail(choice: choice)
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(choice.title).aiscendTextStyle(.cardTitle)
                                            Text(choice.subtitle).aiscendTextStyle(.caption)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                                    }
                                    .padding(12)
                                    .aiscendPanel(.standard)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(AIscendTheme.Spacing.screenInset)
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct RatingsExistingPhotoThumbnail: View {
    let choice: RatingsExistingPhotoChoice

    var body: some View {
        Group {
            if let localURL = choice.localURL,
               let data = try? Data(contentsOf: localURL),
               let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else if let remoteURL = choice.remoteURL {
                AsyncImage(url: remoteURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: 72, height: 88)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityHidden(true)
    }

    private var placeholder: some View {
        ZStack {
            AIscendTheme.Colors.surfaceMuted
            Image(systemName: "person.crop.rectangle")
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
        }
    }
}
