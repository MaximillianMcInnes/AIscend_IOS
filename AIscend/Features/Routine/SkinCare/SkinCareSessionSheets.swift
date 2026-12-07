//
//  SkinCareSessionSheets.swift
//  AIscend
//
//  What sits behind the focus screen: the user's product for a step (name + an optional
//  photo), the full step list, and the "Why · Guide" sheet that holds the reasons,
//  sources, layer order and the general-routine nudge so the step itself stays clear.
//  Product photos are kept on this iPhone only (not backed up), downsized JPEGs.
//

import PhotosUI
import SwiftUI
import UIKit

// MARK: - Product photos

enum SkinCareProductPhotoStore {
    static let maxPixel: CGFloat = 600

    static func url(stepID: String, namespace: String) -> URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let safe = { (text: String) in String(text.map { $0.isLetter || $0.isNumber || $0 == "-" ? $0 : "_" }) }
        return base
            .appendingPathComponent("SkinCareProductPhotos", isDirectory: true)
            .appendingPathComponent(safe(namespace), isDirectory: true)
            .appendingPathComponent("\(safe(stepID)).jpg")
    }

    static func load(stepID: String, namespace: String) -> UIImage? {
        guard let url = url(stepID: stepID, namespace: namespace), let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    static func loadAll(stepIDs: [String], namespace: String) -> [String: UIImage] {
        var images: [String: UIImage] = [:]
        for id in stepIDs { images[id] = load(stepID: id, namespace: namespace) }
        return images
    }

    @discardableResult
    static func save(_ image: UIImage, stepID: String, namespace: String) -> UIImage? {
        guard let url = url(stepID: stepID, namespace: namespace) else { return nil }
        let small = downsized(image)
        guard let data = small.jpegData(compressionQuality: 0.8) else { return nil }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard (try? data.write(to: url, options: [.atomic, .completeFileProtection])) != nil else { return nil }
        return small
    }

    static func remove(stepID: String, namespace: String) {
        guard let url = url(stepID: stepID, namespace: namespace) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    static func downsized(_ image: UIImage) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        guard longest > maxPixel else { return image }
        let scale = maxPixel / longest
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    }
}

/// A product photo, or a soft bottle glyph when there isn't one.
struct SkinCareProductThumb: View {
    let image: UIImage?
    var size: CGFloat = 40
    var tint: Color = AIscendTheme.Colors.accentGlow

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "flask.fill")
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(tint.opacity(0.14))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
        .accessibilityHidden(true)
    }
}

/// The product chip on the focus screen: the user's bottle for this step, or a prompt to add it.
struct SkinCareProductChip: View {
    let name: String?
    let image: UIImage?
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if name != nil || image != nil {
                    SkinCareProductThumb(image: image, size: 38, tint: tint)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("YOUR PRODUCT")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .tracking(1.1)
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                        Text(name ?? "Your product")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "pencil")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                } else {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(tint)
                    Text("Add the product you use")
                        .font(.system(size: 14.5, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 52)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
        }
        .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.98, pressedOpacity: 0.9))
        .accessibilityLabel(name.map { "Your product: \($0). Edit" } ?? "Add the product you use for this step")
        .accessibilityIdentifier("skin-session-product")
    }
}

// MARK: - Product editor

struct SkinCareProductEditorSheet: View {
    let stepTitle: String
    let initialName: String
    let initialImage: UIImage?
    let tint: Color
    /// Name (nil clears it) and photo (nil clears it).
    let onSave: (String?, UIImage?) -> Void
    let onCancel: () -> Void

    @State private var name = ""
    @State private var image: UIImage?
    @State private var pick: PhotosPickerItem?
    @FocusState private var nameFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    Text("The bottle you reach for at \(stepTitle.lowercased()). It shows on this step and in your step list.")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    TextField("e.g. CeraVe Hydrating Cleanser", text: $name)
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .textInputAutocapitalization(.words)
                        .focused($nameFocused)
                        .submitLabel(.done)
                        .padding(14)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .onChange(of: name) { _, value in
                            if value.count > SkinCareSessionStore.maxProductName {
                                name = String(value.prefix(SkinCareSessionStore.maxProductName))
                            }
                        }
                        .accessibilityIdentifier("skin-product-name")

