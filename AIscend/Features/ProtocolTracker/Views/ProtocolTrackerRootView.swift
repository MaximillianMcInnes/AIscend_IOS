//
//  ProtocolTrackerRootView.swift
//  AIscend
//

import SwiftUI

private enum ProtocolTrackerTab: String, CaseIterable, Identifiable {
    case dashboard
    case explore
    case protocols
    case activeLevels
    case journal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: "Home"
        case .explore: "Explore"
        case .protocols: "Stacks"
        case .activeLevels: "Levels"
        case .journal: "Journal"
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: "square.grid.2x2.fill"
        case .explore: "safari.fill"
        case .protocols: "atom"
        case .activeLevels: "waveform.path.ecg"
        case .journal: "list.bullet"
        }
    }
}

struct ProtocolTrackerRootView: View {
    @Environment(\.dismiss) private var dismiss

    let authenticatedUserID: String?
    let userDisplayName: String?
    let notificationManager: NotificationManager?

    @StateObject private var premiumAccessManager = PremiumAccessManager.shared
    @StateObject private var service: ProtocolTrackerService
    @StateObject private var stackStore: ProtocolStackPreferenceStore
    @State private var selectedTab: ProtocolTrackerTab = .dashboard
    @State private var premiumPresentation: AIScendPremiumPaywallPresentation?
    @State private var isShowingIntro = false
    @State private var lockedFeatureIndex = 0
    @AppStorage("protocolTrackerIntroSeenUserIDs") private var introSeenUserIDsRaw = ""

    private var introUserKey: String { authenticatedUserID ?? "local-user" }

