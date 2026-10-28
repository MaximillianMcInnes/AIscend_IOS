//
//  SettingsComponents.swift
//  AIscend
//
//  Shared building blocks for the Preferences and Notifications menus: a
//  titled card that groups rows, plus toggle, value and choice rows.
//

import SwiftUI

/// A titled group of rows separated by hairlines.
struct SettingsSection<Content: View>: View {
    let title: String
    var footer: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .tracking(1.1)
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .padding(.leading, AIscendTheme.Spacing.xSmall)

            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        row
                        if row.id != rows.last?.id {
                            Divider().overlay(Color.white.opacity(0.08))
                        }
                    }
                }
            }
            .padding(.horizontal, AIscendTheme.Spacing.medium)
            .background(
                Color.white.opacity(0.035),
                in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
            )

            if let footer {
                Text(footer)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, AIscendTheme.Spacing.xSmall)
            }
        }
    }
}

/// Rounded tinted tile holding a row's SF Symbol.
struct SettingsIconTile: View {
    let symbol: String
    let tint: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 32, height: 32)
            .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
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
            HStack(spacing: AIscendTheme.Spacing.medium) {
                SettingsIconTile(symbol: symbol, tint: tint)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    if let subtitle {
                        Text(subtitle)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .tint(AIscendTheme.Colors.accentPrimary)
        .padding(.vertical, 11)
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
        HStack(spacing: AIscendTheme.Spacing.medium) {
            SettingsIconTile(symbol: symbol, tint: tint)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            trailing
        }
        .padding(.vertical, 11)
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
            HStack(spacing: AIscendTheme.Spacing.medium) {
                SettingsIconTile(symbol: symbol, tint: isSelected ? tint : AIscendTheme.Colors.textMuted)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    if let subtitle {
                        Text(subtitle)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: AIscendTheme.Spacing.small)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(isSelected ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted.opacity(0.6))
            }
            .padding(.vertical, 11)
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
        .padding(.vertical, 11)
    }
}

/// Sheet header with a title, short description and Done button.
struct SettingsSheetHeader: View {
    let eyebrow: String
    let title: String
    let subtitle: String
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack {
                Text(eyebrow.uppercased())
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)

                Spacer()

                Button("Done", action: onDone)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                    .accessibilityIdentifier("settings-done")
            }

            Text(title)
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)

            Text(subtitle)
                .aiscendTextStyle(.secondaryBody)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
