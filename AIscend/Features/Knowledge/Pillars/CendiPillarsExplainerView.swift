//
//  CendiPillarsExplainerView.swift
//  AIscend
//
//  "Cendi explains your five pillars": intro → one page per pillar (focus pillar last)
//  → "Start here". Each pillar page is one full sheet: the score, what it measures, what
//  moves it, what doesn't, and one thing to do this week. With no scan (activation, or
//  Learn before a first scan) it's the generic version: no scores, no "Start here".
//

import SwiftUI

struct CendiPillarsExplainerView: View {
    /// Nil loads the latest saved scan (local cache only, no Firestore read).
    var insights: PillarInsights?
    var catalogue: [KnowledgeTask] = KnowledgeCatalogue.all
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var loaded: PillarInsights?
    @State private var page = 0
    @State private var cendiEvent: CendiEvent?

    private var model: PillarInsights { insights ?? loaded ?? PillarInsights(scores: [:]) }
    private var pillarPages: [PillarInsight] { model.pageOrder }
    /// Nothing measured yet: teach what the pillars are, then hand straight back.
    private var isPreScan: Bool { model.entries.allSatisfy { $0.score == nil } }
    private var lastPage: Int { pillarPages.count + (isPreScan ? 0 : 1) }

    var body: some View {
        ZStack {
            AIscendBackdrop().ignoresSafeArea()

            VStack(spacing: AIscendTheme.Spacing.small) {
                topBar
                cendiRow
                TabView(selection: $page) {
                    introPage.tag(0)
                    ForEach(Array(pillarPages.enumerated()), id: \.element.pillar) { index, entry in
                        pillarPage(entry, number: index + 1).tag(index + 1)
                    }
                    if !isPreScan {
                        startHerePage.tag(lastPage)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                nextButton
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.bottom, AIscendTheme.Spacing.medium)
        }
        .preferredColorScheme(.dark)
        .aiscendScreen("pillars-explainer")
        .task {
            guard insights == nil, loaded == nil,
                  let record = await ScanResultsRepository().loadLatestPersistedResult()
            else { return }
            loaded = PillarInsights(scan: record.payload.result)
        }
        .onAppear { cendiEvent = CendiEvent(.greeting) }
        .onChange(of: page) { _, newPage in
            if newPage == lastPage {
                cendiEvent = CendiEvent(.smallSuccess)
            } else if newPage > 0, newPage <= pillarPages.count, pillarPages[newPage - 1].pillar == model.focus {
                cendiEvent = CendiEvent(.encourage)
            }
        }
    }

    // MARK: Chrome

    private var topBar: some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(0...lastPage, id: \.self) { index in
                    Capsule()
                        .fill(index <= page ? AIscendTheme.Colors.accentGlow : Color.white.opacity(0.16))
                        .frame(width: index == page ? 18 : 6, height: 6)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Page \(page + 1) of \(lastPage + 1)")
            Spacer(minLength: 0)
            if page < lastPage {
                Button("Skip", action: onDone)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel("Skip the five pillars")
                    .accessibilityIdentifier("pillars-explainer-skip")
            }
        }
        .frame(height: 44)
        .padding(.top, AIscendTheme.Spacing.xSmall)
    }

    private var cendiRow: some View {
        HStack(alignment: .center, spacing: 10) {
            CendiView(mood: page == lastPage ? .celebrating : .happy, size: 72, event: cendiEvent)
            CendiBubble(text: cendiLine)
                .id(page)
                .accessibilityLabel("Cendi: \(cendiLine)")
            Spacer(minLength: 0)
        }
        .accessibilityIdentifier("pillars-explainer-cendi")
    }

    private var cendiLine: String {
        if page == 0 {
            return isPreScan
                ? "Every face reads through five pillars. Here's what each one is."
                : "I read your scan through five pillars. Here's what each one means for you."
        }
        if page > pillarPages.count {
            return model.focus == nil
                ? "Your next scan gives me numbers to work with. These habits help every pillar."
                : "One pillar at a time. Here's where I'd start."
        }
        let entry = pillarPages[page - 1]
        if isPreScan { return "What it is, why it shows, and what I do about it." }
        guard let score = entry.score else { return "Your scan didn't measure this one, so no number from me." }
        if entry.pillar == model.focus { return "This is the one that matters most for you." }
        return score >= 75 ? "This one's already working for you." : "There's room here, and some of it is yours to move."
    }

    private var nextButton: some View {
        Button {
            if page == lastPage { onDone() } else { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { page += 1 } }
        } label: {
            AIscendButtonLabel(title: page == lastPage ? "Let's go" : "Next", trailingSymbol: page == lastPage ? nil : "arrow.right")
        }
        .buttonStyle(AIscendButtonStyle(variant: .primary))
        .accessibilityIdentifier("pillars-explainer-next")
    }

    // MARK: Pages

    private var introPage: some View {
        pageScroll {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your five pillars")
                    .aiscendTextStyle(.sectionTitle)
                    .accessibilityAddTraits(.isHeader)
                Text("Some of this you can change, some you can't. I'll be straight about both.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(FacePillar.allCases, id: \.self) { pillar in
                tile {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        pillarIcon(pillar, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pillar.title)
                                .aiscendTextStyle(.cardTitle)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                            Text(pillar.meaning)
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        if !isPreScan { scoreText(model.entry(pillar)?.score) }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func pillarPage(_ entry: PillarInsight, number: Int) -> some View {
        let isFocus = entry.pillar == model.focus
        let thisWeek = isPreScan ? nil : model.starterTasks(for: entry.pillar, from: catalogue, limit: 1).first
        return pageScroll {
            tile(highlight: isFocus) {
                HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                    pillarIcon(entry.pillar, size: 52)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(isFocus ? "MATTERS MOST FOR YOU" : "PILLAR \(number) OF \(pillarPages.count)")
                            .aiscendTextStyle(.eyebrow, color: isFocus ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)
                        Text(entry.pillar.title)
                            .aiscendTextStyle(.sectionTitle)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .accessibilityAddTraits(.isHeader)
                    }
                    Spacer(minLength: 0)
                    if !isPreScan { scoreRing(entry.score) }
                }
                section("What it is", symbol: "viewfinder", tint: AIscendTheme.Colors.accentGlow, text: entry.meaning)
            }
            tile {
                section("Why it matters", symbol: "eye", tint: AIscendTheme.Colors.accentGlow, text: entry.pillar.whyItMatters)
            }
            tile {
                section("What moves it", symbol: "arrow.up.right", tint: AIscendTheme.Colors.success, text: entry.improves)
            }
            tile {
                section("What doesn't", symbol: "lock", tint: AIscendTheme.Colors.textMuted, text: entry.fixed)
            }
            if isPreScan {
                tile(highlight: true) {
                    section("What AIscend does", symbol: "sparkles", tint: AIscendTheme.Colors.accentGlow, text: entry.pillar.inAIscend)
                }
            }
            if let thisWeek {
                tile(highlight: true) {
                    Text("ONE THING THIS WEEK")
                        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                    taskRow(thisWeek)
                    Text(thisWeek.cendiLine)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var startHerePage: some View {
        let tasks = model.starterTasks(from: catalogue)
        return pageScroll {
            tile(highlight: true) {
                Text("START HERE")
                    .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                if let focus = model.focus {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        pillarIcon(focus, size: 44)
                        Text(focus.title)
                            .aiscendTextStyle(.sectionTitle)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .accessibilityAddTraits(.isHeader)
                    }
                    if let reason = model.focusReason {
                        Text(reason)
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text("Scan to see yours")
                        .aiscendTextStyle(.sectionTitle)
                }
            }
            if model.focus != nil, !tasks.isEmpty {
                ForEach(tasks) { task in
                    tile { taskRow(task) }
                        .accessibilityElement(children: .combine)
                }
            } else {
                tile {
                    section("Quickest wins", symbol: "arrow.up.right", tint: AIscendTheme.Colors.success,
                            text: (model.focus ?? .miscellaneous).improves)
                }
            }
        }
        .accessibilityIdentifier("pillars-explainer-start-here")
    }

    // MARK: Pieces

    /// A page's content hugs the top and scrolls on small phones, so no card is mostly empty.
    private func pageScroll<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
    }

    private func tile<Content: View>(highlight: Bool = false, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(highlight ? AIscendTheme.Colors.accentGlow.opacity(0.10) : AIscendTheme.Colors.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(highlight ? AIscendTheme.Colors.accentGlow.opacity(0.55) : AIscendTheme.Colors.borderSubtle, lineWidth: highlight ? 1.5 : 1)
        )
    }

    private func pillarIcon(_ pillar: FacePillar, size: CGFloat) -> some View {
        Image(systemName: pillar.symbol)
            .font(.system(size: size * 0.4, weight: .semibold))
            .foregroundStyle(AIscendTheme.Colors.accentGlow)
            .frame(width: size, height: size)
            .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.14)))
            .accessibilityHidden(true)
    }

    private func section(_ label: String, symbol: String, tint: Color, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(label.uppercased())
                    .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textMuted)
                Text(text)
                    .aiscendTextStyle(.body)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func taskRow(_ task: KnowledgeTask) -> some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: "checkmark.circle")
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .accessibilityHidden(true)
            Text(task.title)
                .aiscendTextStyle(.cardTitle)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 0)
            Text("\(task.minutes) min")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .lineLimit(1)
                .fixedSize()
        }
    }

    /// Ring + number out of 100, or an honest "Not measured".
    @ViewBuilder
    private func scoreRing(_ score: Double?) -> some View {
        if let score {
            ZStack {
                Circle().stroke(Color.white.opacity(0.10), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: score / 100)
                    .stroke(AIscendTheme.Colors.accentGlow, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int(score.rounded()))")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
            }
            .frame(width: 64, height: 64)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(Int(score.rounded())) out of 100")
        } else {
            scoreText(nil)
        }
    }

    @ViewBuilder
    private func scoreText(_ score: Double?) -> some View {
        if let score {
            Text("\(Int(score.rounded()))")
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                .accessibilityLabel("\(Int(score.rounded())) out of 100")
        } else {
            Text("Not measured")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .lineLimit(1)
                .fixedSize()
        }
    }
}

