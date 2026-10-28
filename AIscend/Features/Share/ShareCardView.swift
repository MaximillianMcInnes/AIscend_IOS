//
//  ShareCardView.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import SwiftUI
import UIKit

struct AIScendShareCardView: View {
    let payload: AIScendSharePayload
    let template: AIScendShareTemplate
    let privacyMode: AIScendSharePrivacyMode
    var aspectRatio: AIScendShareAspectRatio = .feed

    private var metrics: [AIScendShareMetric] {
        payload.displayedMetrics(for: privacyMode)
    }

    private var identityLine: String? {
        payload.displayedIdentity(for: privacyMode)
    }

    private var heroValue: String {
        payload.displayedHeroValue(for: privacyMode)
    }

    private var heroSuffix: String? {
        payload.displayedHeroSuffix(for: privacyMode)
    }

    private var frontPhotoSource: ScanPhotoSource {
        ScanPhotoSource(rawValue: payload.frontImageRawValue)
    }

    private var sidePhotoSource: ScanPhotoSource {
        ScanPhotoSource(rawValue: payload.sideImageRawValue)
    }

    private var showsPhotoResultCard: Bool {
        payload.contentType == .scanResult
            && (frontPhotoSource.hasImageSource || sidePhotoSource.hasImageSource)
    }

    @ViewBuilder
    var body: some View {
        if showsPhotoResultCard {
            photoResultCard
        } else {
            standardCard
        }
    }

