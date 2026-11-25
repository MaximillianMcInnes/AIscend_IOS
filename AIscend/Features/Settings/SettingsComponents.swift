//
//  SettingsComponents.swift
//  AIscend
//
//  Shared building blocks for the Preferences and Notifications menus: a
//  titled card that groups rows, plus toggle, value and choice rows.
//

import SwiftUI

/// A titled group of rows separated by inset hairlines, iOS Settings style.
struct SettingsSection<Content: View>: View {
    let title: String
    var footer: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Text(title.uppercased())
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .tracking(0.9)
                .foregroundStyle(AIscendTheme.Colors.accentGlow.opacity(0.85))
                .padding(.leading, AIscendTheme.Spacing.medium)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        row
                        if row.id != rows.last?.id {
                            // Inset past the icon tile so rows read as one list.
                            Rectangle()
                                .fill(Color.white.opacity(0.07))
                                .frame(height: 1)
                                .padding(.leading, SettingsIconTile.side + AIscendTheme.Spacing.small)
                        }
                    }
                }
            }
            .padding(.horizontal, AIscendTheme.Spacing.medium)
            .padding(.vertical, AIscendTheme.Spacing.xxSmall)
            .background(
                LinearGradient(
                    colors: [Color(hex: "1C1336"), Color(hex: "150E2A")],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
            )

            if let footer {
                Text(footer)
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, AIscendTheme.Spacing.medium)
            }
        }
    }
}

/// Title + optional subtitle used by every settings row.
private struct SettingsRowText: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Rounded tinted tile holding a row's SF Symbol.
struct SettingsIconTile: View {
    static let side: CGFloat = 32

    let symbol: String
    let tint: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: Self.side, height: Self.side)
            .background(tint.opacity(0.18), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct SettingsToggleRow: View {
    let title: String
    var subtitle: String?
    let symbol: String
    var tint: Color = AIscendTheme.Colors.accentGlow
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                SettingsIconTile(symbol: symbol, tint: tint)

                SettingsRowText(title: title, subtitle: subtitle)
            }
        }
        .tint(AIscendTheme.Colors.accentPrimary)
        .padding(.vertical, 12)
    }
}

/// A row with a title on the left and any control (picker, stepper) on the right.
struct SettingsValueRow<Trailing: View>: View {
    let title: String
    var subtitle: String?
    let symbol: String
    var tint: Color = AIscendTheme.Colors.accentGlow
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            SettingsIconTile(symbol: symbol, tint: tint)

            SettingsRowText(title: title, subtitle: subtitle)

            Spacer(minLength: AIscendTheme.Spacing.small)

            trailing
        }
        .padding(.vertical, 12)
    }
}

/// One option in a single-choice list; shows a checkmark when selected.
struct SettingsChoiceRow: View {
    let title: String
    var subtitle: String?
    let symbol: String
    var tint: Color = AIscendTheme.Colors.accentGlow
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button {
            AIscendHaptics.selection()
            action()
        } label: {
            HStack(spacing: AIscendTheme.Spacing.small) {
                SettingsIconTile(symbol: symbol, tint: isSelected ? tint : AIscendTheme.Colors.textMuted)

                SettingsRowText(title: title, subtitle: subtitle)

                Spacer(minLength: AIscendTheme.Spacing.small)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(isSelected ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted.opacity(0.6))
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Segmented-style row of chips, used for weekdays and short option sets.
struct SettingsChipRow<Option: Hashable>: View {
    let options: [Option]
    let label: (Option) -> String
    let isSelected: (Option) -> Bool
    let onTap: (Option) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options, id: \.self) { option in
                let selected = isSelected(option)
                Button {
                    AIscendHaptics.selection()
                    onTap(option)
                } label: {
                    Text(label(option))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(selected ? Color.white : AIscendTheme.Colors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(selected ? AIscendTheme.Colors.accentPrimary.opacity(0.85) : Color.white.opacity(0.06))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(selected ? AIscendTheme.Colors.accentGlow.opacity(0.6) : Color.white.opacity(0.08), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label(option))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.vertical, 12)
    }
}

/// Sheet header: eyebrow + Done, a big title, then Cendi saying what the page is for.
struct SettingsSheetHeader: View {
    let eyebrow: String
    let title: String
    let subtitle: String
    var cendiMood: AIscendMascot.Mood = .happy
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack {
                Text(eyebrow.uppercased())
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)

                Spacer()

                Button("Done", action: onDone)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 36)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                    .contentShape(Capsule())
                    .accessibilityIdentifier("settings-done")
            }

            Text(title)
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            HStack(alignment: .center, spacing: AIscendTheme.Spacing.xSmall) {
                CendiView(mood: cendiMood, size: 58, showsHalo: false, isInteractive: false)
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)

                CendiBubble(text: subtitle, fontSize: 14)
            }
        }
    }
}
