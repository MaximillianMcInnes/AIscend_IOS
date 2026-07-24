//
//  ScanResultsPremiumPageSupport.swift
//  AIscend
//

import SwiftUI

struct PremiumResultTrait: Identifiable, Hashable {
    let id: String
    let key: String
    let label: String
    let value: String
    let explanation: String
    let locked: Bool
}

enum ScanResultsPremiumPageSupport {
    static func rows(from traits: [ScanTraitRowModel]) -> [PremiumResultTrait] {
        traits
            .compactMap { trait in
                let value = renderValue(trait.value)
                guard !value.isEmpty else { return nil }
                return PremiumResultTrait(
                    id: trait.id,
                    key: trait.id,
                    label: trait.label,
                    value: value,
                    explanation: trait.explanation,
                    locked: trait.locked
                )
            }
            .sorted { lhs, rhs in
                lhs.label.localizedCaseInsensitiveCompare(rhs.label) == .orderedAscending
            }
    }

    static func rows(
        from payload: [String: ScanJSONValue],
        keywords: [String],
        fallbackExplanation: String
    ) -> [PremiumResultTrait] {
        let normalizedKeywords = keywords.map(normalize)

        return flattenedEntries(payload)
            .filter { entry in
                let searchable = normalize(entry.key + " " + prettifyKey(entry.key))
                return normalizedKeywords.contains { searchable.contains($0) }
            }
            .compactMap { entry in
                let value = renderValue(entry.value.displayString)
                guard !value.isEmpty else { return nil }
                let label = prettifyKey(entry.key)
                let explanation = entry.value.objectValue?["description"]?.stringValue
                    ?? entry.value.objectValue?["why"]?.stringValue
                    ?? entry.value.objectValue?["notes"]?.stringValue
                    ?? fallbackExplanation

                return PremiumResultTrait(
                    id: entry.key,
                    key: entry.key,
                    label: label,
                    value: value,
                    explanation: explanation,
                    locked: false
                )
            }
            .sorted { lhs, rhs in
                lhs.label.localizedCaseInsensitiveCompare(rhs.label) == .orderedAscending
            }
    }

    static func prettifyKey(_ key: String) -> String {
        PersistedScanRecord.normalizedLabel(for: key.components(separatedBy: ".").last ?? key)
    }

    static func renderValue(_ value: String?) -> String {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let trimmed = trimmed, !trimmed.isEmpty else {
            return ""
        }

        return trimmed
    }

    static func normalize(_ value: String) -> String {
        value
            .lowercased()
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ".", with: "")
    }

    static func matches(_ row: PremiumResultTrait, keys: Set<String>) -> Bool {
        let key = normalize(row.key)
        let label = normalize(row.label)
        return keys.contains { freeKey in
            key == freeKey
            || label == freeKey
            || key.hasSuffix(freeKey)
            || label.hasSuffix(freeKey)
        }
    }

    static func status(for row: PremiumResultTrait) -> ResultsTraitStatus {
        let text = (row.label + " " + row.value).lowercased()

        if text.contains("strong")
            || text.contains("balanced")
            || text.contains("defined")
            || text.contains("ideal")
            || text.contains("full") {
            return .strong
        }

        if text.contains("focus")
            || text.contains("weak")
            || text.contains("low")
            || text.contains("asym")
            || text.contains("thin")
            || text.contains("recessed") {
            return .focus
        }

        return .neutral
    }

    private static func flattenedEntries(
        _ payload: [String: ScanJSONValue],
        prefix: String = ""
    ) -> [(key: String, value: ScanJSONValue)] {
        payload.flatMap { key, value in
            let composedKey = prefix.isEmpty ? key : "\(prefix).\(key)"

            if let object = value.objectValue {
                return flattenedEntries(object, prefix: composedKey)
            }

            if let array = value.arrayValue {
                return array.enumerated().compactMap { index, item in
                    guard item.displayString != nil else {
                        return nil
                    }

                    return ("\(composedKey).\(index + 1)", item)
                }
            }

            return [(composedKey, value)]
        }
    }
}

struct ScanResultsAccessPill: View {
    let isPaid: Bool
    let onUpgrade: () -> Void

    var body: some View {
        if isPaid {
            HStack(spacing: 7) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .bold))