    private var standardCard: some View {
        ZStack {
            background

            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .fill(Color.white.opacity(0.02))
                .overlay(
                    RoundedRectangle(cornerRadius: 34, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    AIscendTheme.Colors.borderStrong,
                                    accentColor.opacity(0.32),
                                    AIscendTheme.Colors.borderSubtle
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )
                .padding(14)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                header

                switch template {
                case .obsidian:
                    obsidianBody
                case .precision:
                    precisionBody
                case .signal:
                    signalBody
                }

                Spacer(minLength: 0)

                footer
            }
            .padding(28)
        }
        .aspectRatio(aspectRatio.ratio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 38, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 38, style: .continuous)
                .stroke(Color.white.opacity(0.04), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.30), radius: 30, x: 0, y: 18)
        .shadow(color: accentColor.opacity(0.18), radius: 28, x: 0, y: 0)
    }

    private var photoResultCard: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(hex: "11021D"),
                    Color(hex: "23083A"),
                    Color(hex: "09020E")
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: 0) {
                Spacer(minLength: 0)

                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [
                                .clear,
                                Color(hex: "7F37FF").opacity(0.28),
                                Color(hex: "E000C9").opacity(0.26)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(height: 210)
                    .blur(radius: 34)
            }

            VStack(spacing: 22) {
                HStack(spacing: 14) {
                    AIScendSharePhotoTile(
                        source: frontPhotoSource,
                        fallbackSymbol: "face.smiling"
                    )

                    AIScendSharePhotoTile(
                        source: sidePhotoSource,
                        fallbackSymbol: "person.crop.square"
                    )
                }
                .frame(maxHeight: .infinity)

                AIScendShareWatermarkPill()
                    .padding(.horizontal, 52)
            }
            .padding(.horizontal, 30)
            .padding(.top, 26)
            .padding(.bottom, 32)
        }
        .aspectRatio(aspectRatio.ratio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 38, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 38, style: .continuous)
                .stroke(Color(hex: "A936FF").opacity(0.28), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.34), radius: 32, x: 0, y: 18)
        .shadow(color: Color(hex: "C000FF").opacity(0.22), radius: 34, x: 0, y: 0)
    }

    private var background: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(hex: "090B10"),
                    Color(hex: "10131A"),
                    Color(hex: "0B0E13")
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RoundedRectangle(cornerRadius: 38, style: .continuous)
                .fill(.ultraThinMaterial)
                .opacity(0.06)

            Circle()
                .fill(accentColor.opacity(0.22))
                .frame(width: 260, height: 260)
                .blur(radius: 44)
                .offset(x: 126, y: -190)

            Circle()
                .fill(Color.white.opacity(0.06))
                .frame(width: 180, height: 180)
                .blur(radius: 26)
                .offset(x: -150, y: -220)

            Circle()
                .fill(accentColor.opacity(0.12))
                .frame(width: 220, height: 220)
                .blur(radius: 36)
                .offset(x: -160, y: 260)

            LinearGradient(
                colors: [
                    .clear,
                    Color.black.opacity(0.16),
                    Color.black.opacity(0.34)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    AIscendBadge(
                        title: payload.eyebrow,
                        symbol: payload.symbol,
                        style: .accent
                    )

                    AIscendBadge(
                        title: privacyMode.title,
                        symbol: privacyMode == .named ? "person.crop.circle" : "lock.fill",
                        style: .subtle
                    )
                }

                if let identityLine {
                    Text(identityLine)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                }
            }

            Spacer(minLength: 0)

            AIscendBrandMark(size: 36, showsWordmark: false)
        }
    }

    private var obsidianBody: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            heroCluster(alignment: .leading)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Text(payload.title)
                    .font(.system(size: 34, weight: .bold, design: .default))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(payload.subtitle)
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let distribution = payload.distribution {
                AIScendShareDistributionChart(distribution: distribution, accent: payload.accent)
            }

            if let callout = payload.callout {
                AIScendShareCallout(text: callout, accent: payload.accent)
            }

            AIScendShareMetricGrid(metrics: metrics, accent: payload.accent)
        }
    }

    private var precisionBody: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.mediumLarge) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text(payload.title)
                        .font(.system(size: 28, weight: .bold, design: .default))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)

                    Text(payload.supportingLine)
                        .aiscendTextStyle(.cardTitle, color: accentColor)

                    Text(payload.subtitle)
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                }

                Spacer(minLength: 0)

                AIScendShareHeroPlate(
                    heroValue: heroValue,
                    heroSuffix: heroSuffix,
                    accent: payload.accent
                )
                .frame(width: 160, height: 188)
            }

            if let distribution = payload.distribution {
                AIScendShareDistributionChart(distribution: distribution, accent: payload.accent)
            }

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(metrics) { metric in
                    AIScendShareMetricRow(metric: metric, accent: payload.accent)
                }
            }

            if let callout = payload.callout {
                AIScendShareCallout(text: callout, accent: payload.accent)
            }
        }
    }

    private var signalBody: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            Text(payload.title.uppercased())
                .aiscendTextStyle(.eyebrow, color: accentColor)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                heroCluster(alignment: .leading)

                Text(payload.subtitle)
                    .font(.system(size: 24, weight: .semibold, design: .default))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(payload.supportingLine)
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !metrics.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        ForEach(metrics) { metric in
                            AIScendShareMetricCapsule(metric: metric, accent: payload.accent)
                        }
                    }

                    VStack(spacing: AIscendTheme.Spacing.small) {
                        ForEach(metrics) { metric in
                            AIScendShareMetricCapsule(metric: metric, accent: payload.accent)
                        }
                    }
                }
            }

            if let callout = payload.callout {
                AIScendShareCallout(text: callout, accent: payload.accent)
            }
        }
    }

    private var footer: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(payload.footer)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                // Every card tells the viewer how to get their own score.
                Text("Get your score · AIscend on the App Store")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }

            Spacer(minLength: 0)

            // Static render: share cards go through ImageRenderer.
            AIscendMascot(mood: .happy, size: 54, tint: accentColor, animated: false)
                .accessibilityHidden(true)
        }
    }

    private func heroCluster(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: AIscendTheme.Spacing.small) {
            Text(heroValue)
                .font(.system(size: heroFontSize, weight: .bold, design: .default))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            if let heroSuffix, !heroSuffix.isEmpty {
                Text(heroSuffix.uppercased())
                    .aiscendTextStyle(.caption, color: accentColor)
            }
        }
    }

    private var accentColor: Color {
        payload.accent.tint
    }

    private var heroFontSize: CGFloat {
        switch template {
        case .obsidian:
            94
        case .precision:
            72
        case .signal:
            80
        }
    }
}

