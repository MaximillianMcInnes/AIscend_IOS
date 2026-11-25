//
//  WeeklyRecapView.swift
//  AIscend
//
//  Story-style weekly recap presented by Cendi: tap the right side for the next
//  page, the left side to go back. Pages with nothing real to say are skipped.
//

import SwiftUI
import UIKit

struct WeeklyRecapView: View {
    let recap: WeeklyRecap
    var onCapturePhoto: () -> Void = {}
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pageIndex = 0
    @State private var shareItems: [Any]?
    @State private var isExporting = false

    private enum Page: Hashable {
        case intro, showingUp, checkIns, scan, timelapse, outro
    }

    private var pages: [Page] {
        var pages: [Page] = [.intro, .showingUp]
        if recap.checkInsAnswered > 0 { pages.append(.checkIns) }
        if recap.scanChange != nil { pages.append(.scan) }
        pages.append(.timelapse)
        pages.append(.outro)
        return pages
    }

    private var currentPage: Page {
        pages[min(pageIndex, pages.count - 1)]
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            pageContent(currentPage)
                .id(currentPage)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .asymmetric(
                            insertion: .opacity.combined(with: .offset(y: 24)),
                            removal: .opacity.combined(with: .offset(y: -16))
                        )
                )
                .padding(.horizontal, 24)
                .padding(.top, 90)
                .padding(.bottom, 40)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .simultaneousGesture(
                    SpatialTapGesture().onEnded { value in
                        guard currentPage != .timelapse, currentPage != .outro else { return }
                        let width = UIScreen.main.bounds.width
                        value.location.x < width * 0.3 ? back() : next()
                    }
                )

