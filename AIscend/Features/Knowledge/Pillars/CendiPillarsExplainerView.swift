//
//  CendiPillarsExplainerView.swift
//  AIscend
//
//  "Cendi explains your five pillars": intro → one page per pillar (focus pillar last)
//  → "Start here". Shown once after the first scan post sign-in, re-openable from Learn.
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
    private var lastPage: Int { pillarPages.count + 1 }

    var body: some View {
        ZStack {
            AIscendBackdrop().ignoresSafeArea()

            VStack(spacing: AIscendTheme.Spacing.medium) {
                topBar
                cendiRow
                TabView(selection: $page) {
                    introPage.tag(0)
                    ForEach(Array(pillarPages.enumerated()), id: \.element.pillar) { index, entry in
                        pillarPage(entry).tag(index + 1)
                    }
                    startHerePage.tag(lastPage)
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
            } else if newPage > 0, pillarPages[newPage - 1].pillar == model.focus {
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
            CendiView(mood: page == lastPage ? .celebrating : .happy, size: 84, event: cendiEvent)
            CendiBubble(text: cendiLine)
                .id(page)
                .accessibilityLabel("Cendi: \(cendiLine)")
            Spacer(minLength: 0)
        }
        .accessibilityIdentifier("pillars-explainer-cendi")
    }

    private var cendiLine: String {
        if page == 0 { return "I read your scan through five pillars. Here's what each one means for you." }
        if page == lastPage {
            return model.focus == nil
                ? "Your next scan gives me numbers to work with. These habits help every pillar."
                : "One pillar at a time. Here's where I'd start."
        }
        let entry = pillarPages[page - 1]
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
        card {
            Text("Your five pillars")
                .aiscendTextStyle(.cardTitle)
            ForEach(FacePillar.allCases, id: \.self) { pillar in
                HStack(spacing: AIscendTheme.Spacing.small) {
                    Image(systemName: pillar.symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    Text(pillar.title)
                        .aiscendTextStyle(.secondaryBody)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    scoreText(model.entry(pillar)?.score, size: 17)
                }
            }
            Text("Some of this you can change, some you can't. I'll be straight about both.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func pillarPage(_ entry: PillarInsight) -> some View {
        let isFocus = entry.pillar == model.focus
        return card(highlight: isFocus) {
            if isFocus {
                Text("MATTERS MOST FOR YOU")
                    .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
            }
            HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.small) {
                Image(systemName: entry.pillar.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .accessibilityHidden(true)
                Text(entry.pillar.title)
                    .aiscendTextStyle(.sectionTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                scoreText(entry.score, size: 30)
            }
            Text(entry.meaning)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            line(symbol: "arrow.up.right", tint: AIscendTheme.Colors.success, label: "What moves it", text: entry.improves)
            line(symbol: "lock", tint: AIscendTheme.Colors.textMuted, label: "What stays", text: entry.fixed)
        }
    }

    private var startHerePage: some View {
        let tasks = model.starterTasks(from: catalogue)
        return card(highlight: true) {
            Text("START HERE")
                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
            if let focus = model.focus {
                Text(focus.title)
                    .aiscendTextStyle(.sectionTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                if let reason = model.focusReason {
                    Text(reason)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if tasks.isEmpty {
                    line(symbol: "arrow.up.right", tint: AIscendTheme.Colors.success, label: "What moves it", text: focus.improves)
                } else {
                    ForEach(tasks) { task in
                        HStack(spacing: AIscendTheme.Spacing.small) {
                            Image(systemName: "checkmark.circle")
                                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                .accessibilityHidden(true)
                            Text(task.title)
                                .aiscendTextStyle(.secondaryBody)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                            Spacer(minLength: 0)
                            Text("\(task.minutes) min")
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, AIscendTheme.Spacing.small)
                        .background(Capsule().fill(Color.white.opacity(0.06)))
                        .accessibilityElement(children: .combine)
                    }
                }
            } else {
                Text("Scan to see yours")
                    .aiscendTextStyle(.sectionTitle)
                line(symbol: "arrow.up.right", tint: AIscendTheme.Colors.success, label: "Quickest wins", text: FacePillar.miscellaneous.improves)
            }
        }
        .accessibilityIdentifier("pillars-explainer-start-here")
    }

    // MARK: Pieces

    private func card<Content: View>(highlight: Bool = false, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            content()
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.mediumLarge)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(highlight ? AIscendTheme.Colors.accentGlow.opacity(0.6) : AIscendTheme.Colors.borderSubtle, lineWidth: highlight ? 1.5 : 1)
        )
        .padding(.vertical, 2)
    }

    private func line(symbol: String, tint: Color, label: String, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(label.uppercased())
                    .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textMuted)
                Text(text)
                    .aiscendTextStyle(.secondaryBody)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func scoreText(_ score: Double?, size: CGFloat) -> some View {
        if let score {
            Text("\(Int(score.rounded()))")
                .font(.system(size: size, weight: .heavy, design: .rounded))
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
    /// Presents the explainer once per user after the first scan post sign-in, as soon as
    /// nothing else is on screen. Pending is set by `PillarsExplainerGate.markPending`.
    func pillarsExplainerAfterFirstScan(userID: String?, isBlocked: Bool) -> some View {
        modifier(PillarsExplainerAfterFirstScan(userID: userID, isBlocked: isBlocked))
    }
}

private struct PillarsExplainerAfterFirstScan: ViewModifier {
    let userID: String?
    let isBlocked: Bool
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
            }
            .fullScreenCover(isPresented: Binding(get: { insights != nil }, set: { if !$0 { insights = nil } })) {
                CendiPillarsExplainerView(insights: insights, onDone: { insights = nil })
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