struct AIScendShareEntryButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    init(
        title: String = "Share",
        symbol: String = "square.and.arrow.up",
        action: @escaping () -> Void
    ) {
        self.title = title
        self.symbol = symbol
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))

                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, AIscendTheme.Spacing.small)
            .padding(.vertical, AIscendTheme.Spacing.xSmall)
            .background(
                Capsule(style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.88))
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

struct AIScendShareEntryActions: View {
    let onSave: () -> Void
    let onShare: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            AIScendShareEntryButton(
                title: "Save",
                symbol: "arrow.down.to.line",
                action: onSave
            )

            AIScendShareEntryButton(
                title: "Share",
                action: onShare
            )
        }
    }
}

private struct AIScendSharePhotoTile: View {
    let source: ScanPhotoSource
    let fallbackSymbol: String

    private var localImage: UIImage? {
        guard let url = source.localURL else {
            return nil
        }

        return UIImage(contentsOfFile: url.path)
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color.black.opacity(0.58))

            photoContent

            LinearGradient(
                colors: [
                    .clear,
                    Color(hex: "1E0331").opacity(0.12),
                    Color(hex: "C000FF").opacity(0.26)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    @ViewBuilder
    private var photoContent: some View {
        if let localImage {
            Image(uiImage: localImage)
                .resizable()
                .scaledToFill()
        } else if let remoteURL = source.remoteURL {
            AsyncImage(url: remoteURL) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                case .failure:
                    placeholder
                case .empty:
                    placeholder
                        .overlay {
                            SwiftUI.ProgressView()
                                .tint(AIscendTheme.Colors.accentGlow)
                        }
                @unknown default:
                    placeholder
                }
            }
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(hex: "1B1227"),
                    Color(hex: "090711")
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Image(systemName: fallbackSymbol)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
    }
}

private struct AIScendShareWatermarkPill: View {
    var body: some View {
        HStack(spacing: 14) {
            AIscendMascot(mood: .happy, size: 44, animated: false)

            Text("GET YOUR SCORE · AISCEND")
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.62)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(
            Capsule(style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hex: "8F20FF"),
                            Color(hex: "D300D6"),
                            Color(hex: "A018FF")
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(Color.white.opacity(0.24), lineWidth: 1.5)
        )
        .shadow(color: Color(hex: "D000FF").opacity(0.44), radius: 18, x: 0, y: 0)
        .shadow(color: Color.black.opacity(0.32), radius: 18, x: 0, y: 12)
    }
}

private struct AIScendShareHeroPlate: View {
    let heroValue: String
    let heroSuffix: String?
    let accent: RoutineAccent

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.06),
                            Color.black.opacity(0.18)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(accent.tint.opacity(0.26), lineWidth: 1)

            Circle()
                .fill(accent.tint.opacity(0.18))
                .frame(width: 110, height: 110)
                .blur(radius: 20)

            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                Text(heroValue)
                    .font(.system(size: 46, weight: .bold, design: .default))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .minimumScaleFactor(0.7)

                if let heroSuffix, !heroSuffix.isEmpty {
                    Text(heroSuffix.uppercased())
                        .aiscendTextStyle(.caption, color: accent.tint)
                }
            }
        }
    }
}

private struct AIScendShareDistributionChart: View {
    let distribution: AIScendShareDistribution
    let accent: RoutineAccent

    private var markerProgress: CGFloat {
        CGFloat(min(max(distribution.percentile / 100.0, 0.04), 0.96))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            GeometryReader { geometry in
                let size = geometry.size
                let markerX = size.width * markerProgress

                ZStack {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(hex: "20063E"),
                                    Color(hex: "140126"),
                                    Color(hex: "09030F")
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )

                    AIScendShareDistributionFill()
                        .fill(
                            LinearGradient(
                                colors: [accent.tint.opacity(0.36), .clear],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                    AIScendShareDistributionLine()
                        .stroke(
                            LinearGradient(
                                colors: [accent.tint, AIscendTheme.Colors.accentGlow],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
                        )

                    Rectangle()
                        .fill(AIscendTheme.Colors.textPrimary.opacity(0.82))
                        .frame(width: 2)
                        .position(x: markerX, y: size.height / 2)

                    Text(distribution.topPercentLabel)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .padding(.horizontal, AIscendTheme.Spacing.xSmall)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.black.opacity(0.44))
                        )
                        .position(
                            x: min(max(markerX, 46), size.width - 46),
                            y: 16
                        )
                }
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(accent.tint.opacity(0.24), lineWidth: 1)
                )
            }
            .frame(height: 150)

