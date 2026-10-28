import Charts
import SwiftUI

enum VoiceMaxxingRoute: Hashable {
    case record(VoiceRecordingType, String?)
    case training
    case exercise(String)
    case history
    case progress
    case settings
    case onboarding
}

struct VoiceMaxxingDashboardView: View {
    let userId: String
    @ObservedObject var notificationManager: NotificationManager
    @StateObject private var store: VoiceSessionStore
    @StateObject private var premiumAccessManager = PremiumAccessManager.shared
    @State private var path: [VoiceMaxxingRoute] = []
    @State private var premiumPresentation: AIScendPremiumPaywallPresentation?

    init(userId: String, notificationManager: NotificationManager) {
        self.userId = userId
        self.notificationManager = notificationManager
        _store = StateObject(wrappedValue: VoiceSessionStore(userId: userId))
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                AIscendBackdrop()
                if !premiumAccessManager.isPremium {
                    voicePreview
                } else if !store.hasCompletedOnboarding && !store.isLoading {
                    VoiceOnboardingView(store: store, path: $path, notificationManager: notificationManager)
                } else { ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        header
                        if store.isLoading && store.sessions.isEmpty { loadingCard }
                        else { dashboardContent }
                        safetyCard
                    }
                    .frame(maxWidth: 860, alignment: .leading)
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.top, AIscendTheme.Spacing.large)
                    .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
                    .frame(maxWidth: .infinity)
                } }
            }
            .navigationDestination(for: VoiceMaxxingRoute.self) { route in
                destination(for: route)
            }
            .toolbar(.hidden, for: .navigationBar)
            .accessibilityIdentifier("voice-maxxing-root")
        }
        .fullScreenCover(item: $premiumPresentation) { presentation in
            AIScendPremiumPaywallView(
                presentation: presentation,
                onDismiss: { premiumPresentation = nil },
                onPurchase: { productID in
                    await premiumAccessManager.purchase(productID: productID)
                },
                onRestore: {
                    await premiumAccessManager.restorePurchases()
                },
                onActivation: { action, _ in
                    premiumPresentation = nil
                    switch action {
                    case .continueToUnlockedFeature:
                        Task {
                            await store.load()
                        }
                    case .openToday:
                        PremiumPurchaseSuccessRouting.openToday()
                    }
                }
            )
        }
        .task {
            if premiumAccessManager.isPremium {
                await store.load()
            }
            track("voicemaxxing_dashboard_viewed")
        }
        .onChange(of: premiumAccessManager.isPremium) { _, isPremium in
            guard isPremium else { return }
            Task { await store.load() }
        }
        .alert("Voice history", isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })) {
            Button("OK", role: .cancel) { store.errorMessage = nil }
        } message: { Text(store.errorMessage ?? "") }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Text("VOICE LAB").aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentMint)
                Text("VoiceMaxxing").aiscendTextStyle(.screenTitle)
                Text("Measure your average voice frequency in Hz and track it across sessions.")
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
            }
            Spacer(minLength: 8)
            Button { path.append(.settings) } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 17, weight: .semibold)).foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 44, height: 44).background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
                    .overlay(Circle().stroke(AIscendTheme.Colors.borderSubtle))
            }
            .buttonStyle(.plain).accessibilityLabel("Voice settings")
        }
    }

    private var voicePreview: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                header

                DashboardGlassCard(tone: .premium) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                            AIscendIconOrb(symbol: "waveform.badge.mic", accent: .mint, size: 54)
                            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                                AIscendBadge(title: "Premium preview", symbol: "crown.fill", style: .accent)
                                Text("Unlock VoiceMaxxing")
                                    .aiscendTextStyle(.sectionTitle)
                                Text("Record a baseline, measure reliable acoustic signals, and receive personalised comfort-first coaching and progress trends.")
                                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        Button(action: presentVoicePaywall) {
                            AIscendButtonLabel(title: "Unlock VoiceMaxxing", leadingSymbol: "crown.fill")
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .primary))
                        .accessibilityIdentifier("voice-premium-cta")

                        Button {
                            track("voice_free_check_started")
                            path.append(.record(.standardPhrase, VoicePrompt.standard.id))
                        } label: {
                            AIscendButtonLabel(title: "Try a Free Voice Check", leadingSymbol: "mic.fill")
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .secondary))
                        .accessibilityIdentifier("voice-free-check-cta")
                    }
                }

                safetyCard
            }
            .frame(maxWidth: 860, alignment: .leading)
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, AIscendTheme.Spacing.large)
            .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            .frame(maxWidth: .infinity)
        }
    }

    private func presentVoicePaywall() {
        premiumPresentation = PaywallRouter.shared.makePresentation(
            feature: .voiceMaxxing,
            placement: .voiceAnalysis,
            source: "voice_landing",
            valueContext: PremiumValueContextFactory.contextual(feature: .voiceMaxxing)
        )
    }

    @ViewBuilder private var dashboardContent: some View {
        heroMetrics
        trendCard
        weeklyPlanCard
        coachingCard
        actionButtons
    }

    private var weeklyPlanCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(store.weeklyPlan?.safetyHold == true ? "Training paused" : "Your weekly plan",
                    systemImage: store.weeklyPlan?.safetyHold == true ? "pause.circle.fill" : "calendar.badge.checkmark")
                    .font(AIscendTheme.Typography.cardTitle)
                    .foregroundStyle(store.weeklyPlan?.safetyHold == true ? AIscendTheme.Colors.warning : AIscendTheme.Colors.accentMint)
                Spacer()
                Button("Edit goals") { path.append(.onboarding) }
                    .font(AIscendTheme.Typography.caption).foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            if let plan = store.weeklyPlan {
                Text(plan.safetyHold ? "Rest is recommended because you reported current pain or persistent hoarseness. Do not train through symptoms." : "Week \(plan.week) · \(plan.dailyTargetMinutes) minutes on training days · \(plan.sessions.filter { !$0.isRestDay }.count) training days")
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
            } else {
                Text("Edit your goals to generate a comfort-first weekly plan.")
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
            }
        }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
    }

    private var heroMetrics: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack {
                Text("Latest snapshot").aiscendTextStyle(.cardTitle)
                Spacer()
                Text(store.latestSession.map { $0.createdAt.formatted(date: .abbreviated, time: .omitted) } ?? "No baseline yet")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                metric(
                    title: "Average voice frequency",
                    value: hz(store.latestSession?.pitchAnalysis?.averageHz ?? store.latestSession?.metrics.averagePitchHz),
                    detail: "Reliable voiced frames · Hz",
                    symbol: "waveform"
                )
                metric(title: "Comfortable range", value: range(store.latestSession?.metrics), detail: "Observed reliable sample", symbol: "arrow.left.and.right")
                metric(title: "Training streak", value: "\(store.currentStreak) days", detail: "Consecutive practice", symbol: "flame.fill")
                metric(title: "Sessions", value: "\(store.completedSessionCount)", detail: "Completed analyses", symbol: "checkmark.seal.fill")
            }
        }
        .padding(AIscendTheme.Spacing.large).aiscendPanel(.hero)
    }

    private var trendCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Average Hz trend").aiscendTextStyle(.cardTitle)
                    Text("7-day focus · 30-day context").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }
                Spacer()
                Button("View progress") { path.append(.progress) }.font(AIscendTheme.Typography.caption).foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            if store.pitchTrend(days: 30).isEmpty {
                emptyChart
            } else {
                Chart(store.pitchTrend(days: 30)) { session in
                    if let pitch = session.metrics.averagePitchHz {
                        LineMark(x: .value("Date", session.createdAt), y: .value("Hz", pitch))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow.opacity(session.createdAt >= sevenDayCutoff ? 1 : 0.35))
                            .interpolationMethod(.catmullRom)
                        PointMark(x: .value("Date", session.createdAt), y: .value("Hz", pitch))
                            .foregroundStyle(session.createdAt >= sevenDayCutoff ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.textMuted)
                    }
                }
                .chartYAxis { AxisMarks(position: .leading) }
                .frame(height: 180)
                .accessibilityLabel("Average voice frequency in hertz for the last 30 days")
            }
        }
        .padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
    }

    private var coachingCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Label("Latest coaching", systemImage: "sparkles").font(AIscendTheme.Typography.cardTitle).foregroundStyle(AIscendTheme.Colors.accentMint)
            Text(store.latestSession?.coaching?.summary ?? "Complete a baseline recording to get confidence-gated, personalised training feedback.")
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
        }
        .padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
    }

    private var actionButtons: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            Button { path.append(.record(.standardPhrase, VoicePrompt.standard.id)); track("voice_recording_started") } label: {
                AIscendButtonLabel(title: "Start Recording", leadingSymbol: "mic.fill")
            }.buttonStyle(AIscendButtonStyle(variant: .primary))
            Button { path.append(.training); track("voice_training_opened") } label: {
                AIscendButtonLabel(title: "Start Training", leadingSymbol: "figure.mind.and.body")
            }.buttonStyle(AIscendButtonStyle(variant: .secondary))
            Button { path.append(.history) } label: {
                AIscendButtonLabel(title: "Recording History", leadingSymbol: "clock.arrow.circlepath")
            }.buttonStyle(AIscendButtonStyle(variant: .ghost))
        }
    }

    private var safetyCard: some View {
        Label(VoiceSafety.fullDisclaimer, systemImage: "shield.lefthalf.filled")
            .font(AIscendTheme.Typography.caption).foregroundStyle(AIscendTheme.Colors.textSecondary)
            .padding(AIscendTheme.Spacing.mediumLarge).aiscendPanel(.muted)
    }

    private var loadingCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            AIscendSkeletonCard {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    AIscendSkeletonLine(width: 132, height: 16)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(0..<4, id: \.self) { index in
                            VStack(alignment: .leading, spacing: 9) {
                                AIscendSkeletonBlock(cornerRadius: 16)
                                    .frame(width: 32, height: 32)
                                AIscendSkeletonLine(width: index.isMultiple(of: 2) ? 76 : 98, height: 22)
                                AIscendSkeletonLine(height: 10)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, minHeight: 122, alignment: .topLeading)
                            .background(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.62))
                            )
                        }
                    }
                }
            }

            AIscendSkeletonCard {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    AIscendSkeletonLine(width: 172, height: 16)
                    AIscendSkeletonBlock(cornerRadius: 18)
                        .frame(maxWidth: .infinity)
                        .frame(height: 180)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading voice history")
    }

    private var emptyChart: some View {
        VStack(spacing: 10) {
            Image(systemName: "chart.xyaxis.line").font(.system(size: 28)).foregroundStyle(AIscendTheme.Colors.textMuted)
            Text("Your 7-day and 30-day trends will appear after your first analysis.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity, minHeight: 150)
    }

    private func metric(title: String, value: String, detail: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: symbol).foregroundStyle(AIscendTheme.Colors.accentMint)
            Text(value).font(.system(size: 23, weight: .bold, design: .rounded)).foregroundStyle(AIscendTheme.Colors.textPrimary).monospacedDigit()
            Text(title).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            Text(detail).font(.system(size: 10, weight: .medium)).foregroundStyle(AIscendTheme.Colors.textMuted)
        }.frame(maxWidth: .infinity, minHeight: 122, alignment: .topLeading).padding(14)
            .background(RoundedRectangle(cornerRadius: 18).fill(AIscendTheme.Colors.surfaceHighlight))
    }

    @ViewBuilder private func destination(for route: VoiceMaxxingRoute) -> some View {
        switch route {
        case .record(let type, let promptId):
            VoiceRecordingView(
                userId: userId,
                recordingType: type,
                prompt: prompt(for: promptId),
                store: store,
                onStartExercise: { exerciseId in
                    if let last = path.last, case .record = last { path.removeLast() }
                    path.append(.exercise(exerciseId))
                }
            )
        case .training: VoiceTrainingView(userId: userId, store: store, path: $path)
        case .exercise(let id):
            if let exercise = VoiceExercise.exercise(for: id) { VoiceExerciseDetailView(exercise: exercise, path: $path) }
        case .history: VoiceHistoryView(store: store)
        case .progress: VoiceProgressView(store: store)
        case .settings: VoiceSettingsView(store: store)
        case .onboarding: VoiceOnboardingView(store: store, path: $path, notificationManager: notificationManager, isEditing: true)
        }
    }

    private func prompt(for id: String?) -> VoicePrompt? {
        if id == VoicePrompt.standard.id { return .standard }
        if id == VoicePrompt.baseline.id { return .baseline }
        if let id, let exercise = VoiceExercise.exercise(for: id) {
            return VoicePrompt(id: exercise.id, title: exercise.title, text: exercise.audioPromptText, recommendedDuration: TimeInterval(exercise.durationSeconds))
        }
        return nil
    }
    private var sevenDayCutoff: Date { Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .distantPast }
    private func hz(_ value: Double?) -> String { value.map { "\(Int($0.rounded())) Hz" } ?? "—" }
    private func range(_ metrics: VoiceMetrics?) -> String {
        if let pitch = store.latestSession?.pitchAnalysis,
           let low = pitch.percentile10Hz, let high = pitch.percentile90Hz {
            return "\(Int(low.rounded()))–\(Int(high.rounded())) Hz"
        }
        guard let low = metrics?.minimumPitchHz, let high = metrics?.maximumPitchHz else { return "—" }
        return "\(Int(low.rounded()))–\(Int(high.rounded())) Hz"
    }
    private func track(_ event: String) { AIScendPaywallAnalytics.track(event, params: ["source": "voice_maxxing"]) }
}