    init(
        authenticatedUserID: String? = nil,
        userDisplayName: String? = nil,
        notificationManager: NotificationManager? = nil
    ) {
        self.authenticatedUserID = authenticatedUserID
        self.userDisplayName = userDisplayName
        self.notificationManager = notificationManager
        let initialUserID = authenticatedUserID ?? "local-user"
        _service = StateObject(
            wrappedValue: ProtocolTrackerService(
                userId: initialUserID,
                userDisplayName: userDisplayName
            )
        )
        _stackStore = StateObject(wrappedValue: ProtocolStackPreferenceStore(userId: initialUserID))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                ProtocolTrackerTheme.background.ignoresSafeArea()
                ambientLayer

                if premiumAccessManager.isPremium {
                    ZStack {
                        selectedContent
                            .id(selectedTab)
                            .transition(.opacity.combined(with: .offset(y: 8)))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .animation(ProtocolTrackerMotion.spring, value: selectedTab)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        tabBar
                    }
                    .safeAreaInset(edge: .top, spacing: 0) {
                        exitBar
                    }

                    if isShowingIntro {
                        ProtocolTrackerIntroView(stackStore: stackStore, onFinish: finishIntro)
                            .transition(.opacity.combined(with: .scale(scale: 1.04)))
                            .zIndex(1)
                    }
                } else {
                    lockedPreview
                        .safeAreaInset(edge: .top, spacing: 0) {
                            exitBar
                        }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .accessibilityIdentifier("protocol-tracker-root")
        }
        // Doses, journal and bloodwork stay out of replays; the locked preview still records.
        .aiscendReplayPrivate(premiumAccessManager.isPremium)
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
                        Task { await service.refreshAll() }
                    case .openToday:
                        PremiumPurchaseSuccessRouting.openToday()
                    }
                }
            )
        }
        .task(id: authenticatedUserID) {
            service.updatePremiumAccess(premiumAccessManager.isPremium)
            stackStore.applyUserID(authenticatedUserID ?? "local-user")
            refreshIntroVisibility()
            await service.applyAuthenticatedUserID(authenticatedUserID, displayName: userDisplayName)
        }
        .onChange(of: userDisplayName) { _, displayName in
            service.applySessionDisplayName(displayName)
        }
        .onChange(of: premiumAccessManager.isPremium) { _, isPremium in
            service.updatePremiumAccess(isPremium)
            refreshIntroVisibility()
        }
    }

    private var introSeenUserIDs: Set<String> {
        Set(introSeenUserIDsRaw.split(separator: ",").map(String.init))
    }

    private func refreshIntroVisibility() {
        // Users who already follow stacks have clearly used the tracker before; don't re-onboard them.
        let shouldShow = premiumAccessManager.isPremium
            && !introSeenUserIDs.contains(introUserKey)
            && stackStore.followedStacks.isEmpty
        if isShowingIntro != shouldShow {
            isShowingIntro = shouldShow
        }
    }

    private func finishIntro() {
        var seen = introSeenUserIDs
        seen.insert(introUserKey)
        introSeenUserIDsRaw = seen.sorted().joined(separator: ",")
        withAnimation(ProtocolTrackerMotion.spring) {
            isShowingIntro = false
            selectedTab = .dashboard
        }
    }

    private var lockedPreview: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    Text("TRACKER").aiscendTextStyle(.eyebrow, color: ProtocolTrackerTheme.accentBlue)
                    Text("Peptide & Protocol Tracking").aiscendTextStyle(.screenTitle)
                    Text("Everything you run, in one calm place.")
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                }
                .staggeredAppear(index: 0)

                TabView(selection: $lockedFeatureIndex) {
                    ForEach(Array(Self.lockedFeatures.enumerated()), id: \.offset) { index, feature in
                        lockedFeatureCard(feature)
                            .padding(.horizontal, 2)
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: 230)
                .staggeredAppear(index: 1)

                HStack(spacing: 6) {
                    ForEach(Self.lockedFeatures.indices, id: \.self) { index in
                        Capsule(style: .continuous)
                            .fill(index == lockedFeatureIndex ? ProtocolTrackerTheme.accentBlue : Color.white.opacity(0.15))
                            .frame(width: index == lockedFeatureIndex ? 22 : 7, height: 7)
                    }
                }
                .frame(maxWidth: .infinity)
                .animation(ProtocolTrackerMotion.snappy, value: lockedFeatureIndex)

                Button(action: presentPeptidesPaywall) {
                    AIscendButtonLabel(title: "Unlock Tracking", leadingSymbol: "crown.fill")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("protocol-tracker-premium-cta")
                .staggeredAppear(index: 2)
            }
            .frame(maxWidth: 860, alignment: .leading)
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, AIscendTheme.Spacing.large)
            .padding(.bottom, ProtocolTrackerTheme.tabBarClearance)
            .frame(maxWidth: .infinity)
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3.5))
                guard !Task.isCancelled else { return }
                withAnimation(ProtocolTrackerMotion.spring) {
                    lockedFeatureIndex = (lockedFeatureIndex + 1) % Self.lockedFeatures.count
                }
            }
        }
    }

    private static let lockedFeatures: [(symbol: String, title: String, detail: String)] = [
        ("checklist.checked", "A daily checklist that builds itself", "Follow a goal and your doses and check-ins line up for today."),
        ("waveform.path.ecg", "See active levels over time", "Visualise accumulation and clearance for every protocol you log."),
        ("drop.fill", "Bloodwork, photos & journal", "Store results and snapshots next to the protocols they relate to.")
    ]

    private func lockedFeatureCard(_ feature: (symbol: String, title: String, detail: String)) -> some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack {
                    AIscendIconOrb(symbol: feature.symbol, accent: .sky, size: 54)
                    Spacer()
                    AIscendBadge(title: "Premium", symbol: "crown.fill", style: .accent)
                }
                Text(feature.title)
                    .aiscendTextStyle(.sectionTitle)
                Text(feature.detail)
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func presentPeptidesPaywall() {
        premiumPresentation = PaywallRouter.shared.makePresentation(
            feature: .advancedPeptides,
            placement: .peptidesAnalytics,
            source: "protocol_tracker_landing",
            valueContext: PremiumValueContextFactory.contextual(feature: .advancedPeptides)
        )
    }

    @ViewBuilder
    private var selectedContent: some View {
        switch selectedTab {
        case .dashboard:
            ProtocolDashboardView(
                service: service,
                stackStore: stackStore,
                notificationManager: notificationManager,
                onAddPeptides: showAddPeptides,
                onOpenLevels: { selectedTab = .activeLevels }
            )
        case .explore:
            ProtocolExploreView(service: service, stackStore: stackStore)
        case .protocols:
            ProtocolsListView(service: service)
        case .activeLevels:
            ActiveLevelsView(service: service, onAddPeptides: showAddPeptides)
        case .journal:
            JournalView(service: service)
        }
    }

    private func showAddPeptides() {
        selectedTab = .explore
    }

    private var ambientLayer: some View {
        ZStack {
            ambientGradients
        }
        .phaseAnimator([false, true]) { view, drifted in
            view
                .offset(x: drifted ? -24 : 18, y: drifted ? 30 : -10)
                .opacity(drifted ? 0.85 : 1)
        } animation: { _ in
            .easeInOut(duration: 7)
        }
        .ignoresSafeArea()
    }

    private var ambientGradients: some View {
        ZStack {
            RadialGradient(
                colors: [ProtocolTrackerTheme.accentGlow.opacity(0.20), .clear],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 380
            )
            .offset(x: 150, y: -180)

            RadialGradient(
                colors: [ProtocolTrackerTheme.accentDeep.opacity(0.18), .clear],
                center: .bottomLeading,
                startRadius: 20,
                endRadius: 340
            )
            .offset(x: -120, y: 240)
        }
        .ignoresSafeArea()
    }

    private var exitBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Label("Back", systemImage: "chevron.left")
                    .font(.system(size: 13, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    .padding(.horizontal, 13)
                    .frame(height: 38)
                    .background(Capsule(style: .continuous).fill(ProtocolTrackerTheme.card.opacity(0.96)))
                    .overlay(Capsule(style: .continuous).stroke(ProtocolTrackerTheme.borderStrong, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to main app")

            Spacer()

            PeptideSourcesButton()
        }
        .padding(.horizontal, 22)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(ProtocolTrackerTheme.background.opacity(0.92))
    }

    private var tabBar: some View {
        ProtocolTrackerSlidingPill(
            items: ProtocolTrackerTab.allCases,
            selection: $selectedTab,
            title: \.title,
            symbol: \.symbol,
            collapsesUnselectedTitles: true
        )
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(Capsule(style: .continuous).fill(ProtocolTrackerTheme.card.opacity(0.8)))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(ProtocolTrackerTheme.borderStrong, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.45), radius: 24, x: 0, y: 12)
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }
}

#Preview {
    NavigationStack {
        ProtocolTrackerRootView()
    }
}