            Text("Illustrative distribution // \(distribution.tierLabel) band")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "Illustrative distribution, simulated top \(distribution.topPercentLabel) placement in the \(distribution.tierLabel) band."
        )
    }
}

private struct AIScendShareDistributionLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            for index in 0...120 {
                let t = CGFloat(index) / 120
                let x = rect.minX + t * rect.width
                let normalized = Double((t - 0.5) * 4.8)
                let gaussian = CGFloat(exp(-0.5 * normalized * normalized))
                let y = rect.maxY - rect.height * (0.08 + 0.80 * gaussian)

                if index == 0 {
                    path.move(to: CGPoint(x: x, y: y))
                } else {
                    path.addLine(to: CGPoint(x: x, y: y))
                }
            }
        }
    }
}

private struct AIScendShareDistributionFill: Shape {
    func path(in rect: CGRect) -> Path {
        var path = AIScendShareDistributionLine().path(in: rect)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct AIScendShareMetricGrid: View {
    let metrics: [AIScendShareMetric]
    let accent: RoutineAccent

    private let columns = [
        GridItem(.flexible(), spacing: AIscendTheme.Spacing.small),
        GridItem(.flexible(), spacing: AIscendTheme.Spacing.small)
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: AIscendTheme.Spacing.small) {
            ForEach(metrics) { metric in
                AIScendShareMetricCard(metric: metric, accent: accent)
            }
        }
    }
}

private struct AIScendShareMetricCard: View {
    let metric: AIScendShareMetric
    let accent: RoutineAccent

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
            Text(metric.title)
                .aiscendTextStyle(.caption, color: accent.tint)

            Text(metric.value)
                .aiscendTextStyle(.cardTitle)
                .lineLimit(2)
                .minimumScaleFactor(0.8)

            Text(metric.detail)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(Color.white.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct AIScendShareMetricRow: View {
    let metric: AIScendShareMetric
    let accent: RoutineAccent

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            Circle()
                .fill(accent.tint.opacity(0.18))
                .overlay(
                    Circle()
                        .stroke(accent.tint.opacity(0.34), lineWidth: 1)
                )
                .frame(width: 34, height: 34)
                .overlay(
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                )

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(metric.title)
                        .aiscendTextStyle(.caption, color: accent.tint)

                    Spacer(minLength: 0)

                    Text(metric.value)
                        .aiscendTextStyle(.cardTitle)
                        .multilineTextAlignment(.trailing)
                }

                Text(metric.detail)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(Color.white.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct AIScendShareMetricCapsule: View {
    let metric: AIScendShareMetric
    let accent: RoutineAccent

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(metric.value)
                .aiscendTextStyle(.cardTitle)

            Text(metric.title)
                .aiscendTextStyle(.caption, color: accent.tint)
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Capsule(style: .continuous)
                .fill(Color.white.opacity(0.04))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct AIScendShareCallout: View {
    let text: String
    let accent: RoutineAccent

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: "sparkles")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(accent.tint)
                .padding(.top, 3)

            Text(text)
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(accent.tint.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(accent.tint.opacity(0.22), lineWidth: 1)
        )
    }
}

#Preview("Share Card") {
    ZStack {
        AIscendBackdrop()

        AIScendShareCardView(
            payload: .scanResult(from: .previewPremium, identityLine: "premium@aiscend.app"),
            template: .obsidian,
            privacyMode: .privateMode
        )
        .padding(24)
    }
    .preferredColorScheme(.dark)
}
