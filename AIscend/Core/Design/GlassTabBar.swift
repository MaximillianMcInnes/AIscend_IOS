import SwiftUI

enum MainTabBarStyle {
    static let accent = AIscendTheme.Colors.accentGlow
    // Near-opaque, so list text never shows through the bar.
    static let bgTop = Color(hex: "241A42").opacity(0.97)
    static let bgBottom = Color(hex: "180F30").opacity(0.98)
    static let iconIdle = AIscendTheme.Colors.textMuted
    static let textIdle = AIscendTheme.Colors.textMuted
    static let cornerRadius: CGFloat = 28
}

struct GlassTabBar: View {
    let selectedTab: MainTabDestination
    let usesQuickFadeSelection: Bool
    let namespace: Namespace.ID
    let bottomInset: CGFloat
    let onSelect: (MainTabDestination) -> Void

    var body: some View {
        HStack(spacing: 8) {
            tabItem(.home)
            tabItem(.routine)
            tabItem(.scan)
            tabItem(.chat)
            tabItem(.more)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        // Shadows go on the bar shape only: on the whole row they re-shadowed the scan
        // button's glow and re-rendered it on every selection frame, so it flickered.
        .background(
            tabBarBackground
                .shadow(color: Color.black.opacity(0.48), radius: 24, x: 0, y: 12)
                .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.08), radius: 20, x: 0, y: 0)
        )
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        // Room for the raised scan button, so scrolled content ends above it, not under it.
        .padding(.top, GlassTabBarItem.scanLift)
        .padding(.bottom, 4)
        .animation(
            usesQuickFadeSelection ? .easeOut(duration: 0.18) : .spring(response: 0.34, dampingFraction: 0.86),
            value: selectedTab
        )
    }

    private var tabBarBackground: some View {
        RoundedRectangle(cornerRadius: MainTabBarStyle.cornerRadius, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        MainTabBarStyle.bgTop,
                        MainTabBarStyle.bgBottom
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: MainTabBarStyle.cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .opacity(0.18)
            )
            .overlay(
                RoundedRectangle(cornerRadius: MainTabBarStyle.cornerRadius, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.borderStrong,
                                AIscendTheme.Colors.accentGlow.opacity(0.22),
                                AIscendTheme.Colors.borderSubtle
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: AIscendTheme.Stroke.thin
                    )
            )
    }

    private func tabItem(_ tab: MainTabDestination) -> some View {
        GlassTabBarItem(
            tab: tab,
            isSelected: selectedTab == tab,
            usesQuickFadeSelection: usesQuickFadeSelection,
            namespace: namespace,
            onTap: { onSelect(tab) }
        )
        .anchorPreference(key: CendiAppTour.TabAnchors.self, value: .bounds) { [tab: $0] }
        // The sliding selection pill (Routine <-> Chat) passes under the raised scan button, not over it.
        .zIndex(tab == .scan ? 1 : 0)
    }
}
