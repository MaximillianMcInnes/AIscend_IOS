//
//  SkinPathViews.swift
//  AIscend
//
//  Screens for the Skin path: the path choice, the Skin home (breakout map, likely
//  type, one fix; Premium tracking), and the close-up capture. Kind tone, no scores.
//

import PhotosUI
import SwiftUI

// MARK: - Colours

extension BreakoutType {
    var tint: Color {
        switch self {
        case .hormonal: AIscendTheme.Colors.accentAmber
        case .cloggedPores: AIscendTheme.Colors.accentCyan
        case .inflamed: AIscendTheme.Colors.error
        case .possibleFungal: AIscendTheme.Colors.accentMint
        }
    }
}

// MARK: - Map on the photo

struct SkinBreakoutMapView: View {
    let photo: UIImage?
    let spots: [BreakoutSpot]
    /// Per-spot types, Premium only. Free maps show every spot in one colour.
    let types: [BreakoutType]?

    var body: some View {
        Color.clear
            .aspectRatio(photoAspect, contentMode: .fit)
            .overlay {
                if let photo {
                    Image(uiImage: photo).resizable().scaledToFill()
                } else {
                    AIscendTheme.Colors.surfaceMuted
                }
            }
            .overlay {
                GeometryReader { proxy in
                    let side = min(proxy.size.width, proxy.size.height)
                    ForEach(Array(spots.enumerated()), id: \.offset) { index, spot in
                        let tint = types.flatMap { index < $0.count ? $0[index].tint : nil } ?? AIscendTheme.Colors.accentGlow
                        let diameter = max(14, spot.radius * side * 2 + 8)
                        Circle()
                            .stroke(tint, lineWidth: 2.5)
                            .background(Circle().fill(tint.opacity(0.18)))
                            .shadow(color: .black.opacity(0.4), radius: 2)
                            .frame(width: diameter, height: diameter)
                            .position(x: spot.x * proxy.size.width, y: spot.y * proxy.size.height)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spots.isEmpty ? "Your photo, no breakouts marked" : "Your photo with \(spots.count) breakouts marked")
    }

    private var photoAspect: CGFloat {
        guard let size = photo?.size, size.height > 0 else { return 1 }
        return size.width / size.height
    }
}

// MARK: - Skin home

struct SkinPathHomeView: View {
    @ObservedObject var store: SkinMapStore
    let isPremium: Bool
    let onNewMap: () -> Void
    let onUpgrade: () -> Void

    private var access: SkinMapAccess {
        SkinMapAccess(isPremium: isPremium, savedMapCount: store.records.count)
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    header
                    if let latest = store.latest {
                        latestMap(latest)
                        if access.showsTracking {
                            typeBreakdown(latest.reading)
                            weeklyCounts
                            sideBySide(area: latest.area)
                            plan(latest.reading.mainType)
                        } else {
                            premiumInvite
                        }
                        newMapButton
                    } else {
                        firstMapInvite
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
            // Keeps scrolled content out from under the clock.
            AIscendStatusBarScrim().allowsHitTesting(false)
        }
        .accessibilityIdentifier("skin-path-home")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your skin")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(store.latest == nil ? "Let's see what's going on, gently." : "One step at a time. Skin takes weeks, not days.")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
            Spacer(minLength: 0)
            CendiView(mood: .happy, size: 64, outfit: .skincare, isInteractive: false)
        }
    }

    private var firstMapInvite: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Text("One close-up, one kind map")
                .font(.system(size: 21, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            VStack(alignment: .leading, spacing: 10) {
                bullet("mappin.and.ellipse", "Where your breakouts are, on your own photo")
                bullet("magnifyingglass", "The likely type of the main one")
                bullet("drop.fill", "One fix to try, with any brand")
                bullet("lock.fill", "Your photo stays on your phone")
            }
            Button(action: onNewMap) {
                AIscendButtonLabel(title: "Make my breakout map", leadingSymbol: "camera.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityIdentifier("skin-path-first-map")
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .aiscendPanel(.hero)
    }

    private func latestMap(_ record: SkinMapRecord) -> some View {
        let reading = record.reading
        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack {
                Text("Your breakout map")
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Spacer()
                Text("\(record.area.title) · \(record.createdAt.formatted(.dateTime.day().month()))")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            SkinBreakoutMapView(
                photo: store.photo(for: record),
                spots: record.spots,
                types: access.showsTracking ? reading.spotTypes : nil
            )
            .frame(maxHeight: 380)

            if let mainType = reading.mainType {
                VStack(alignment: .leading, spacing: 6) {
                    Text("MOST LIKELY")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .foregroundStyle(mainType.tint)
                    Text(mainType.title)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .accessibilityIdentifier("skin-path-main-type")
                    Text(mainType.explanation)
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Label("One fix to try", systemImage: "sparkles")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    Text(mainType.fixToTry)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(AIscendTheme.Spacing.medium)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous).fill(AIscendTheme.Colors.accentPrimary.opacity(0.16)))
            } else {
                Text("We couldn't spot any breakouts on this photo. If you can see some we missed, try again closer up in soft daylight.")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let note = reading.checkInNote {
                Label {
                    Text(note).fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "stethoscope")
                }
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.accentAmber)
                .accessibilityIdentifier("skin-path-check-in-note")
            }

            Text("\(SkinMapReading.disclaimer) Spots are found on your phone from colour alone, so freckles or shadows can be miscounted.")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .aiscendPanel(.elevated)
    }

    private func typeBreakdown(_ reading: SkinMapReading) -> some View {
        let present = BreakoutType.allCases.filter { reading.count(of: $0) > 0 }
        return section(title: "Your breakouts by likely type") {
            if present.isEmpty {
                Text("Nothing to sort this time.").foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
            ForEach(present) { type in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Circle().fill(type.tint).frame(width: 10, height: 10)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(type.title) · \(reading.count(of: type))")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        Text(type.explanation)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Text(SkinMapReading.disclaimer)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
    }

    private var weeklyCounts: some View {
        section(title: "Spots per area, this week") {
            ForEach(SkinProgress.weeklyCounts(store.records)) { week in
                HStack {
                    Text(week.area.title)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(week.count == 1 ? "1 spot" : "\(week.count) spots")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        Text(change(week))
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }
                }
            }
        }
    }

    private func change(_ week: SkinAreaWeek) -> String {
        guard let previous = week.previousCount else { return "Map it again next week to compare" }
        let difference = week.count - previous
        if difference < 0 { return "\(-difference) fewer than last time" }
        if difference == 0 { return "Same as last time" }
        return "\(difference) more. Ups and downs are normal"
    }

    @ViewBuilder
    private func sideBySide(area: SkinArea) -> some View {
        section(title: "\(area.title), week by week") {
            if let pair = SkinProgress.weeklyPair(store.records, area: area) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    ForEach([pair.before, pair.after]) { record in
                        VStack(spacing: 6) {
                            SkinBreakoutMapView(photo: store.photo(for: record), spots: [], types: nil)
                            Text(record.createdAt.formatted(.dateTime.day().month()))
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                        }
                    }
                }
            } else {
                Text("Take a close-up of your \(area.title.lowercased()) again in a week and the two photos will sit here side by side.")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func plan(_ mainType: BreakoutType?) -> some View {
        section(title: "Your week, day by day") {
            ForEach(SkinPlan.week(for: mainType)) { day in
                VStack(alignment: .leading, spacing: 4) {
                    Text("Day \(day.day)")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    Text("Morning: " + day.morning.joined(separator: " → "))
                    Text("Evening: " + day.evening.joined(separator: " → "))
                }
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            Text(SkinPlan.note)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var premiumInvite: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Text("Is your fix working?")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text("Your free map is yours to keep. Premium helps you see whether things are calming down.")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 10) {
                bullet("plus.viewfinder", "A new map whenever you like")
                bullet("circle.hexagongrid.fill", "Breakouts sorted into likely types")
                bullet("number", "Spot counts per area, every week")
                bullet("square.split.2x1.fill", "The same area side by side, week by week")
                bullet("calendar", "A day-by-day plan by product type")
            }
            Button(action: onUpgrade) {
                AIscendButtonLabel(title: "See Premium", leadingSymbol: "sparkles")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityIdentifier("skin-path-see-premium")
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .aiscendPanel(.hero)
    }

    private var newMapButton: some View {
        Button(action: access.canTakeNewMap ? onNewMap : onUpgrade) {
            AIscendButtonLabel(
                title: "New breakout map",
                leadingSymbol: access.canTakeNewMap ? "camera.fill" : "lock.fill"
            )
        }
        .buttonStyle(AIscendButtonStyle(variant: .secondary))
        .accessibilityIdentifier("skin-path-new-map")
    }

    private func section<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text(title)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .frame(maxWidth: .infinity, alignment: .leading)
        .aiscendPanel(.elevated)
    }

    private func bullet(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(AIscendTheme.Colors.accentGlow)
        }
        .font(.system(size: 15, weight: .semibold, design: .rounded))
        .foregroundStyle(AIscendTheme.Colors.textPrimary)
    }
}

// MARK: - Capture

struct SkinMapCaptureView: View {
    @ObservedObject var store: SkinMapStore
    let isPremium: Bool
    let onDone: () -> Void
    let onUpgrade: () -> Void

    @State private var area: SkinArea?
    @State private var libraryItem: PhotosPickerItem?
    @State private var showsCamera = false
    @State private var isAnalysing = false
    @State private var errorMessage: String?

    private var access: SkinMapAccess {
        SkinMapAccess(isPremium: isPremium, savedMapCount: store.records.count)
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    if isAnalysing {
                        analysing
                    } else if !access.canTakeNewMap {
                        locked
                    } else {
                        areaPicker
                        if area != nil { photoButtons }
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
            // Keeps scrolled content out from under the clock.
            AIscendStatusBarScrim().allowsHitTesting(false)
        }
        .fullScreenCover(isPresented: $showsCamera) {
            AIscendEditedCameraPicker(
                onImagePicked: { image in
                    showsCamera = false
                    analyse(image)
                },
                onCancel: { showsCamera = false }
            )
            .ignoresSafeArea()
        }
        .onChange(of: libraryItem) { _, item in
            guard let item else { return }
            libraryItem = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                    errorMessage = "That photo couldn't be opened. Try another one."
                    return
                }
                analyse(image)
            }
        }
        .accessibilityIdentifier("skin-path-capture")
    }

    private var areaPicker: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Text("Where should we look?")
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Pick the area that bothers you most. Using the same area each week makes changes easy to see.")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AIscendTheme.Spacing.small) {
                ForEach(SkinArea.allCases) { option in
                    Button {
                        AIscendHaptics.selection()
                        area = option
                    } label: {
                        Label(option.title, systemImage: option.symbol)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(
                                RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                                    .fill(area == option ? AIscendTheme.Colors.accentPrimary.opacity(0.4) : AIscendTheme.Colors.surfaceInteractive)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                                    .stroke(area == option ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.borderSubtle, lineWidth: 1.5)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(area == option ? .isSelected : [])
                    .accessibilityIdentifier("skin-area-\(option.rawValue)")
                }
            }
        }
    }

    private var photoButtons: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("Soft daylight, no filter or make-up, phone about a hand's width away.")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button {
                    showsCamera = true
                } label: {
                    AIscendButtonLabel(title: "Take a close-up", leadingSymbol: "camera.fill")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            }
            PhotosPicker(selection: $libraryItem, matching: .images) {
                AIscendButtonLabel(title: "Choose a photo", leadingSymbol: "photo.on.rectangle")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))
            .accessibilityIdentifier("skin-path-choose-photo")
            Text("Your photo is checked on your phone and never uploaded.")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.error)
            }
        }
    }

    private var analysing: some View {
        VStack(spacing: AIscendTheme.Spacing.medium) {
            CendiView(mood: .scanning, size: 120, state: .thinking, outfit: .skincare, isInteractive: false)
            Text("Mapping your breakouts…")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, AIscendTheme.Spacing.xxLarge)
    }

    private var locked: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Text("Your free map is saved")
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text("New maps are part of Premium, along with likely types, weekly spot counts, side-by-side photos and a day-by-day plan.")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onUpgrade) {
                AIscendButtonLabel(title: "See Premium", leadingSymbol: "sparkles")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            Button("Back to my map", action: onDone)
                .buttonStyle(AIscendButtonStyle(variant: .ghost))
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .aiscendPanel(.hero)
        .accessibilityIdentifier("skin-path-capture-locked")
    }

    private func analyse(_ image: UIImage) {
        guard let area else { return }
        errorMessage = nil
        isAnalysing = true
        Task {
            let spots = await Task.detached(priority: .userInitiated) { SkinBreakoutDetector.detect(in: image) }.value
            do {
                try store.add(photo: image, area: area, spots: spots)
                AIscendHaptics.success()
                isAnalysing = false
                self.area = nil
                onDone()
            } catch {
                isAnalysing = false
                errorMessage = "Your map couldn't be saved. Check your phone has free space and try again."
            }
        }
    }
}

