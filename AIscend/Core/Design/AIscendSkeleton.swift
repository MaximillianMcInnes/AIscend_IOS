//
//  AIscendSkeleton.swift
//  AIscend
//

import SwiftUI

/// A layout-preserving loading surface used while remote content is unavailable.
/// The shimmer automatically becomes a static placeholder when Reduce Motion is enabled.
struct AIscendSkeletonBlock: View {
    var cornerRadius: CGFloat = AIscendTheme.Radius.small
    var fillOpacity: Double = 0.085

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shimmerPosition: CGFloat = -1.25

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(Color.white.opacity(fillOpacity))
            .overlay {
                if !reduceMotion {
                    GeometryReader { geometry in
                        LinearGradient(
                            colors: [
                                .clear,
                                Color.white.opacity(0.19),
                                .clear
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: max(geometry.size.width * 0.72, 56))
                        .offset(x: geometry.size.width * shimmerPosition)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                }
            }
            .onAppear(perform: startShimmerIfNeeded)
            .accessibilityHidden(true)
    }

    private func startShimmerIfNeeded() {
        guard !reduceMotion else {
            shimmerPosition = 0
            return
        }

        shimmerPosition = -1.25
        withAnimation(.linear(duration: 1.25).repeatForever(autoreverses: false)) {
            shimmerPosition = 1.25
        }
    }
}

struct AIscendSkeletonLine: View {
    var width: CGFloat? = nil
    var height: CGFloat = 12

    var body: some View {
        AIscendSkeletonBlock(cornerRadius: height / 2)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
            .frame(width: width, height: height)
    }
}

struct AIscendSkeletonCard<Content: View>: View {
    var cornerRadius: CGFloat = AIscendTheme.Radius.large
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(AIscendTheme.Spacing.large)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.surfaceGlass.opacity(0.94),
                                AIscendTheme.Colors.surfaceMuted.opacity(0.90)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
            )
    }
}

struct AIscendSkeletonRows: View {
    var count = 4
    var rowHeight: CGFloat = 76

    var body: some View {
        LazyVStack(spacing: AIscendTheme.Spacing.small) {
            ForEach(0..<max(count, 1), id: \.self) { index in
                HStack(spacing: AIscendTheme.Spacing.medium) {
                    AIscendSkeletonBlock(cornerRadius: AIscendTheme.Radius.medium)
                        .frame(width: rowHeight, height: rowHeight)

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        AIscendSkeletonLine(width: index.isMultiple(of: 2) ? 154 : 188, height: 15)
                        AIscendSkeletonLine(height: 11)
                        AIscendSkeletonLine(width: 112, height: 10)
                    }
                }
                .padding(AIscendTheme.Spacing.medium)
                .background(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                        .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.78))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                        .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                )
            }
        }
    }
}
