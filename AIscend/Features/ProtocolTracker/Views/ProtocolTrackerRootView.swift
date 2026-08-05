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
        case .dashboard: "Dashboard"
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

                selectedContent
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        tabBar
                    }
                    .safeAreaInset(edge: .top, spacing: 0) {
                        exitBar
                    }
            }
            .toolbar(.hidden, for: .navigationBar)
            .accessibilityIdentifier("protocol-tracker-root")
        }
        .task(id: authenticatedUserID) {
            service.updatePremiumAccess(premiumAccessManager.isPremium)
            stackStore.applyUserID(authenticatedUserID ?? "local-user")
            await service.applyAuthenticatedUserID(authenticatedUserID, displayName: userDisplayName)
        }
        .onChange(of: userDisplayName) { _, displayName in
            service.applySessionDisplayName(displayName)
        }
        .onChange(of: premiumAccessManager.isPremium) { _, isPremium in
            service.updatePremiumAccess(isPremium)
        }
    }

    @ViewBuilder
    private var selectedContent: some View {
        switch selectedTab {
        case .dashboard:
            ProtocolDashboardView(
                service: service,
                stackStore: stackStore,
                notificationManager: notificationManager,
                onAddPeptides: showAddPeptides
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
        }
        .padding(.horizontal, 22)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(ProtocolTrackerTheme.background.opacity(0.92))
    }

    private var tabBar: some View {
        HStack(spacing: 8) {
            ForEach(ProtocolTrackerTab.allCases) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    Image(systemName: tab.symbol)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(selectedTab == tab ? ProtocolTrackerTheme.textPrimary : ProtocolTrackerTheme.textSecondary)
                        .frame(width: 52, height: 42)
                        .background(
                            Capsule(style: .continuous)
                                .fill(selectedTab == tab ? Color.white.opacity(0.08) : Color.clear)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(selectedTab == tab ? ProtocolTrackerTheme.borderStrong : .clear, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(ProtocolTrackerTheme.card.opacity(0.96))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(ProtocolTrackerTheme.borderStrong, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.45), radius: 24, x: 0, y: 12)
        .padding(.horizontal, 22)
        .padding(.bottom, 12)
    }
}

#Preview {
    NavigationStack {
        ProtocolTrackerRootView()
    }
}