// MARK: - Path choice

/// The first question for a new install: face or skin. Picking skin finishes
/// onboarding (no face pages, no scores) and goes straight to account creation.
struct SkinPathChoiceView: View {
    let onChooseFace: () -> Void
    let onChooseSkin: () -> Void

    @State private var showsSkinWelcome = false

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    HStack {
                        Spacer()
                        CendiView(mood: .happy, size: 110, wavesOnAppear: true, outfit: showsSkinWelcome ? .skincare : .none, isInteractive: false)
                        Spacer()
                    }
                    if showsSkinWelcome { skinWelcome } else { choice }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, AIscendTheme.Spacing.xLarge)
            }
        }
        .animation(.smooth(duration: 0.3), value: showsSkinWelcome)
        .accessibilityIdentifier("skin-path-choice")
    }

    private var choice: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Text("What would you like help with?")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            option(
                title: "My skin",
                detail: "Map your breakouts on your own photo and get a kind plan. No face ratings, ever.",
                symbol: "drop.fill",
                id: "skin-path-choose-skin"
            ) { showsSkinWelcome = true }
            option(
                title: "My face",
                detail: "A guided face scan, measured ratios and a glow-up plan.",
                symbol: "face.smiling",
                id: "skin-path-choose-face",
                action: onChooseFace
            )
            Text("You can switch later in More.")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
    }

    private var skinWelcome: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Text("Your skin, gently")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Here there are no scores and no flaws lists. Just where your breakouts are, what they likely are, and what to try.")
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 10) {
                Text("FREE").font(.system(size: 11, weight: .black, design: .rounded)).foregroundStyle(AIscendTheme.Colors.accentMint)
                line("One breakout map on your own close-up photo")
                line("The likely type of the main one, and one fix to try")
                Text("PREMIUM").font(.system(size: 11, weight: .black, design: .rounded)).foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .padding(.top, 6)
                line("New maps, with breakouts sorted into likely types")
                line("Spot counts per area each week, and side-by-side photos")
                line("A day-by-day plan by product type. Any brand, nothing to buy from us")
            }
            .padding(AIscendTheme.Spacing.mediumLarge)
            .aiscendPanel(.elevated)
            Text("Types are likely, not a medical diagnosis. Your photos are checked on your phone and never uploaded.")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onChooseSkin) {
                AIscendButtonLabel(title: "Continue", trailingSymbol: "arrow.right")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityIdentifier("skin-path-continue")
            Button("Back") { showsSkinWelcome = false }
                .buttonStyle(AIscendButtonStyle(variant: .ghost))
        }
    }

    private func option(title: String, detail: String, symbol: String, id: String, action: @escaping () -> Void) -> some View {
        Button {
            AIscendHaptics.selection()
            action()
        } label: {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(AIscendTheme.Colors.accentPrimary.opacity(0.2)))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(detail)
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(AIscendTheme.Spacing.mediumLarge)
            .aiscendPanel(.elevated)
        }
        .buttonStyle(PressableScaleButtonStyle())
        .accessibilityIdentifier(id)
    }

    private func line(_ text: String) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "checkmark").foregroundStyle(AIscendTheme.Colors.accentGlow)
        }
        .font(.system(size: 15, weight: .semibold, design: .rounded))
        .foregroundStyle(AIscendTheme.Colors.textPrimary)
    }
}

// MARK: - Switch in More

struct AppPathSwitchRow: View {
    @AppStorage(AppPath.storageKey) private var pathRaw = AppPath.face.rawValue
    @State private var confirming = false

    private var path: AppPath {
        _ = pathRaw
        return AppPath.current()
    }

    var body: some View {
        Button {
            confirming = true
        } label: {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                Image(systemName: path == .skin ? "drop.fill" : "face.smiling")
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(path == .skin ? "Skin path" : "Face path")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(path == .skin ? "No face ratings anywhere" : "Face scans and scores")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                Spacer()
                Text("Switch")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            .padding(AIscendTheme.Spacing.medium)
            .aiscendPanel(.standard)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("more-app-path")
        .confirmationDialog(
            path == .skin ? "Switch to the Face path? It shows face scans, scores and Mog Battle." : "Switch to the Skin path? Face scores and Mog Battle will be hidden.",
            isPresented: $confirming,
            titleVisibility: .visible
        ) {
            Button(path == .skin ? "Switch to Face" : "Switch to Skin") {
                pathRaw = (path == .skin ? AppPath.face : .skin).rawValue
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}
