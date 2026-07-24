import PhotosUI
import SwiftUI

struct RatingsUploadFlowView: View {
    @Bindable var model: RatingsUploadViewModel
    @State private var pickerItem: PhotosPickerItem?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    AIscendSectionHeader(eyebrow: stageEyebrow, title: stageTitle, subtitle: stageSubtitle, prominence: .hero)
                    stageContent
                }.padding(AIscendTheme.Spacing.screenInset)
            }
        }
        .navigationTitle("New submission")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: pickerItem) { _, item in
            guard let item else { model.imagePickerCancelled(); return }
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                model.selectImage(data: data)
            }
        }
        .onDisappear { model.cancel() }
        .accessibilityIdentifier("ratings-upload-root")
    }

    @ViewBuilder private var stageContent: some View {
        switch model.stage {
        case .introduction, .selecting:
            guidance
            PhotosPicker(selection: $pickerItem, matching: .images) {
                AIscendButtonLabel(title: "Choose a photo", leadingSymbol: "photo.on.rectangle", trailingSymbol: "arrow.right")
            }.buttonStyle(AIscendButtonStyle(variant: .primary)).accessibilityIdentifier("ratings-photo-picker")
        case .preview:
            imagePreview
            VStack(spacing: 12) {
                Button { model.stage = .crop } label: { AIscendButtonLabel(title: "Crop photo", leadingSymbol: "crop", trailingSymbol: "arrow.right") }.buttonStyle(AIscendButtonStyle(variant: .primary))
                PhotosPicker(selection: $pickerItem, matching: .images) { AIscendButtonLabel(title: "Choose another", leadingSymbol: "arrow.triangle.2.circlepath") }.buttonStyle(AIscendButtonStyle(variant: .secondary))
            }
        case .crop:
            if let image = model.preparedImage?.image {
                RatingsCropEditor(image: image, zoom: $model.cropZoom, offset: $model.cropOffset)
                Text("Move and zoom the photo inside the fixed portrait crop. Facial geometry and appearance are never modified.").aiscendTextStyle(.secondaryBody)
                Button { model.applyCrop() } label: { AIscendButtonLabel(title: "Use this crop", leadingSymbol: "checkmark", trailingSymbol: "arrow.right") }.buttonStyle(AIscendButtonStyle(variant: .primary))
            }
        case .consent:
            imagePreview
            VStack(spacing: 0) {
                RatingsConsentToggle(text: "I am at least 18 years old.", isOn: $model.acknowledgements.isAdult)
                RatingsConsentToggle(text: "I will upload only a photo of myself.", isOn: $model.acknowledgements.ownsPhoto)
                RatingsConsentToggle(text: "I understand that community ratings are subjective and may fluctuate.", isOn: $model.acknowledgements.understandsSubjectivity)
                RatingsConsentToggle(text: "I consent to my approved image being shown to eligible AIscend users for comparisons.", isOn: $model.acknowledgements.consentsToDisplay)
            }.padding(.horizontal, 18).aiscendPanel(.standard)
            Picker("Visibility", selection: $model.visibility) {
                ForEach(RatingsVisibilityMode.allCases) { value in Text(value.title).tag(value) }
            }.pickerStyle(.navigationLink).tint(AIscendTheme.Colors.accentGlow)
            Text(model.visibility.detail).aiscendTextStyle(.caption)
            Button { model.upload() } label: { AIscendButtonLabel(title: "Consent and upload", leadingSymbol: "arrow.up.circle.fill") }.buttonStyle(AIscendButtonStyle(variant: .primary)).disabled(!model.acknowledgements.isComplete).opacity(model.acknowledgements.isComplete ? 1 : 0.45)
        case .preparing:
            uploadStatus(title: "Preparing photo", detail: "Creating your secure upload session.", progress: nil)
        case .uploading(let progress):
            uploadStatus(title: "Uploading securely", detail: "Keep AIscend open until the upload finishes.", progress: progress)
        case .processing:
            uploadStatus(title: "Checking your photo", detail: "Checking that the photo meets the Ratings guidelines.", progress: nil)
        case .pendingModeration, .manualReview:
            resultCard(symbol: "person.badge.clock.fill", title: "Pending review", detail: "A safety review is needed before this photo can enter the Ratings pool.", accent: .dawn)
            Button("Return to Ratings") { dismiss() }.buttonStyle(AIscendButtonStyle(variant: .primary))
        case .approved:
            resultCard(symbol: "checkmark.seal.fill", title: "Photo approved", detail: "Your new submission is active and starts with a provisional rating.", accent: .mint)
            Button("View Ratings") { dismiss() }.buttonStyle(AIscendButtonStyle(variant: .primary))
        case .rejected(let message):
            resultCard(symbol: "xmark.octagon.fill", title: "Photo not approved", detail: message, accent: .dawn)
            PhotosPicker(selection: $pickerItem, matching: .images) { AIscendButtonLabel(title: "Choose another photo", leadingSymbol: "photo.badge.plus") }.buttonStyle(AIscendButtonStyle(variant: .primary))
        case .failed(let message):
            RatingsEmptyState(title: "Couldn’t continue", detail: message, symbol: "exclamationmark.triangle.fill") { model.retry() }
            PhotosPicker(selection: $pickerItem, matching: .images) { AIscendButtonLabel(title: "Choose another photo", leadingSymbol: "photo") }.buttonStyle(AIscendButtonStyle(variant: .secondary))
        }
    }

    private var guidance: some View {
        VStack(alignment: .leading, spacing: 12) {
            RatingsUploadGuideline(symbol: "person.fill", text: "One adult person—you—and a clearly visible face")
            RatingsUploadGuideline(symbol: "sun.max.fill", text: "Natural expression, adequate lighting and minimal obstruction")
            RatingsUploadGuideline(symbol: "camera.filters", text: "No heavy filters, screenshots or group photos")
            Text("Local checks cover file format, dimensions, size and decoding only. The server makes the final eligibility and moderation decision.").aiscendTextStyle(.caption)
        }.padding(AIscendTheme.Spacing.large).aiscendPanel(.muted)
    }

    @ViewBuilder private var imagePreview: some View {
        if let image = model.preparedImage?.image {
            Image(uiImage: image).resizable().scaledToFill().frame(maxWidth: .infinity).aspectRatio(3/4, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large)).overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large).stroke(AIscendTheme.Colors.borderStrong))
                .accessibilityLabel("Your selected Ratings photo")
        }
    }

    private func uploadStatus(title: String, detail: String, progress: Double?) -> some View {
        VStack(spacing: 18) {
            SwiftUI.ProgressView(value: progress).tint(AIscendTheme.Colors.accentGlow).scaleEffect(x: 1, y: 1.6)
            Text(title).aiscendTextStyle(.cardTitle)
            Text(detail).aiscendTextStyle(.body).multilineTextAlignment(.center)
            if let progress { Text(progress, format: .percent.precision(.fractionLength(0))).aiscendTextStyle(.metricCompact).monospacedDigit() }
        }.padding(AIscendTheme.Spacing.xLarge).frame(maxWidth: .infinity).aiscendPanel(.hero)
    }

    private func resultCard(symbol: String, title: String, detail: String, accent: RoutineAccent) -> some View {
        AIscendLabStatusCard(title: title, detail: detail, symbol: symbol, accent: accent)
    }

    private var stageEyebrow: String {
        switch model.stage {
        case .introduction, .selecting: "1 · Introduction"
        case .preview: "2 · Preview"
        case .crop: "3 · Crop"
        case .consent: "4 · Consent"
        case .preparing, .uploading: "5 · Upload"
        default: "6 · Review"
        }
    }
    private var stageTitle: String {
        switch model.stage {
        case .introduction, .selecting: "Enter the Ratings pool"
        case .preview: "Check your photo"
        case .crop: "Set the portrait crop"
        case .consent: "Confirm before upload"
        case .preparing, .uploading: "Secure upload"
        case .processing: "Processing"
        default: "Submission result"
        }
    }
    private var stageSubtitle: String {
        switch model.stage {
        case .introduction, .selecting: "A new photo creates a new provisional submission."
        case .crop: "Crop only—AIscend does not beautify or reshape you."
        case .consent: "Your consent is recorded with the current server-compatible version."
        default: "The server remains authoritative for approval and moderation."
        }
    }
}

