//
//  ResultsAuroraPanel.swift
//  AIscend
//

import SwiftUI

struct ResultsAuroraPanel<Content: View>: View {
    enum Intensity: Equatable {
        case standard
        case hero
        case quiet
    }

    let intensity: Intensity
    let cornerRadius: CGFloat
    private let content: Content

    init(
        intensity: Intensity = .standard,
        cornerRadius: CGFloat = 30,
        @ViewBuilder content: () -> Content
    ) {
        self.intensity = intensity
        self.cornerRadius = cornerRadius
        self.content = content()
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AIscendTheme.Spacing.mediumLarge)
            .background(
                // Performance: shadows are drawn from the panel shape, not the
                // composited content, so scrolling never re-renders the text and
                // rings offscreen just to cast a shadow.
                shape
                    .fill(Color(hex: "140B2A"))
                    .shadow(color: Color.black.opacity(shadowOpacity), radius: shadowRadius, x: 0, y: 16)
                    .shadow(color: glowColor, radius: glowRadius, x: 0, y: 0)
            )
            .background(panelBackground.clipShape(shape))
            .overlay(shape.stroke(borderGradient, lineWidth: 1))
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    private var shadowOpacity: Double {
        switch intensity {
        case .hero:
            0.34
        case .standard:
            0.26
        case .quiet:
            0.18
        }
    }

    private var shadowRadius: CGFloat {
        switch intensity {
        case .hero:
            28
        case .standard:
            22
        case .quiet:
            16
        }
    }

    private var glowRadius: CGFloat {
        switch intensity {
        case .hero:
            30
        case .standard:
            20
        case .quiet:
            10
        }
    }

    private var glowColor: Color {
        switch intensity {
        case .hero:
            AIscendTheme.Colors.accentGlow.opacity(0.18)
        case .standard:
            AIscendTheme.Colors.accentPrimary.opacity(0.10)
        case .quiet:
            .clear
        }
    }

    private var borderGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(0.16),
                AIscendTheme.Colors.accentGlow.opacity(intensity == .quiet ? 0.12 : 0.28),
                Color.white.opacity(0.08)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var panelBackground: some View {
        // Radial gradients instead of blurred circles + material: same glow, but
        // no per-frame blur passes while the results pages scroll and swipe.
        ZStack {
            LinearGradient(
                colors: [
                    Color.white.opacity(intensity == .hero ? 0.065 : 0.045),
                    AIscendTheme.Colors.surfaceGlass.opacity(intensity == .quiet ? 0.40 : 0.58),
                    Color(hex: "140B2A").opacity(0.96)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if intensity != .quiet {
                RadialGradient(
                    colors: [
                        AIscendTheme.Colors.accentGlow.opacity(intensity == .hero ? 0.16 : 0.10),
                        .clear
                    ],
                    center: .topTrailing,
                    startRadius: 0,
                    endRadius: 200
                )

                RadialGradient(
                    colors: [
                        Color(hex: "E858FF").opacity(intensity == .hero ? 0.08 : 0.05),
                        .clear
                    ],
                    center: .bottomLeading,
                    startRadius: 0,
                    endRadius: 170
                )
            }
        }
    }
}
