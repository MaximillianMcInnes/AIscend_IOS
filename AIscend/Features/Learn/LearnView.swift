//
//  LearnView.swift
//  AIscend
//
//  Cendi's lesson library and lesson pages. Each lesson: objective, short
//  explanation, an example, one action, an optional check, linked sources and
//  a visible done state. Premium offers appear only after a finished lesson,
//  inside the page, within LearnOfferRules.
//

import StoreKit
import SwiftUI

struct LearnView: View {
    @Bindable var model: AppModel
    let notificationManager: NotificationManager
    /// Closes Learn and opens a place in the app.
    let onOpen: (LearnLink) -> Void
    /// Closes Learn and shows the Premium plans.
    let onUpgrade: (AIScendPremiumFeature, String) -> Void

    @StateObject private var store: LearnProgressStore
    @ObservedObject private var premium = PremiumAccessManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var path: [String] = []
    @State private var showingPreferences = false
    @State private var showingPillars = false

    init(model: AppModel, notificationManager: NotificationManager, userID: String?,
         onOpen: @escaping (LearnLink) -> Void, onUpgrade: @escaping (AIScendPremiumFeature, String) -> Void) {
        self.model = model
        self.notificationManager = notificationManager
        self.onOpen = onOpen
        self.onUpgrade = onUpgrade
        _store = StateObject(wrappedValue: LearnProgressStore(userID: userID))
    }

    private var focus: [AnalysisGoal] { model.analysisGoals }
    private var readyLessons: [LearnLesson] { LearnCatalogue.visibleLessons.filter { $0.status == .ready } }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack(alignment: .top) {
                AIscendBackdrop().ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        LearnHeader(title: "Learn", onBack: { dismiss() })
                        cendiRow
                        pillarsCard
                        if let next = store.nextLesson(focus: focus, isPremium: premium.isPremium) {
                            nextUpCard(next)
                        }
                        ForEach(LearnCatalogue.pillars(focus: focus)) { pillar in
                            pillarSection(pillar)
                        }
                        aboutCendiCard
                        LearnPrivacyFooter()
                    }
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.top, AIscendTheme.Spacing.small)
                    .padding(.bottom, AIscendTheme.Spacing.xLarge)
                }
                .aiscendPausesAnimationsWhileScrolling()

                AIscendStatusBarScrim().allowsHitTesting(false)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { id in
                if let lesson = LearnCatalogue.lesson(id) {
                    LearnLessonView(
                        lesson: lesson,
                        store: store,
                        isPremium: premium.isPremium,
                        onOpen: onOpen,
                        onUpgrade: onUpgrade
                    )
                }
            }
        }
        .preferredColorScheme(.dark)
        .aiscendScreen("learn")
        .sheet(isPresented: $showingPreferences) {
            PreferencesView(model: model, notificationManager: notificationManager)
        }
        .fullScreenCover(isPresented: $showingPillars) {
            CendiPillarsExplainerView(onDone: { showingPillars = false })
        }
        .onAppear {
            AnalyticsManager.logEvent("learn_opened", parameters: [
                "completed": store.progress.completed.count,
                "days_since_last_visit": daysSinceLastVisit.map { min($0, 60) } ?? -1
            ])
        }
    }

    private var daysSinceLastVisit: Int? {
        store.previousVisit.map { Calendar.current.dateComponents([.day], from: $0, to: .now).day ?? 0 }
    }

    // MARK: Cendi

    private var cendiLine: String {
        let done = store.completedCount(in: readyLessons)
        if let days = daysSinceLastVisit, days >= 7 {
            return "Welcome back! Nothing expired while you were away. Pick up wherever you like."
        }
        if done == 0 {
            return "Short lessons, a couple of minutes each, with the sources linked. Start anywhere."
        }
        if done == readyLessons.count {
            return "You've finished every lesson so far. I'll add more once they're checked."
        }
        if done == 0 {
            return "Mentor Cendi here. Short lessons, real sources. Start with whichever one you're curious about."
        }
        return "\(done) of \(readyLessons.count) done. No rush: one at a time is plenty."
    }

    private var cendiRow: some View {
        HStack(alignment: .center, spacing: 10) {
            CendiView(mood: .happy, size: 76, role: .chat)
            CendiBubble(text: cendiLine)
                .accessibilityLabel("Cendi: \(cendiLine)")
        }
        .accessibilityIdentifier("learn-cendi")
    }

    private var pillarsCard: some View {
        Button { showingPillars = true } label: {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: "square.grid.3x3.square")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 26)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your five pillars")
                        .aiscendTextStyle(.cardTitle)
                    Text("What your scan says, and where to start")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("learn-five-pillars")
    }

    private func nextUpCard(_ lesson: LearnLesson) -> some View {
        Button {
            path.append(lesson.id)
        } label: {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Text("NEXT UP")
                    .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                Text(lesson.title)
                    .aiscendTextStyle(.cardTitle)
                    .multilineTextAlignment(.leading)
                Text(lesson.objective)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Text("\(lesson.pillar.title) · \(lesson.minutes) min")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("learn-next-up")
    }

    // MARK: Topics

    private func pillarSection(_ pillar: LearnPillar) -> some View {
        let lessons = LearnCatalogue.visibleLessons.filter { $0.pillar == pillar }
        let ready = lessons.filter { $0.status == .ready }
        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: pillar.symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 22)
                Text(pillar.title)
                    .aiscendTextStyle(.sectionTitle)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if !ready.isEmpty {
                    Text("\(store.completedCount(in: ready))/\(ready.count)")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .lineLimit(1)
                        .fixedSize()
                        .accessibilityLabel("\(store.completedCount(in: ready)) of \(ready.count) done")
                }
            }
            Text(pillar.summary)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)

            VStack(spacing: 0) {
                ForEach(lessons) { lesson in
                    if lesson.status == .future {
                        LearnLessonRow(lesson: lesson, isDone: false, isLocked: false)
                    } else {
                        Button { path.append(lesson.id) } label: {
                            LearnLessonRow(
                                lesson: lesson,
                                isDone: store.isCompleted(lesson),
                                isLocked: lesson.access == .premium && !premium.isPremium
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("learn-lesson-\(lesson.id)")
                    }
                    if lesson.id != lessons.last?.id {
                        Divider().overlay(Color.white.opacity(0.08))
                    }
                }
            }
            .routineHomeCard(padding: AIscendTheme.Spacing.small)
        }
    }

    // MARK: About Cendi

    private var aboutCendiCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("About me")
                .aiscendTextStyle(.cardTitle)
            Text("I’m Cendi, AIscend’s app character. I explain guidance from the sources linked in each lesson, help you plan, and cheer on habits you choose. I’m not a doctor, dentist or dermatologist, and I can’t diagnose anything.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Text("WHAT I USE TO PERSONALISE THIS")
                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textMuted)
                .padding(.top, AIscendTheme.Spacing.xxSmall)
            Text(focus.isEmpty
                 ? "Nothing yet. Pick focus areas in Preferences and I’ll put those topics first."
                 : "Your focus areas: \(focus.map(\.title).joined(separator: ", ")). I only use them to order topics. Lesson content is the same for everyone.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                showingPreferences = true
            } label: {
                AIscendButtonLabel(title: "Review or change preferences", leadingSymbol: "slider.horizontal.3")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))
            .accessibilityIdentifier("learn-open-preferences")
        }
        .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
    }
}

