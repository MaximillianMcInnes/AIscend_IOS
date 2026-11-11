//
//  EntryAIAdvantageOnboardingPage.swift
//  AIscend
//
//  Opens the "Your face" chapter: Cendi says what AIscend does differently from
//  generic face apps, right before the first photo, and a generic-vs-AIscend
//  comparison fills in row by row. Sized to fit one screen without scrolling.
//  Every row is a feature the app really has (photo alignment, the 3D scan,
//  the daily plan, caveats on photo scores).
//

import SwiftUI

struct EntryAIAdvantageOnboardingPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let onReady: () -> Void

    @State private var revealedRows = 0

    private let rows: [EntryAIComparisonRow] = [
        EntryAIComparisonRow(generic: "One flat photo guess", aiscend: FaceMeshScan.isSupported ? "Photo + 3D scan" : "Aligned photo scan", symbol: "cube.transparent", tint: EntryOnboardingStyle.cyan),
        EntryAIComparisonRow(generic: "Scores tilted selfies", aiscend: "Checks your angle", symbol: "viewfinder", tint: EntryOnboardingStyle.purpleSoft),
        EntryAIComparisonRow(generic: "A number, then nothing", aiscend: "A daily plan", symbol: "calendar.badge.checkmark", tint: Color(hex: "FFD166")),
        EntryAIComparisonRow(generic: "Overclaims from one pic", aiscend: "Honest caveats", symbol: "checkmark.shield.fill", tint: EntryOnboardingStyle.mint)
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .bottom, spacing: 10) {
                    CendiCharacter(size: 76, cue: CendiCue(.handToChest, then: .reassurance, id: "ai-advantage"), showsHalo: false)
                        .frame(width: 76, height: 76)
                        .accessibilityHidden(true)
                    EntryCendiMessageBubble(text: "Before your scan, here’s what I do that generic face apps don’t.")
                }
                .padding(.top, 14)

                Text("Why I beat generic face apps")
                    .font(.system(size: 28, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)

                EntryAIComparisonCard(rows: rows, revealedRows: revealedRows)
            }
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.horizontal, 22)
            .padding(.bottom, 22)
        }
        .scrollBounceBehavior(.basedOnSize)
        .accessibilityIdentifier("entry-onboarding-ai-advantage")
        .task {
            guard !reduceMotion else {
                revealedRows = rows.count
                try? await Task.sleep(for: .seconds(1.2))
                guard !Task.isCancelled else { return }
                onReady()
                return
            }

            try? await Task.sleep(for: .milliseconds(900))
            for index in rows.indices {
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.8)) {
                    revealedRows = index + 1
                }
                EntryOnboardingHaptics.stage()
                try? await Task.sleep(for: .milliseconds(480))
            }
            guard !Task.isCancelled else { return }
            onReady()
        }
    }
}

private struct EntryAIComparisonRow: Identifiable {
    let generic: String
    let aiscend: String
    let symbol: String
    let tint: Color

    var id: String { aiscend }
}

private struct EntryAIComparisonCard: View {
    let rows: [EntryAIComparisonRow]
    let revealedRows: Int

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("Generic apps")
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(EntryOnboardingStyle.mint)
                    Text("AIscend")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.system(size: 12, weight: .heavy, design: .rounded))
            .textCase(.uppercase)
            .tracking(1.2)
            .foregroundStyle(Color.white.opacity(0.5))
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                let shown = index < revealedRows
                HStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .black))
                            .foregroundStyle(Color(hex: "FF7A90").opacity(0.8))
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(Color(hex: "FF7A90").opacity(0.12)))
                        Text(row.generic)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.42))
                            .strikethrough(shown, color: Color.white.opacity(0.28))
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 8) {
                        Image(systemName: row.symbol)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(row.tint)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(row.tint.opacity(0.16)))
                            .shadow(color: row.tint.opacity(shown ? 0.5 : 0), radius: 8)
                        Text(row.aiscend)
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .opacity(shown ? 1 : 0)
                    .offset(x: shown ? 0 : 14)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(alignment: .trailing) {
                    // The winning column glows a little as its row lands.
                    GeometryReader { geo in
                        LinearGradient(colors: [row.tint.opacity(0), row.tint.opacity(shown ? 0.10 : 0)], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width / 2)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                .overlay(alignment: .top) {
                    Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Generic apps: \(row.generic). AIscend: \(row.aiscend).")
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(EntryOnboardingStyle.panelStroke, lineWidth: 1)
        )
    }
}

#Preview {
    EntryAIAdvantageOnboardingPage(onReady: {})
        .background(AIscendTheme.Colors.appBackground)
}