// MARK: - Once after the first scan

extension View {
    /// The five pillars with this person's scores, once per account after the first signed-in
    /// scan. The caller blocks it until the tab tour and Cendi's intro are done (30 Nov 2026).
    /// Activation shows the generic version before the scan; Learn opens it any time.
    func pillarsExplainerAfterFirstScan(userID: String?, isBlocked: Bool, isPresenting: Binding<Bool>) -> some View {
        modifier(PillarsExplainerAfterFirstScan(userID: userID, isBlocked: isBlocked, isPresenting: isPresenting))
    }
}

private struct PillarsExplainerAfterFirstScan: ViewModifier {
    let userID: String?
    let isBlocked: Bool
    @Binding var isPresenting: Bool
    @State private var insights: PillarInsights?

    func body(content: Content) -> some View {
        content
            .task(id: "\(userID ?? "")|\(isBlocked)") {
                guard !isBlocked, insights == nil, PillarsExplainerGate.isPending(for: userID) else { return }
                await AIscendPresentationGate.waitUntilIdle()
                // No scan yet (first scan dismissed): stay pending until one exists.
                guard !Task.isCancelled,
                      let record = await ScanResultsRepository().loadLatestPersistedResult(),
                      !Task.isCancelled
                else { return }
                PillarsExplainerGate.markSeen(for: userID)
                insights = PillarInsights(scan: record.payload.result)
                isPresenting = true
            }
            .fullScreenCover(isPresented: Binding(
                get: { insights != nil },
                set: { if !$0 { insights = nil; isPresenting = false } }
            )) {
                CendiPillarsExplainerView(insights: insights, onDone: { insights = nil; isPresenting = false })
            }
    }
}

#if DEBUG
extension PillarInsights {
    /// `--pillars-explainer-preview` fixture: angularity is the focus, miscellaneous unmeasured.
    static let previewFixture = PillarInsights(scores: [
        .harmony: 72, .symmetry: 88, .dimorphism: 64, .angularity: 48
    ])
}
#endif