            VStack(spacing: 14) {
                progressBar
                HStack {
                    Text("YOUR WEEK · \(recap.dateRangeText.uppercased())")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(1.1)
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    Spacer()
                    Button(action: close) {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.white.opacity(0.1)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close recap")
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .preferredColorScheme(.dark)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.45, dampingFraction: 0.86), value: pageIndex)
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
            if let shareItems {
                ShareSheet(activityItems: shareItems)
                    .presentationDetents([.medium, .large])
            }
        }
        .accessibilityIdentifier("weekly-recap")
        .aiscendScreen("weekly_recap")
    }

    private var progressBar: some View {
        HStack(spacing: 5) {
            ForEach(pages.indices, id: \.self) { index in
                Capsule()
                    .fill(index <= pageIndex ? Color.white : Color.white.opacity(0.22))
                    .frame(height: 3)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(pageIndex + 1) of \(pages.count)")
    }

    // MARK: - Pages

    @ViewBuilder
    private func pageContent(_ page: Page) -> some View {
        switch page {
        case .intro:
            VStack(spacing: 22) {
                Spacer(minLength: 0)
                CendiView(mood: .celebrating, size: 150, wavesOnAppear: true)
                VStack(spacing: 10) {
                    Text("Your week,\nrecapped.")
                        .font(.system(size: 40, weight: .black, design: .rounded))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(LinearGradient(colors: [.white, AIscendTheme.Colors.accentGlow], startPoint: .top, endPoint: .bottom))
                    Text("I kept track. Here’s what you actually did.")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                }
                Spacer(minLength: 0)
                tapHint
            }

        case .showingUp:
            VStack(alignment: .leading, spacing: 20) {
                cendiSays(recap.daysShownUp >= 5 ? "You were locked in this week." : recap.daysShownUp > 0 ? "Every day you show up counts." : "Quiet week. That’s okay, we go again.", mood: recap.daysShownUp >= 5 ? .celebrating : .happy)
                Spacer(minLength: 0)
                bigStat(value: "\(recap.daysShownUp)", suffix: "/7", label: "days you showed up")
                HStack(spacing: 12) {
                    miniStat(symbol: "checklist", value: "\(recap.routineDays)", label: recap.routineDays == 1 ? "routine day" : "routine days")
                    miniStat(symbol: "flame.fill", value: "\(recap.currentStreak)", label: "day streak")
                    miniStat(symbol: "camera.fill", value: "\(recap.photosThisWeek)", label: recap.photosThisWeek == 1 ? "photo" : "photos")
                }
                Spacer(minLength: 0)
                tapHint
            }

        case .checkIns:
            VStack(alignment: .leading, spacing: 20) {
                cendiSays("You answered my check-ins \(recap.checkInsAnswered) \(recap.checkInsAnswered == 1 ? "time" : "times").", mood: .happy)
                Spacer(minLength: 0)
                if let highlight = recap.highlight {
                    bigStat(value: "\(highlight.count)", suffix: "×", label: "you \(highlight.phrase)")
                    miniStat(symbol: "checkmark.seal.fill", value: "\(recap.tweaksDone)", label: "of my tweaks done")
                        .frame(maxWidth: 220, alignment: .leading)
                } else {
                    bigStat(value: "\(recap.tweaksDone)", suffix: "/\(recap.checkInsAnswered)", label: "of my tweaks done")
                }
                Spacer(minLength: 0)
                tapHint
            }

        case .scan:
            if let change = recap.scanChange {
                VStack(alignment: .leading, spacing: 20) {
                    cendiSays(change.delta > 0 ? "Okay, look at this." : change.delta == 0 ? "Same as your first scan. This week, showing up was the win." : "Scores wobble with light and angle. Keep going.", mood: change.delta > 0 ? .celebrating : .thinking)
                    Spacer(minLength: 0)
                    Text("SCAN SCORE, FIRST → LATEST")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(1.1)
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        Text("\(change.from)")
                            .font(.system(size: 54, weight: .black, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        Image(systemName: "arrow.right")
                            .font(.system(size: 26, weight: .black))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        Text("\(change.to)")
                            .font(.system(size: 72, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                        if change.delta != 0 {
                            Text(change.delta > 0 ? "+\(change.delta)" : "\(change.delta)")
                                .font(.system(size: 22, weight: .heavy, design: .rounded))
                                .foregroundStyle(change.delta > 0 ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.textMuted)
                        }
                    }
                    .monospacedDigit()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Scan score \(change.from) at your first scan, \(change.to) at your latest")
                    Text([change.spanText, "Your first scan to your latest, not just this week. Light and angle move scores, so look at the trend over many scans."].compactMap { $0 }.joined(separator: ". "))
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    tapHint
                }
            }

        case .timelapse:
            WeeklyRecapTimelapsePage(
                photos: recap.timelapsePhotos,
                isExporting: $isExporting,
                onShareVideo: { url in shareItems = [url] },
                onCapturePhoto: {
                    onClose()
                    onCapturePhoto()
                },
                onNext: next
            )

        case .outro:
            VStack(spacing: 22) {
                Spacer(minLength: 0)
                CendiView(mood: .celebrating, size: 130, wavesOnAppear: true)
                Text(recap.closingLine)
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Same time next week. I’ll keep score.")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                Spacer(minLength: 0)
                VStack(spacing: 10) {
                    Button(action: shareWeek) {
                        Label("Share my week", systemImage: "square.and.arrow.up")
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 56)
                            .background(Capsule().fill(LinearGradient(colors: [AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentDeep], startPoint: .leading, endPoint: .trailing)))
                    }
                    .buttonStyle(PressableScaleButtonStyle())
                    .accessibilityIdentifier("weekly-recap-share")

                    Button("Done", action: close)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .frame(height: 44)
                        .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Pieces

    private func cendiSays(_ text: String, mood: AIscendMascot.Mood) -> some View {
        HStack(alignment: .center, spacing: 10) {
            CendiView(mood: mood, size: 64)
            CendiBubble(text: text)
        }
    }

    private func bigStat(value: String, suffix: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: 96, weight: .black, design: .rounded))
                    .foregroundStyle(LinearGradient(colors: [.white, AIscendTheme.Colors.accentGlow], startPoint: .top, endPoint: .bottom))
                Text(suffix)
                    .font(.system(size: 40, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .monospacedDigit()
            Text(label)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func miniStat(symbol: String, value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
            Text(value)
                .font(.system(size: 26, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
            Text(label)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .lineLimit(2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private var tapHint: some View {
        Text("Tap to continue")
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.textMuted)
            .frame(maxWidth: .infinity)
    }

    // MARK: - Actions

    private func next() {
        guard pageIndex < pages.count - 1 else { return }
        AIscendHaptics.selection()
        pageIndex += 1
    }

    private func back() {
        guard pageIndex > 0 else { return }
        AIscendHaptics.selection()
        pageIndex -= 1
    }

    private func close() {
        AIscendHaptics.lightTap()
        onClose()
    }

    private func shareWeek() {
        let renderer = ImageRenderer(content: WeeklyRecapShareCard(recap: recap))
        renderer.scale = 3
        guard let image = renderer.uiImage else { return }
        AnalyticsManager.logEvent("weekly_recap_shared", parameters: ["kind": "card"])
        shareItems = [image]
    }
}

// MARK: - Timelapse page

private struct WeeklyRecapTimelapsePage: View {
    let photos: [(dayKey: String, url: URL)]
    @Binding var isExporting: Bool
    let onShareVideo: (URL) -> Void
    let onCapturePhoto: () -> Void
    let onNext: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var frames: [GlowUpTimelapse.Frame] = []
    @State private var isLoading = true
    @State private var frameIndex = 0
    @State private var exportFailed = false

    var body: some View {
        VStack(spacing: 18) {
            if photos.count < 2 {
                emptyState
            } else {
                HStack(alignment: .center, spacing: 10) {
                    CendiView(mood: .celebrating, size: 56)
                    CendiBubble(text: "Your glow-up so far. \(photos.count) photos, one face changing.")
                }

                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(Color.black)
                    if let frame = frames[safe: frameIndex] {
                        Image(uiImage: frame.image)
                            .resizable()
                            .scaledToFill()
                            .transition(.identity)
                        Text(Self.label(for: frame.dayKey))
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.black.opacity(0.55)))
                            .padding(12)
                    } else if isLoading {
                        SwiftUI.ProgressView()
                            .tint(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .aspectRatio(GlowUpTimelapse.frameSize.width / GlowUpTimelapse.frameSize.height, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(AIscendTheme.Colors.accentGlow.opacity(0.35), lineWidth: 1))
                .frame(maxHeight: 420)
                .accessibilityLabel("Timelapse of \(photos.count) progress photos")

                Button(action: exportVideo) {
                    HStack(spacing: 8) {
                        if isExporting {
                            SwiftUI.ProgressView().tint(.white)
                        } else {
                            Image(systemName: "square.and.arrow.up")
                        }
                        Text(isExporting ? "Making your video…" : exportFailed ? "Try again" : "Share or save video")
                    }
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Capsule().fill(LinearGradient(colors: [AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentDeep], startPoint: .leading, endPoint: .trailing)))
                }
                .buttonStyle(PressableScaleButtonStyle())
                .disabled(isExporting || frames.isEmpty)
                .accessibilityIdentifier("weekly-recap-export-video")
            }

            Button("Next", action: onNext)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .frame(height: 40)
                .buttonStyle(.plain)
        }
        .task {
            guard photos.count >= 2 else { return }
            frames = await GlowUpTimelapse.makeFrames(from: photos)
            isLoading = false
            await play()
        }
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            CendiView(mood: .thinking, size: 120)
            Text("Your timelapse starts with a photo.")
                .font(.system(size: 26, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            Text("Take a quick daily photo and every Sunday I’ll stitch them into a glow-up timelapse you can share.")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: onCapturePhoto) {
                Label("Take today’s photo", systemImage: "camera.fill")
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Capsule().fill(LinearGradient(colors: [AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentDeep], startPoint: .leading, endPoint: .trailing)))
            }
            .buttonStyle(PressableScaleButtonStyle())
        }
    }

    /// Loops the frames: quick through the middle, a beat on the last one.
    private func play() async {
        guard frames.count > 1 else { return }
        let step: Duration = reduceMotion ? .milliseconds(900) : .milliseconds(380)
        while !Task.isCancelled {
            for index in frames.indices {
                guard !Task.isCancelled else { return }
                frameIndex = index
                try? await Task.sleep(for: index == frames.count - 1 ? .milliseconds(1_600) : step)
            }
        }
    }

    private func exportVideo() {
        guard !isExporting, !frames.isEmpty else { return }
        isExporting = true
        exportFailed = false
        Task {
            do {
                let url = try await GlowUpTimelapse.exportVideo(frames: frames)
                isExporting = false
                AnalyticsManager.logEvent("weekly_recap_shared", parameters: ["kind": "timelapse", "photos": frames.count])
                onShareVideo(url)
            } catch {
                isExporting = false
                exportFailed = true
                AIscendHaptics.warning()
            }
        }
    }

    private static func label(for dayKey: String) -> String {
        guard let date = AIscendDayKey.date(from: dayKey) else { return dayKey }
        return date.formatted(.dateTime.day().month(.abbreviated))
    }
}

/// The image shared from the last page: Cendi plus this week's real numbers.
private struct WeeklyRecapShareCard: View {
    let recap: WeeklyRecap

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                CendiStill(mood: .celebrating, size: 64)
                VStack(alignment: .leading, spacing: 2) {
                    Text("My week on AIscend")
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                    Text(recap.dateRangeText)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.6))
                }
            }

            HStack(spacing: 10) {
                stat("\(recap.daysShownUp)/7", "days showed up")
                stat("\(recap.currentStreak)", "day streak")
                stat("\(recap.photosThisWeek)", "progress photos")
            }

            if let change = recap.scanChange, change.delta > 0 {
                Text("Scan score \(change.from) → \(change.to)  (+\(change.delta) since first scan)")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentMint)
            }

            Text("“\(recap.closingLine)” — Cendi")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(24)
        .frame(width: 360, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color(red: 0.12, green: 0.05, blue: 0.24), Color(red: 0.03, green: 0.01, blue: 0.08)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 26, weight: .black, design: .rounded))
                .foregroundStyle(.white)
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.08)))
    }
}

/// Home card that opens the recap on Sundays and Mondays.
struct WeeklyRecapHomeCard: View {
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 14) {
                CendiView(mood: .celebrating, size: 58)
                VStack(alignment: .leading, spacing: 3) {
                    Text("YOUR WEEK IS READY")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    Text("Cendi’s weekly recap")
                        .font(.system(size: 18, weight: .black, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text("Your stats, check-ins and glow-up timelapse.")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [AIscendTheme.Colors.accentPrimary.opacity(0.32), AIscendTheme.Colors.surfaceGlass.opacity(0.7)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.4), lineWidth: 1)
            )
        }
        .buttonStyle(PressableScaleButtonStyle())
        .accessibilityIdentifier("weekly-recap-home-card")
    }
}

private extension Array {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
