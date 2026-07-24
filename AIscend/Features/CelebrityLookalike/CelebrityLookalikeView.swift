//
//  CelebrityLookalikeView.swift
//  AIscend
//
//  Created by Codex on 7/3/26.
//

import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

struct CelebrityLookalikeView: View {
    @State private var snapshot = CelebrityLookalikeSnapshot.placeholder
    @State private var selectedRecord: PersistedScanRecord?
    @State private var archive: [PersistedScanRecord] = []
    @State private var isLoadingScan = true

    private let repository: ScanResultsRepositoryProtocol
    private let onStartScan: () -> Void

    init(
        repository: ScanResultsRepositoryProtocol = ScanResultsRepository(),
        onStartScan: @escaping () -> Void = {}
    ) {
        self.repository = repository
        self.onStartScan = onStartScan
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    AIscendLabCloseButton(label: "Close Celebrity Lookalike")
                    heroCard
                    emptyArchiveCard
                    scanSourceCard
                    matchesSection
                    inspirationSection
                    disclaimerCard
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await loadScanData()
        }
        .onReceive(NotificationCenter.default.publisher(for: .aiscendScanCompleted)) { notification in
            if let record = notification.object as? PersistedScanRecord {
                apply(record: record, archive: archive)
            }

            Task {
                await loadScanData()
            }
        }
    }

    private var heroCard: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        AIscendBadge(
                            title: snapshot.sourceLabel,
                            symbol: snapshot.isPlaceholder ? "sparkles" : "checkmark.seal.fill",
                            style: .accent
                        )

                        Text("Celebrity Lookalike")
                            .font(.system(size: 34, weight: .bold, design: .default))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .lineLimit(2)

                        Text("Compare a face scan against public style references, then translate the strongest similarities into grooming and aesthetic direction.")
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)

                    CelebritySimilarityGauge(match: snapshot.topMatch)
                }

                CelebrityHeroScanStrip(record: selectedRecord, topMatch: snapshot.topMatch)

                VStack(spacing: AIscendTheme.Spacing.small) {
                    Button(action: onStartScan) {
                        AIscendButtonLabel(title: "Upload or scan face", leadingSymbol: "camera.fill", trailingSymbol: "arrow.up.right")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))

                    if let latest = archive.first {
                        Button {
                            apply(record: latest, archive: archive)
                        } label: {
                            AIscendButtonLabel(title: "Use latest saved scan", leadingSymbol: "photo.on.rectangle", trailingSymbol: nil)
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var emptyArchiveCard: some View {
        if isLoadingScan {
            AIscendLabStatusCard(
                title: "Loading match source",
                detail: "Checking saved face scans before ranking local placeholder references.",
                symbol: "arrow.triangle.2.circlepath",
                accent: .sky,
                isLoading: true
            )
        } else if archive.isEmpty {
            AIscendLabStatusCard(
                title: "No saved face scan yet",
                detail: "The ranked matches below use safe placeholder data. Upload or scan a face to personalize the reference stack.",
                symbol: "person.crop.square",
                accent: .dawn,
                actionTitle: "Upload or scan face",
                action: onStartScan
            )
        }
    }

    private var scanSourceCard: some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                AIscendSectionHeader(
                    eyebrow: "Face scan",
                    title: "Select analysis source",
                    subtitle: snapshot.scanDetail
                )

                if isLoadingScan {
                    CelebritySourceRow(
                        title: "Loading saved scans",
                        subtitle: "Checking the current AIscend scan archive.",
                        symbol: "arrow.triangle.2.circlepath",
                        isSelected: true
                    )
                } else if archive.isEmpty {
                    CelebritySourceRow(
                        title: "No saved scan yet",
                        subtitle: "Start a face scan to create match-ready reference data.",
                        symbol: "person.crop.square",
                        isSelected: true
                    )
                } else {
                    VStack(spacing: AIscendTheme.Spacing.small) {
                        ForEach(Array(archive.prefix(3).enumerated()), id: \.offset) { _, record in
                            Button {
                                apply(record: record, archive: archive)
                            } label: {
                                CelebritySourceRow(
                                    title: sourceTitle(for: record),
                                    subtitle: sourceSubtitle(for: record),
                                    symbol: record == selectedRecord ? "checkmark.circle.fill" : "person.crop.square.fill",
                                    isSelected: record == selectedRecord
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var matchesSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendSectionHeader(
                eyebrow: "Ranked references",
                title: "Top celebrity matches",
                subtitle: "Similarity scores combine facial proportions, face-shape read, colouring direction, and shared visual cues."
            )

            LazyVStack(spacing: AIscendTheme.Spacing.medium) {
                ForEach(snapshot.matches) { match in
                    CelebrityMatchCard(match: match, isFeatured: match.rank == 1)
                }
            }
        }
    }

    private var inspirationSection: some View {
        DashboardGlassCard(tone: .premium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                AIscendSectionHeader(
                    eyebrow: "Style translation",
                    title: "How to use the matches",
                    subtitle: "Pull direction from the strongest overlap without copying the person outright."
                )

                VStack(spacing: AIscendTheme.Spacing.small) {
                    CelebrityActionRow(
                        title: "Lead reference",
                        detail: CelebrityLookalikeMapper.styleRecommendation(for: snapshot.topMatch),
                        symbol: "star.fill",
                        accent: .dawn
                    )
                    CelebrityActionRow(
                        title: "Grooming",
                        detail: "Match hair density, beard edges, and neckline polish to the references with the highest face-shape similarity.",
                        symbol: "mustache.fill",
                        accent: .sky
                    )
                    CelebrityActionRow(
                        title: "Wardrobe palette",
                        detail: "Use colouring similarity to choose contrast, fabric depth, and photo-ready neutral tones.",
                        symbol: "circle.lefthalf.filled",
                        accent: .mint
                    )
                }
            }
        }
    }

    private var disclaimerCard: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: "shield.fill", accent: .sky, size: 42)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Text("Entertainment and style inspiration only")
                    .aiscendTextStyle(.cardTitle)

                Text("Celebrity Lookalike results are not identity verification, biometric confirmation, or a claim that you are the person shown. Use them as a private style and grooming reference.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.muted)
    }

    private func loadScanData() async {
        let loadedArchive = (await repository.loadPersistedArchive())
            .filter(\.isDisplayable)
            .sorted { lhs, rhs in
                (lhs.savedAt ?? .distantPast) > (rhs.savedAt ?? .distantPast)
            }
        let latest: PersistedScanRecord?
        if let firstRecord = loadedArchive.first {
            latest = firstRecord
        } else {
            latest = await repository.loadLatestPersistedResult()
        }

        await MainActor.run {
            archive = loadedArchive
            apply(record: latest, archive: loadedArchive)
            isLoadingScan = false
        }
    }

    private func apply(record: PersistedScanRecord?, archive: [PersistedScanRecord]) {
        selectedRecord = record
        snapshot = CelebrityLookalikeMapper.snapshot(from: record)
        self.archive = archive
    }

    private func sourceTitle(for record: PersistedScanRecord) -> String {
        record.savedAt.map { "Scan from \(Self.sourceDate.string(from: $0))" } ?? "Saved face scan"
    }

    private func sourceSubtitle(for record: PersistedScanRecord) -> String {
        "Overall \(Int(record.overallScore.rounded())) • \(record.accessLevel == .premium ? "Premium" : "Standard") analysis"
    }

    private static let sourceDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}

private struct CelebritySimilarityGauge: View {
    let match: CelebrityLookalikeMatch

    var body: some View {
        ZStack {
            Circle()
                .stroke(AIscendTheme.Colors.surfaceHighlight.opacity(0.65), lineWidth: 8)

            Circle()
                .trim(from: 0, to: CGFloat(match.similarity) / 100)
                .stroke(
                    RoutineAccent.dawn.gradient,
                    style: StrokeStyle(lineWidth: 8, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            VStack(spacing: 0) {
                Text("\(match.similarity)%")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()

                Text(CelebrityLookalikeMapper.similarityLabel(for: match.similarity))
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .frame(width: 92, height: 92)
        .accessibilityLabel("Top match similarity \(match.similarity) percent")
    }
}

private struct CelebrityHeroScanStrip: View {
    let record: PersistedScanRecord?
    let topMatch: CelebrityLookalikeMatch

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            CelebrityScanImagePreview(title: "Your scan", rawValue: record?.meta.frontUrl, symbol: "person.crop.square.fill")

            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 32)

            CelebrityReferencePreview(match: topMatch)
        }
    }
}

private struct CelebrityScanImagePreview: View {
    let title: String
    let rawValue: String?
    let symbol: String

    private var source: ScanPhotoSource {
        ScanPhotoSource(rawValue: rawValue)
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.86))

            if let localURL = source.localURL {
                localImage(url: localURL)
            } else if let remoteURL = source.remoteURL {
                AsyncImage(url: remoteURL) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }

            LinearGradient(
                colors: [.clear, Color.black.opacity(0.62)],
                startPoint: .center,
                endPoint: .bottom
            )

            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                .padding(AIscendTheme.Spacing.small)
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(0.76, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }

    private var placeholder: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)

            Text("Face scan")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            LinearGradient(
                colors: [
                    AIscendTheme.Colors.surfaceInteractive.opacity(0.84),
                    AIscendTheme.Colors.accentDeep.opacity(0.36)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    @ViewBuilder
    private func localImage(url: URL) -> some View {
        #if canImport(UIKit)
        if let image = UIImage(contentsOfFile: url.path) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            placeholder
        }
        #else
        placeholder
        #endif
    }
}

private struct CelebrityReferencePreview: View {
    let match: CelebrityLookalikeMatch

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.accentAmber.opacity(0.36),
                            AIscendTheme.Colors.surfaceInteractive.opacity(0.92),
                            AIscendTheme.Colors.accentPrimary.opacity(0.24)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            VStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: "person.2.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)

                Text("#\(match.rank)")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            LinearGradient(
                colors: [.clear, Color.black.opacity(0.62)],
                startPoint: .center,
                endPoint: .bottom
            )

            Text(match.celebrityName)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.76)
                .padding(AIscendTheme.Spacing.small)
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(0.76, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.accentAmber.opacity(0.24), lineWidth: 1)
        )
    }
}

