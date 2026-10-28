//
//  SleepNudgeViews.swift
//  AIscend
//

import SwiftUI

/// Compact roast banner used in the quiz, schedule settings and Routine tab.
struct SleepNudgeBanner: View {
    let accountability: SleepAccountability
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        let tint = accountability.severity.tint

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: accountability.severity.symbol)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(tint.opacity(0.16)))

                VStack(alignment: .leading, spacing: 2) {
                    Text(accountability.needsNudge ? "SLEEP CHECK · \(accountability.severity.title.uppercased())" : "SLEEP CHECK · LOCKED IN")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(tint)

                    Text("\(accountability.plannedLabel) planned · target 8h 30m")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.62))
                }

                Spacer(minLength: 0)
            }

            Text(accountability.roast)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)

            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(tint))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(tint.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(tint.opacity(0.35), lineWidth: 1)
        )
        .animation(.smooth(duration: 0.25), value: accountability)
        .accessibilityElement(children: .combine)
    }
}

/// Large verdict shown right after the user picks their bed time in the quiz.
struct SleepVerdictCard: View {
    let accountability: SleepAccountability

    var body: some View {
        let tint = accountability.severity.tint

        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 14)

                Circle()
                    .trim(from: 0, to: min(Double(accountability.plannedMinutes) / Double(SleepAccountability.targetMinutes), 1))
                    .stroke(tint, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))

                VStack(spacing: 4) {
                    Text(accountability.plannedLabel)
                        .font(.system(size: 34, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                    Text("of 8h 30m")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.55))
                }
            }
            .frame(width: 170, height: 170)
            .animation(.smooth(duration: 0.4), value: accountability.plannedMinutes)

            Label(accountability.severity.title, systemImage: accountability.severity.symbol)
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(tint)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(tint.opacity(0.14)))

            Text(accountability.roast)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if accountability.needsNudge {
                Text("You're \(accountability.deficitLabel) short. To hit 8h 30m, be in bed by \(SleepAccountabilityEngine.clockLabel(accountability.suggestedBedMinutes)).")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(tint.opacity(0.3), lineWidth: 1)
        )
    }
}

#Preview {
    VStack(spacing: 16) {
        SleepNudgeBanner(
            accountability: SleepAccountabilityEngine.evaluate(wakeMinutes: 390, bedMinutes: 60),
            actionTitle: "Fix my bedtime",
            action: {}
        )
        SleepVerdictCard(
            accountability: SleepAccountabilityEngine.evaluate(wakeMinutes: 420, bedMinutes: 1380)
        )
    }
    .padding()
    .background(Color.black)
}