                    HStack(spacing: AIscendTheme.Spacing.medium) {
                        SkinCareProductThumb(image: image, size: 84, tint: tint)
                        VStack(alignment: .leading, spacing: 8) {
                            PhotosPicker(selection: $pick, matching: .images) {
                                Label(image == nil ? "Add a photo" : "Change photo", systemImage: "photo")
                                    .font(.system(size: 15, weight: .bold, design: .rounded))
                                    .foregroundStyle(tint)
                            }
                            if image != nil {
                                Button(role: .destructive) { image = nil } label: {
                                    Label("Remove photo", systemImage: "trash")
                                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                                }
                            }
                            Text("Photos stay on this iPhone.")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                        }
                    }
                }
                .padding(AIscendTheme.Spacing.large)
            }
            .background(AIscendBackdrop().ignoresSafeArea())
            .navigationTitle("Your product")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(SkinCareSessionStore.cleanProductName(name), image) }
                        .fontWeight(.bold)
                        .accessibilityIdentifier("skin-product-save")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
        .onAppear {
            name = initialName
            image = initialImage
        }
        .onChange(of: pick) { _, item in
            guard let item else { return }
            Task { @MainActor in
                if let data = try? await item.loadTransferable(type: Data.self), let picked = UIImage(data: data) {
                    image = SkinCareProductPhotoStore.downsized(picked)
                }
                pick = nil
            }
        }
    }
}

// MARK: - Step list

struct SkinCareStepsSheet: View {
    let period: SkinCareSessionPeriod
    let steps: [SkinCareSessionStep]
    let currentID: String?
    let productNames: [String: String]
    let productImages: [String: UIImage]
    let onToggle: (SkinCareSessionStep) -> Void
    let onEditProduct: (SkinCareSessionStep) -> Void
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                        SkinCareStepListRow(
                            index: index + 1,
                            step: step,
                            isCurrent: step.id == currentID,
                            productName: productNames[step.id],
                            productImage: productImages[step.id],
                            tint: period.tint,
                            onToggle: { onToggle(step) },
                            onEditProduct: { onEditProduct(step) }
                        )
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, AIscendTheme.Spacing.medium)
            }
            .background(AIscendBackdrop().ignoresSafeArea())
            .navigationTitle("Your \(period.shortTitle.lowercased()) steps")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done", action: onClose).fontWeight(.bold) }
            }
        }
        .presentationDetents([.large])
        .preferredColorScheme(.dark)
    }
}

/// How long a step takes, for the list: "1:20" for timed steps, "Your pace" otherwise.
enum SkinCareStepDuration {
    static func label(for step: SkinCareSessionStep) -> String {
        let plan = step.guide?.timer ?? SkinCareStepTimerPlan.plan(for: step.title)
        let seconds = plan.totalSeconds
        guard seconds > 0 else { return "Your pace" }
        let clock = seconds < 60 ? "\(seconds) sec" : (seconds % 60 == 0 ? "\(seconds / 60) min" : String(format: "%d:%02d", seconds / 60, seconds % 60))
        return plan.phases.contains { !$0.isTimed } ? "\(clock) + your pace" : clock
    }
}

