//
//  StatusDot.swift
//  AIscend
//

import SwiftUI

struct ProtocolTrackerStatusDot: View {
    let color: Color
    var size: CGFloat = 9

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
            .shadow(color: color.opacity(0.55), radius: 8, x: 0, y: 0)
            .accessibilityHidden(true)
    }
}