                Text("Pro")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
            }
            .padding(.horizontal, AIscendTheme.Spacing.small)
            .padding(.vertical, 8)
            .background(
                Capsule(style: .continuous)
                    .fill(AIscendTheme.Colors.accentGlow.opacity(0.16))
                    .background(.ultraThinMaterial, in: Capsule(style: .continuous))
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.34), lineWidth: 1)
            )
        } else {
            Button(action: onUpgrade) {
                HStack(spacing: 7) {
                    Image(systemName: "lock.open.fill")
                        .font(.system(size: 11, weight: .bold))

                    Text("Unlock")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                }
                .padding(.horizontal, AIscendTheme.Spacing.small)
                .padding(.vertical, 8)
                .background(
                    Capsule(style: .continuous)
                        .fill(AIscendTheme.Colors.accentGlow.opacity(0.18))
                        .background(.ultraThinMaterial, in: Capsule(style: .continuous))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(AIscendTheme.Colors.accentGlow.opacity(0.34), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        }
    }
}

struct ScanResultsFeatureIntroPanel: View {
    let title: String
    let copy: String
    var systemImage: String = "sparkles"

    var body: some View {
        ResultsAuroraPanel(intensity: .hero, cornerRadius: 30) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                ZStack {
                    Circle()
                        .fill(AIscendTheme.Colors.accentGlow.opacity(0.18))
                        .frame(width: 48, height: 48)
                        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.36), radius: 18, x: 0, y: 0)

                    Image(systemName: systemImage)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    Text(title)
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)

                    Text(copy)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

struct ScanResultsTraitRowsPanel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let title: String?
    let rows: [PremiumResultTrait]
    let isPaid: Bool
    let freeKeys: Set<String>
    let lockedDetail: String
    let explanation: (PremiumResultTrait) -> String
    let onUpgrade: () -> Void
    @State private var showsAllRows = false

    private let collapsedRowLimit = 4

    var body: some View {
        ResultsAuroraPanel(intensity: .standard, cornerRadius: 30) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                if let title {
                    Text(title)
                        .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }

                ScanResultsTraitReadPanel(
                    isPaid: isPaid,
                    visibleCount: visibleRowsCount,
                    totalCount: rows.count
                )

                VStack(spacing: AIscendTheme.Spacing.small) {
                    ForEach(displayedRows) { row in
                        rowView(row)
                    }
                }

                if rows.count > collapsedRowLimit {
                    disclosureButton
                }
            }
        }
    }

    private var displayedRows: [PremiumResultTrait] {
        showsAllRows ? rows : Array(rows.prefix(collapsedRowLimit))
    }

    private var visibleRowsCount: Int {
        if isPaid {
            return rows.count
        }

        return rows.filter { !$0.locked && ScanResultsPremiumPageSupport.matches($0, keys: freeKeys) }.count
    }

    @ViewBuilder
    private func rowView(_ row: PremiumResultTrait) -> some View {
        let canView = isPaid || (!row.locked && ScanResultsPremiumPageSupport.matches(row, keys: freeKeys))

        if canView {
            ResultsTraitRow(
                label: row.label,
                value: row.value,
                explanation: explanation(row),
                status: ScanResultsPremiumPageSupport.status(for: row)
            )
        } else {
            ResultsLockedRow(
                label: row.label,
                value: "Unlock with Premium",
                detail: lockedDetail,
                pillTitle: "Unlock with Premium",
                onTap: onUpgrade
            )
        }
    }

    private var disclosureButton: some View {
        Button {
            AIscendHaptics.selection()
            withAnimation(ResultsMotion.animation(ResultsMotion.standardSpring, reduceMotion: reduceMotion)) {
                showsAllRows.toggle()
            }
        } label: {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: showsAllRows ? "chevron.up.circle.fill" : "sparkles")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)

                Text(showsAllRows ? "Show fewer signals" : "Show all \(rows.count) signals")
                    .aiscendTextStyle(.buttonLabel, color: AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Spacer(minLength: 0)

                Text(showsAllRows ? "Focused" : "+\(rows.count - collapsedRowLimit)")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .monospacedDigit()
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.white.opacity(0.055))
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.18), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct ScanResultsTraitReadPanel: View {
    let isPaid: Bool
    let visibleCount: Int
    let totalCount: Int

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: isPaid ? "checkmark.seal.fill" : "lock.shield.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(isPaid ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentGlow)
                .frame(width: 28, height: 28)
                .background(
                    Circle()
                        .fill((isPaid ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentGlow).opacity(0.14))
                )

            VStack(alignment: .leading, spacing: 4) {
                Text(isPaid ? "Full read unlocked" : "\(visibleCount)/\(max(totalCount, 1)) signals visible")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()

                Text(copy)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    private var copy: String {
        if isPaid {
            return "The first signals are the highest-value read. Deeper context stays tucked behind each signal."
        }

        return "Preview rows keep the headline read light. Premium holds the deeper context and placement detail."
    }
}