private struct CelebritySourceRow: View {
    let title: String
    let subtitle: String
    let symbol: String
    let isSelected: Bool

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: symbol, accent: isSelected ? .dawn : .sky, size: 42)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(title)
                    .aiscendTextStyle(.cardTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.76)

                Text(subtitle)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            AIscendBadge(
                title: isSelected ? "Active" : "Select",
                symbol: isSelected ? "checkmark" : "arrow.up.right",
                style: isSelected ? .accent : .subtle
            )
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(isSelected ? AIscendTheme.Colors.surfaceInteractive.opacity(0.92) : AIscendTheme.Colors.surfaceMuted.opacity(0.62))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(isSelected ? AIscendTheme.Colors.accentAmber.opacity(0.30) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct CelebrityMatchCard: View {
    let match: CelebrityLookalikeMatch
    let isFeatured: Bool

    var body: some View {
        DashboardGlassCard(tone: isFeatured ? .premium : .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    AIscendIconOrb(symbol: isFeatured ? "star.fill" : "person.fill", accent: isFeatured ? .dawn : .sky, size: 46)

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                        Text("#\(match.rank) \(match.celebrityName)")
                            .aiscendTextStyle(.cardTitle)
                            .lineLimit(1)
                            .minimumScaleFactor(0.74)

                        Text(CelebrityLookalikeMapper.similarityLabel(for: match.similarity).capitalized)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    }

                    Spacer(minLength: AIscendTheme.Spacing.small)

                    Text("\(match.similarity)%")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .monospacedDigit()
                }

                SwiftUI.ProgressView(value: Double(match.similarity), total: 100)
                    .tint(isFeatured ? AIscendTheme.Colors.accentAmber : AIscendTheme.Colors.accentGlow)
                    .background(AIscendTheme.Colors.surfaceHighlight.opacity(0.36))
                    .clipShape(Capsule(style: .continuous))

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    CelebrityMetricLine(title: "Face shape", value: match.faceShapeSimilarity, symbol: "hexagon.fill")
                    CelebrityMetricLine(title: "Colouring", value: match.colouringSimilarity, symbol: "circle.lefthalf.filled")
                }

                CelebrityTraitWrap(traits: match.sharedTraits)

                Text(match.styleNotes)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct CelebrityMetricLine: View {
    let title: String
    let value: String
    let symbol: String

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 18)

            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

            Spacer(minLength: AIscendTheme.Spacing.small)

            Text(value)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
    }
}

private struct CelebrityTraitWrap: View {
    let traits: [String]

    var body: some View {
        CelebrityFlowLayout(spacing: AIscendTheme.Spacing.xSmall) {
            ForEach(traits.prefix(5), id: \.self) { trait in
                Text(trait)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .padding(.horizontal, AIscendTheme.Spacing.small)
                    .padding(.vertical, AIscendTheme.Spacing.xSmall)
                    .background(
                        Capsule(style: .continuous)
                            .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.84))
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                    )
            }
        }
    }
}

private struct CelebrityFlowLayout<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: Content

    init(spacing: CGFloat, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 104), spacing: spacing, alignment: .leading)],
            alignment: .leading,
            spacing: spacing
        ) {
            content
        }
    }
}

private struct CelebrityActionRow: View {
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: symbol, accent: accent, size: 40)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(title)
                    .aiscendTextStyle(.cardTitle)

                Text(detail)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.54))
        )
    }
}