private struct SkinCareStepListRow: View {
    let index: Int
    let step: SkinCareSessionStep
    let isCurrent: Bool
    let productName: String?
    let productImage: UIImage?
    let tint: Color
    let onToggle: () -> Void
    let onEditProduct: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                Button(action: onToggle) {
                    ZStack {
                        if step.isComplete {
                            Circle().fill(Color.white)
                            Image(systemName: "checkmark")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(Color.black)
                        } else {
                            Circle().stroke(isCurrent ? tint : Color.white.opacity(0.25), lineWidth: isCurrent ? 2 : 1.5)
                            Text("\(index)")
                                .font(.system(size: 16, weight: .black, design: .rounded))
                                .foregroundStyle(isCurrent ? tint : AIscendTheme.Colors.textSecondary)
                        }
                    }
                    .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(step.isComplete ? "Mark \(step.title) not done" : "Mark \(step.title) done")

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(step.title)
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .foregroundStyle(step.isComplete ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary)
                            .strikethrough(step.isComplete, color: AIscendTheme.Colors.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if isCurrent {
                            Text("NOW")
                                .font(.system(size: 10.5, weight: .black, design: .rounded))
                                .tracking(1)
                                .foregroundStyle(Color.black)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(tint))
                        }
                    }
                    Label(SkinCareStepDuration.label(for: step), systemImage: "timer")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                    if !step.isComplete {
                        Text(step.detail)
                            .font(.system(size: 14, weight: .regular, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            Button(action: onEditProduct) {
                HStack(spacing: 10) {
                    SkinCareProductThumb(image: productImage, size: 34, tint: tint)
                    Text(productName ?? (productImage == nil ? "Add your product" : "Your product"))
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(productName == nil && productImage == nil ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: productName == nil && productImage == nil ? "plus" : "pencil")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                .padding(.leading, 58)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(productName.map { "Product for \(step.title): \($0). Edit" } ?? "Add a product for \(step.title)")
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(isCurrent ? tint.opacity(0.1) : Color.white.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(isCurrent ? tint.opacity(0.35) : Color.white.opacity(0.06), lineWidth: 1)
        )
    }
}

// MARK: - Why · Guide

struct SkinCareStepGuideSheet: View {
    let period: SkinCareSessionPeriod
    let step: SkinCareSessionStep?
    let steps: [SkinCareSessionStep]
    let technique: SkinCareTechnique?
    let focus: SkinCareFocus?
    let isPersonalised: Bool
    let hasRoutineGuide: Bool
    let onOpenRoutineGuide: () -> Void
    let onPersonalise: () -> Void
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    if let step {
                        stepSection(step)
                    }

                    SkinCareLayeringStrip(steps: steps, currentID: step?.id, tint: period.tint)

                    if !isPersonalised {
                        generalRoutine
                    }

                    if hasRoutineGuide {
                        Button(action: onOpenRoutineGuide) {
                            Label("Walk through the whole routine", systemImage: "book.pages")
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(period.tint)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(Capsule().stroke(period.tint.opacity(0.4), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("skin-guide-full-routine")
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, AIscendTheme.Spacing.medium)
            }
            .background(AIscendBackdrop().ignoresSafeArea())
            .navigationTitle("Why · Guide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done", action: onClose).fontWeight(.bold) }
            }
        }
        .presentationDetents([.large])
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private func stepSection(_ step: SkinCareSessionStep) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Text(step.title)
                .font(.system(size: 26, weight: .black, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            if let amount = step.guide?.amount {
                Label(amount, systemImage: "drop.halffull")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(period.tint)
            }

            if let guide = step.guide {
                card(title: focus.map { "Why: \($0.goal)" } ?? "Why this step", symbol: "lightbulb.fill", color: AIscendTheme.Colors.accentAmber) {
                    Text(guide.why)
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !guide.howTo.isEmpty {
                    card(title: "How to", symbol: "hand.point.up.left.fill", color: period.tint) {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(guide.howTo.enumerated()), id: \.offset) { index, beat in
                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    Text("\(index + 1)")
                                        .font(.system(size: 13, weight: .black, design: .rounded))
                                        .foregroundStyle(period.tint)
                                        .frame(width: 18)
                                    Text(beat)
                                        .font(.system(size: 15, weight: .medium, design: .rounded))
                                        .foregroundStyle(AIscendTheme.Colors.textPrimary.opacity(0.9))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
            } else {
                Text(step.detail)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let technique, technique.caption != nil || !technique.sources.isEmpty {
                card(title: "Technique", symbol: technique.symbol, color: AIscendTheme.Colors.accentMint) {
                    HStack(alignment: .top, spacing: 12) {
                        SkinCareTechniqueAnimation(technique: technique, tint: AIscendTheme.Colors.accentMint, size: 76)
                        VStack(alignment: .leading, spacing: 6) {
                            if let caption = technique.caption {
                                Text(caption)
                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    .foregroundStyle(AIscendTheme.Colors.textPrimary.opacity(0.9))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            SkinCareSourceList(sources: technique.sources)
                        }
                    }
                }
            }
        }
    }

    private var generalRoutine: some View {
        Button(action: onPersonalise) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: "sparkles")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(period.tint)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(period.tint.opacity(0.14)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("General routine")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text("A safe baseline for any skin. Match it to your face scan.")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(14)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func card<Content: View>(title: String, symbol: String, color: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title.uppercased(), systemImage: symbol)
                .font(.system(size: 11.5, weight: .black, design: .rounded))
                .tracking(1.1)
                .foregroundStyle(color)
                .fixedSize(horizontal: false, vertical: true)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(color.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(color.opacity(0.2), lineWidth: 1))
    }
}

/// Source links with room for their full names (two lines), unlike the compact one-line list.
struct SkinCareSourceList: View {
    let sources: [GlowPlanSource]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(sources, id: \.id) { source in
                if let url = URL(string: source.url) {
                    Link(destination: url) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: "arrow.up.right.square")
                            Text(SkinCareSourceLinks.shortName(source))
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .frame(minHeight: 28, alignment: .leading)
                    }
                    .accessibilityLabel("Source: \(source.title)")
                    .simultaneousGesture(TapGesture().onEnded {
                        AnalyticsManager.logEvent("skin_routine_source_opened", parameters: ["source_id": source.id])
                    })
                }
            }
        }
    }
}
