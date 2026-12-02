import SwiftUI

struct GlassTabBarItem: View {
    let tab: MainTabDestination
    let isSelected: Bool
    let usesQuickFadeSelection: Bool
    let namespace: Namespace.ID
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            Group {
                if tab == .scan {
                    scanItem
                } else {
                    standardItem
                }
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityLabel(label(for: tab))
        .accessibilityHint(tab == .scan ? "Start a face scan or look back at past scans" : "")
    }

    private var standardItem: some View {
        ZStack {
            if isSelected {
                selectionHighlight
            }

            VStack(spacing: 4) {
                Image(systemName: iconName(for: tab))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(
                        isSelected
                        ? AnyShapeStyle(MainTabBarStyle.accent)
                        : AnyShapeStyle(MainTabBarStyle.iconIdle)
                    )
                    .scaleEffect(isSelected ? 1.08 : 1)

                Text(label(for: tab))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(
                        isSelected
                        ? AnyShapeStyle(AIscendTheme.Colors.textPrimary)
                        : AnyShapeStyle(MainTabBarStyle.textIdle)
                    )
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 56)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 56)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var selectionHighlight: some View {
        let highlight = Capsule(style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        AIscendTheme.Colors.accentPrimary.opacity(0.24),
                        AIscendTheme.Colors.accentDeep.opacity(0.24)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(
                        AIscendTheme.Colors.accentGlow.opacity(0.28),
                        lineWidth: 1
                    )
            )
            .frame(height: 56)

        if usesQuickFadeSelection {
            highlight
                .transition(.opacity)
        } else {
            highlight
                .matchedGeometryEffect(id: "tab-highlight", in: namespace)
        }
    }

    /// The classic floating center button: bigger than the bar and raised above it, with a
    /// canvas-coloured ring so it reads as sitting on top. The circle itself is the tap target.
    private var scanItem: some View {
        ZStack {
            // A steady glow: fixed values, drawn from the plain circle, never animated with selection.
            Circle()
                .fill(AIscendTheme.Colors.accentPrimary)
                .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.5), radius: 18, x: 0, y: 6)

            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.accentGlow.opacity(isSelected ? 0.95 : 0.82),
                            AIscendTheme.Colors.accentSoft,
                            AIscendTheme.Colors.accentPrimary
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Circle()
                .fill(Color.white.opacity(isSelected ? 0.10 : 0.06))
                .padding(1)

            Image(systemName: iconName(for: tab))
                .font(.system(size: 28, weight: .black))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
        }
        .frame(width: Self.scanDiameter, height: Self.scanDiameter)
        .overlay(Circle().stroke(AIscendTheme.Colors.canvasBottom, lineWidth: 5))
        .contentShape(Circle())
        .scaleEffect(isSelected ? 1.04 : 1)
        .offset(y: -Self.scanLift)
        .frame(maxWidth: .infinity)
        .frame(height: 56)
    }

    static let scanDiameter: CGFloat = 72
    /// How far the scan button rises above the bar's centre line.
    static let scanLift: CGFloat = 14

    private func label(for tab: MainTabDestination) -> String {
        switch tab {
        case .home:
            return "Home"
        case .routine:
            return "Routine"
        case .scan:
            return "Scan"
        case .chat:
            return "Chat"
        case .more:
            return "More"
        }
    }

    private func iconName(for tab: MainTabDestination) -> String {
        switch tab {
        case .home:
            return isSelected ? "house.fill" : "house"
        case .routine:
            return isSelected ? "square.grid.2x2.fill" : "square.grid.2x2"
        case .scan:
            return "viewfinder"
        case .chat:
            return isSelected ? "bubble.left.fill" : "bubble.left"
        case .more:
            return isSelected ? "ellipsis.circle.fill" : "ellipsis.circle"
        }
    }
}
