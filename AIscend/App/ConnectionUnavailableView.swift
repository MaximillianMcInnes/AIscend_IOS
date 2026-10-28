//
//  ConnectionUnavailableView.swift
//  AIscend
//

import SwiftUI

struct ConnectionUnavailableView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let status: NetworkConnectionStatus
    let onDismiss: () -> Void

    @State private var contentIsVisible = false
    @State private var auraDrifts = false

    var body: some View {
        GeometryReader { geometry in
            let isCompactHeight = geometry.size.height < 720
            let symbolDiameter: CGFloat = isCompactHeight ? 164 : 210

            ZStack {
                LinearGradient(
                    colors: [
                        AIscendTheme.Colors.appBackground,
                        Color(hex: "130627"),
                        AIscendTheme.Colors.canvasBottom
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                ambientBackground(size: geometry.size)

                VStack(spacing: 0) {
                    HStack {
                        Spacer()

                        Button(action: dismiss) {
                            Image(systemName: "xmark")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .frame(width: 52, height: 52)
                                .background(.ultraThinMaterial, in: Circle())
                                .overlay(
                                    Circle()
                                        .stroke(AIscendTheme.Colors.borderStrong, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .contentShape(Circle())
                        .accessibilityLabel("Dismiss connection notice")
                        .accessibilityHint("Continue using saved content")
                        .accessibilityIdentifier("connection-unavailable-close")
                    }

                    Spacer(minLength: isCompactHeight ? 8 : 24)

                    connectionSymbol(diameter: symbolDiameter)

                    Text(status == .offline ? "YOU'RE OFFLINE" : "CONNECTION LIMITED")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .tracking(1.8)
                        .foregroundStyle(statusTint)
                        .padding(.top, isCompactHeight ? 20 : 34)

                    Text(status == .offline ? "No connection right now" : "Your connection is limited")
                        .font(.system(size: isCompactHeight ? 30 : 36, weight: .black, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.78)
                        .padding(.top, 12)

                    Text(message)
                        .font(.system(size: 17, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(5)
                        .padding(.top, isCompactHeight ? 12 : 16)
                        .frame(maxWidth: 390)

                    HStack(spacing: 10) {
                        Image(systemName: "internaldrive.fill")
                            .font(.system(size: 14, weight: .bold))

                        Text("Saved information remains available")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(AIscendTheme.Colors.accentMint)
                    .padding(.horizontal, 18)
                    .frame(height: 48)
                    .background(
                        Capsule(style: .continuous)
                            .fill(AIscendTheme.Colors.accentMint.opacity(0.10))
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(AIscendTheme.Colors.accentMint.opacity(0.22), lineWidth: 1)
                    )
                    .padding(.top, isCompactHeight ? 18 : 28)

                    Spacer(minLength: isCompactHeight ? 16 : 40)

                    Text("We’ll reconnect automatically")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .padding(.bottom, max(geometry.safeAreaInsets.bottom, 18))
                }
                .padding(.horizontal, 24)
                .padding(.top, max(geometry.safeAreaInsets.top + 8, 18))
                .opacity(contentIsVisible ? 1 : 0)
                .offset(y: contentIsVisible || reduceMotion ? 0 : 20)
            }
        }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("connection-unavailable-screen")
        .onAppear(perform: reveal)
    }

    private var message: String {
        switch status {
        case .offline:
            "Uploads and the latest information are unavailable until your internet connection returns."
        case .limited:
            "Uploads and the latest information may not load reliably on this connection."
        case .checking, .online:
            "Your connection is available."
        }
    }

    private var statusTint: Color {
        status == .offline ? AIscendTheme.Colors.error : AIscendTheme.Colors.warning
    }

    private func connectionSymbol(diameter: CGFloat) -> some View {
        ZStack {
            Circle()
                .fill(statusTint.opacity(0.10))
                .frame(width: diameter, height: diameter)

            Circle()
                .stroke(statusTint.opacity(0.22), lineWidth: 1)
                .frame(width: diameter * 0.85, height: diameter * 0.85)

            Image(systemName: "wifi")
                .font(.system(size: diameter * 0.44, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)

            Capsule(style: .continuous)
                .fill(statusTint)
                .frame(width: diameter * 0.60, height: max(diameter * 0.055, 9))
                .rotationEffect(.degrees(-45))
                .shadow(color: statusTint.opacity(0.55), radius: 12)
        }
        .scaleEffect(contentIsVisible ? 1 : 0.88)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(status == .offline ? "Wi-Fi unavailable" : "Wi-Fi connection limited")
    }

    private func ambientBackground(size: CGSize) -> some View {
        ZStack {
            Circle()
                .fill(AIscendTheme.Colors.accentPrimary.opacity(0.22))
                .frame(width: min(size.width * 0.82, 360), height: min(size.width * 0.82, 360))
                .blur(radius: 70)
                .offset(x: auraDrifts ? size.width * 0.32 : size.width * 0.20, y: -size.height * 0.34)

            Circle()
                .fill(statusTint.opacity(0.13))
                .frame(width: min(size.width * 0.72, 320), height: min(size.width * 0.72, 320))
                .blur(radius: 76)
                .offset(x: auraDrifts ? -size.width * 0.34 : -size.width * 0.20, y: size.height * 0.34)
        }
        .allowsHitTesting(false)
    }

    private func reveal() {
        if reduceMotion {
            contentIsVisible = true
            auraDrifts = true
            return
        }

        withAnimation(.spring(response: 0.52, dampingFraction: 0.86)) {
            contentIsVisible = true
        }
        withAnimation(.easeInOut(duration: 4.4).repeatForever(autoreverses: true)) {
            auraDrifts = true
        }
    }

    private func dismiss() {
        if reduceMotion {
            onDismiss()
        } else {
            withAnimation(.smooth(duration: 0.26)) {
                onDismiss()
            }
        }
    }
}

#Preview("Offline") {
    ConnectionUnavailableView(status: .offline, onDismiss: {})
}

#Preview("Limited") {
    ConnectionUnavailableView(status: .limited, onDismiss: {})
}