private struct RatingsCropEditor: View {
    let image: UIImage
    @Binding var zoom: CGFloat
    @Binding var offset: CGSize
    @State private var baseZoom: CGFloat = 1
    @State private var dragStart: CGSize = .zero

    var body: some View {
        GeometryReader { proxy in
            Image(uiImage: image)
                .resizable().scaledToFill()
                .frame(width: proxy.size.width, height: proxy.size.height)
                .scaleEffect(zoom)
                .offset(x: offset.width * proxy.size.width * 0.2, y: offset.height * proxy.size.height * 0.2)
                .clipped()
                .overlay { RoundedRectangle(cornerRadius: 24).stroke(AIscendTheme.Colors.accentGlow, lineWidth: 2) }
                .contentShape(Rectangle())
                .gesture(DragGesture().onChanged { value in
                    offset = CGSize(width: min(max(-1, dragStart.width + value.translation.width / proxy.size.width), 1), height: min(max(-1, dragStart.height + value.translation.height / proxy.size.height), 1))
                }.onEnded { _ in dragStart = offset })
                .simultaneousGesture(MagnifyGesture().onChanged { value in zoom = min(max(1, baseZoom * value.magnification), 4) }.onEnded { _ in baseZoom = zoom })
        }.aspectRatio(3/4, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 24)).accessibilityLabel("Portrait crop preview").accessibilityHint("Drag to reposition. Pinch to zoom.")
    }
}

private struct RatingsConsentToggle: View {
    let text: String; @Binding var isOn: Bool
    var body: some View { Toggle(isOn: $isOn) { Text(text).aiscendTextStyle(.body).fixedSize(horizontal: false, vertical: true) }.tint(AIscendTheme.Colors.accentPrimary).padding(.vertical, 14) }
}

private struct RatingsUploadGuideline: View {
    let symbol: String; let text: String
    var body: some View { Label { Text(text).aiscendTextStyle(.body) } icon: { Image(systemName: symbol).foregroundStyle(AIscendTheme.Colors.accentGlow) }.accessibilityElement(children: .combine) }
}
