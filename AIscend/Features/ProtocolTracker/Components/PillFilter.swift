//
//  PillFilter.swift
//  AIscend
//

import SwiftUI

struct ProtocolTrackerPillFilter<Option: Identifiable & Equatable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(options) { option in
                    Button {
                        selection = option
                    } label: {
                        Text(title(option))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(selection == option ? ProtocolTrackerTheme.textPrimary : ProtocolTrackerTheme.textSecondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(selection == option ? ProtocolTrackerTheme.accentBlue.opacity(0.22) : Color.white.opacity(0.055))
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .stroke(selection == option ? ProtocolTrackerTheme.accentBlue.opacity(0.42) : ProtocolTrackerTheme.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 1)
        }
    }
}