// MARK: - Lesson page

struct LearnLessonView: View {
    let lesson: LearnLesson
    @ObservedObject var store: LearnProgressStore
    let isPremium: Bool
    let onOpen: (LearnLink) -> Void
    let onUpgrade: (AIScendPremiumFeature, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var cendiEvent: CendiEvent?
    /// Decided once when the lesson is finished, so the card doesn't vanish when it records itself as shown.
    @State private var showsOffer = false

    private var isLocked: Bool { lesson.access == .premium && !isPremium }

    var body: some View {
        ZStack(alignment: .top) {
            AIscendBackdrop().ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    LearnHeader(title: lesson.pillar.title, onBack: { dismiss() })
                    titleBlock
                    if isLocked {
                        lockedPreview
                    } else {
                        section("You’ll learn", text: lesson.objective, symbol: "target")
                        explanation
                        section("Example", text: lesson.example, symbol: "lightbulb.fill")
                        actionCard
                        if let limits = lesson.limits {
                            section("Good to know", text: limits, symbol: "info.circle.fill")
                        }
                        if let check = lesson.check {
                            LearnCheckCard(check: check, picked: store.progress.checkAnswers[lesson.id]) { option in
                                store.answer(lesson, option: option)
                            }
                        }
                        sourcesCard
                        completion
                        if showsOffer, let offer = lesson.offer {
                            LearnOfferCard(offer: offer, onPreview: { onOpen(.glowPlan) }, onSeePlans: {
                                AnalyticsManager.logEvent("learn_offer_plans_tapped", parameters: ["offer_id": offer.id, "lesson_id": lesson.id])
                                onUpgrade(offer.feature, "learn_\(lesson.id)")
                            }, onDismiss: {
                                store.dismiss(offer, lesson: lesson)
                                withAnimation(.easeOut(duration: 0.2)) { showsOffer = false }
                            })
                            .onAppear { store.recordShown(offer, lesson: lesson) }
                            .transition(.opacity)
                        }
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.small)
                .padding(.bottom, AIscendTheme.Spacing.xLarge)
            }
            .aiscendPausesAnimationsWhileScrolling()

            AIscendStatusBarScrim().allowsHitTesting(false)
        }
        .toolbar(.hidden, for: .navigationBar)
        .aiscendScreen("learn_lesson")
        .onAppear {
            AnalyticsManager.logEvent("learn_lesson_opened", parameters: ["lesson_id": lesson.id, "pillar": lesson.pillar.rawValue, "locked": isLocked])
            if store.isCompleted(lesson), let offer = lesson.offer {
                showsOffer = store.canShow(offer, isPremium: isPremium)
            }
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Text(lesson.title)
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                AIscendBadge(title: lesson.evidence.label, symbol: lesson.evidence == .safety ? "cross.case.fill" : "book.fill", style: .subtle)
                AIscendBadge(title: "\(lesson.minutes) min", symbol: "clock", style: .neutral)
                if lesson.access == .premium {
                    AIscendBadge(title: "Premium", symbol: isLocked ? "lock.fill" : "sparkles", style: isLocked ? .locked : .accent)
                }
            }
        }
    }

    private func section(_ title: String, text: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Label(title, systemImage: symbol)
                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
            Text(text)
                .aiscendTextStyle(.body)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
    }

    private var explanation: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Label("The short version", systemImage: "text.alignleft")
                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
            ForEach(lesson.explanation, id: \.self) { point in
                HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.small) {
                    Circle().fill(AIscendTheme.Colors.accentGlow).frame(width: 6, height: 6)
                    Text(point)
                        .aiscendTextStyle(.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
    }

    private var actionCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Label("Try this", systemImage: "checkmark.circle.fill")
                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
            Text(lesson.action)
                .aiscendTextStyle(.cardTitle)
                .fixedSize(horizontal: false, vertical: true)
            if let link = lesson.link {
                Button {
                    AnalyticsManager.logEvent("learn_action_opened", parameters: ["lesson_id": lesson.id, "link": link.rawValue])
                    onOpen(link)
                } label: {
                    AIscendButtonLabel(title: link.title, trailingSymbol: "arrow.up.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
                .accessibilityIdentifier("learn-action-link")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
    }

    @ViewBuilder
    private var sourcesCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Label("Sources", systemImage: "link")
                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
            if lesson.sources.isEmpty {
                Text("This is a practical style tip, so it makes no health claims that need a source.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(lesson.sources, id: \.id) { source in
                if let url = URL(string: source.url) {
                    Link(destination: url) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(source.title)
                                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.up.right.square")
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                        }
                        .frame(minHeight: 44)
                    }
                    .simultaneousGesture(TapGesture().onEnded {
                        AnalyticsManager.logEvent("learn_source_opened", parameters: ["lesson_id": lesson.id, "source_id": source.id])
                    })
                    .accessibilityIdentifier("learn-source-\(source.id)")
                }
            }
            Text("Checked against these pages on 3 Nov 2026. Lessons are general information, not personal medical advice.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
    }

    @ViewBuilder
    private var completion: some View {
        if let date = store.progress.completed[lesson.id] {
            HStack(spacing: AIscendTheme.Spacing.small) {
                CendiView(mood: .celebrating, size: 52, role: .chat, event: cendiEvent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Lesson done")
                        .aiscendTextStyle(.cardTitle)
                    Text("Finished \(date.formatted(date: .abbreviated, time: .omitted)). The action’s yours to try whenever it fits.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            .routineHomeCard(padding: AIscendTheme.Spacing.medium)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("learn-lesson-done")
        } else {
            Button {
                AIscendHaptics.selection()
                store.complete(lesson)
                cendiEvent = CendiEvent(.smallSuccess)
                if let offer = lesson.offer {
                    withAnimation(.easeOut(duration: 0.25)) { showsOffer = store.canShow(offer, isPremium: isPremium) }
                }
            } label: {
                AIscendButtonLabel(title: "Mark lesson as done", leadingSymbol: "checkmark")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityIdentifier("learn-mark-done")
        }
    }

    /// Opened on purpose, so it explains itself without the frequency rules.
    private var lockedPreview: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            section("You’ll learn", text: lesson.objective, symbol: "target")
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Text("This lesson is part of Premium. It’s an optional style lesson: every safety and technique lesson in Learn stays free.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                LearnPriceTerms()
                Button {
                    onUpgrade(.glowUpRoutine, "learn_locked_\(lesson.id)")
                } label: {
                    AIscendButtonLabel(title: "See Premium plans", leadingSymbol: "sparkles")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("learn-locked-see-plans")
                Button("Back to lessons") { dismiss() }
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
        }
    }
}

// MARK: - Offer

struct LearnOfferCard: View {
    let offer: LearnOffer
    let onPreview: () -> Void
    let onSeePlans: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(alignment: .top, spacing: 8) {
                CendiView(mood: .happy, size: 52, role: .chat, isInteractive: false)
                CendiBubble(text: offer.cendiLine, fontSize: 14)
                CendiDismissButton(onDismiss: onDismiss)
                    .accessibilityLabel("Not now")
            }

            Text("PREMIUM · GLOW-UP PLAN")
                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
            ForEach(offer.includes, id: \.self) { line in
                Label {
                    Text(line)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "checkmark").foregroundStyle(AIscendTheme.Colors.accentGlow)
                }
            }
            Text(offer.free)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(offer.notPromised)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)

            LearnPriceTerms()

            Button(action: onSeePlans) {
                AIscendButtonLabel(title: "See Premium plans", leadingSymbol: "sparkles")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityIdentifier("learn-offer-see-plans")

            HStack {
                Button("Preview the free plan", action: onPreview)
                    .accessibilityIdentifier("learn-offer-preview")
                Spacer()
                Button("Not now", action: onDismiss)
                    .accessibilityIdentifier("learn-offer-not-now")
            }
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.textSecondary)
            .frame(minHeight: 44)
        }
        .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
        .accessibilityIdentifier("learn-offer")
    }
}

/// Real App Store prices and renewal terms, or an honest placeholder while they load.
struct LearnPriceTerms: View {
    @ObservedObject private var premium = PremiumAccessManager.shared

    private var lines: [String] {
        premium.paywallOffering.plans.compactMap { id in
            guard let product = premium.products.first(where: { $0.id == id.rawValue }) else { return nil }
            let period: String
            switch id.plan {
            case .weekly: period = "week"
            case .monthly: period = "month"
            case .yearly: period = "year"
            case .singleReport, .none: return nil
            }
            return "\(product.displayPrice) / \(period)"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if lines.isEmpty {
                Text("Prices load from Apple on the plans screen.")
            } else {
                Text(lines.joined(separator: " · "))
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }
            Text("Subscriptions renew automatically until you cancel in your Apple account settings. Prices are confirmed by Apple before you pay.")
        }
        .font(.system(size: 12))
        .foregroundStyle(AIscendTheme.Colors.textMuted)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("learn-price-terms")
    }
}

// MARK: - Pieces

struct LearnCheckCard: View {
    let check: LearnCheck
    let picked: Int?
    let onPick: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Label("Quick check (optional)", systemImage: "questionmark.circle.fill")
                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
            Text(check.question)
                .aiscendTextStyle(.cardTitle)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(check.options.enumerated()), id: \.offset) { index, option in
                Button {
                    AIscendHaptics.selection()
                    onPick(index)
                } label: {
                    HStack {
                        Text(option)
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if picked != nil && index == check.answerIndex {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(hex: "34D399"))
                        } else if picked == index {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(AIscendTheme.Colors.textMuted)
                        }
                    }
                    .padding(AIscendTheme.Spacing.small)
                    .frame(minHeight: 44)
                    .background(Color.white.opacity(picked == index ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(picked != nil)
                .accessibilityIdentifier("learn-check-option-\(index)")
            }
            if let picked {
                Text((picked == check.answerIndex ? "Right. " : "Not quite. ") + check.explanation)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("learn-check-result")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
    }
}

private struct LearnLessonRow: View {
    let lesson: LearnLesson
    let isDone: Bool
    let isLocked: Bool

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: isDone ? "checkmark.circle.fill" : isLocked ? "lock.fill" : lesson.status == .future ? "hourglass" : "circle")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(isDone ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(lesson.title)
                    .aiscendTextStyle(.secondaryBody, color: lesson.status == .future ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
            Spacer(minLength: 0)
            if lesson.status == .ready {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        if lesson.status == .future { return "Future content · in preparation" }
        var parts = ["\(lesson.minutes) min"]
        if lesson.access == .premium { parts.append("Premium") }
        if isDone { parts.append("Done") }
        return parts.joined(separator: " · ")
    }
}

private struct LearnHeader: View {
    let title: String
    let onBack: () -> Void

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back")
            .accessibilityIdentifier("learn-back")

            Text(title)
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
        .padding(.top, AIscendTheme.Spacing.xLarge)
    }
}

/// Matches the code: progress lives in UserDefaults (LearnProgressStore); these events go to analytics.
private struct LearnPrivacyFooter: View {
    var body: some View {
        Text("Lesson progress and your check answers are saved on this iPhone and backed up to your AIscend account. To see whether lessons help, AIscend’s usage analytics records which lessons you open and finish, whether a check answer was right, and when you open or dismiss a Premium offer. Topics are an editorial way to organise lessons, not a scientific ranking of looks.")
            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("learn-privacy")
    }
}
