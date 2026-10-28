//
//  RoutineWidgetPickerView.swift
//  AIscend
//
//  Shown once, after the first finished skin care routine: the user picks the
//  Home Screen widget that keeps the routine in sight, then gets the steps to
//  add it. iOS has no API to place a widget, so picking is the commitment and
//  the how-to is the hand-off. Previews use the real widget views.
//

import SwiftUI
import WidgetKit

struct RoutineWidgetPickerView: View {
    let isPremium: Bool
    let tint: Color
    let onUnlock: () -> Void
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedID: String?
    @State private var showingHowTo = false
    @State private var appeared = false

    static let pickedDefaultsKey = "aiscend.widgets.routinePick"

    static var hasPicked: Bool {
        UserDefaults.standard.string(forKey: pickedDefaultsKey) != nil
    }

    private struct Option: Identifiable {
        let id: String
        let title: String
        let pitch: String
        let family: WidgetFamily
        let isPremium: Bool
        let content: (AIscendWidgetSnapshot, WidgetFamily) -> AnyView
    }

    private let sample = AIscendWidgetSnapshot.preview(isPremium: true)

    private var options: [Option] {
        [
            Option(id: "stack", title: "Daily Stack", pitch: "Routine, water and steps in one glance", family: .systemMedium, isPremium: true) {
                AnyView(DailyStackWidgetView(snapshot: $0, family: $1))
            },
            Option(id: "routine", title: "Routine Ring", pitch: "Today's routine, every unlock", family: .systemSmall, isPremium: false) {
                AnyView(RoutineProgressWidgetView(snapshot: $0, family: $1))
            },
            Option(id: "streak", title: "Streak", pitch: "Don't break the chain", family: .systemSmall, isPremium: false) {
                AnyView(StreakCheckInWidgetView(snapshot: $0, family: $1))
            },
            Option(id: "water", title: "Water", pitch: "Log water from the Home Screen", family: .systemSmall, isPremium: false) {
                AnyView(HydrationWidgetView(snapshot: $0, family: $1))
            }
        ]
    }

    private var selected: Option? { options.first { $0.id == selectedID } }
    private var selectedIsLocked: Bool { selected.map { $0.isPremium && !isPremium } ?? false }

    var body: some View {
        ZStack(alignment: .bottom) {
            AIscendBackdrop()
            RadialGradient(colors: [tint.opacity(0.26), .clear], center: .top, startRadius: 10, endRadius: 460)
                .ignoresSafeArea()

            if showingHowTo, let selected {
                howTo(selected)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                picker
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }

            bottomButton
        }
        .preferredColorScheme(.dark)
        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.86), value: showingHowTo)
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.85)) { appeared = true }
            AnalyticsManager.logRaw("routine_widget_picker_shown", parameters: ["premium": isPremium ? "true" : "false"])
        }
        .accessibilityIdentifier("routine-widget-picker")
    }

    // MARK: Picker

    private var picker: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("ONE LAST STEP")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .tracking(1.6)
                        .foregroundStyle(tint)
                    Text("Keep your routine on your Home Screen")
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Pick the widget you'll see every time you unlock your phone. Seeing your streak is the easiest way not to miss tomorrow.")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared || reduceMotion ? 0 : 14)

                let wide = options.filter { $0.family != .systemSmall }
                let small = options.filter { $0.family == .systemSmall }
                VStack(spacing: 14) {
                    ForEach(wide) { option in
                        tile(option)
                    }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                        ForEach(small) { option in
                            tile(option)
                        }
                    }
                }
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared || reduceMotion ? 0 : 20)
                .animation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.85).delay(0.1), value: appeared)
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, AIscendTheme.Spacing.large)
            .padding(.bottom, 130)
        }
    }

    private func tile(_ option: Option) -> some View {
        let isSelected = option.id == selectedID
        let isLocked = option.isPremium && !isPremium
        return Button {
            AIscendHaptics.selection()
            AIscendSound.select.play()
            withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.7)) {
                selectedID = option.id
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                WidgetPreviewFrame(family: option.family) {
                    option.content(sample, option.family)
                }
                HStack(spacing: 5) {
                    // Selection mark sits in the label row so it never covers the widget's own badges.
                    ZStack {
                        Circle()
                            .fill(isSelected ? tint : Color.clear)
                            .overlay(Circle().stroke(isSelected ? tint : Color.white.opacity(0.4), lineWidth: 1.5))
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .black))
                                .foregroundStyle(.black)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .frame(width: 20, height: 20)
                    Text(option.title)
                        .font(.system(size: 14.5, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                    if isLocked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(WidgetPalette.glowStart)
                    }
                }
                .padding(.horizontal, 4)
                Text(option.pitch)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 4)
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(isSelected ? tint.opacity(0.12) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .stroke(isSelected ? tint : Color.white.opacity(0.06), lineWidth: isSelected ? 2 : 1)
            )
            .scaleEffect(isSelected ? 1.02 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(option.title) widget\(isLocked ? ", premium" : "")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: How to add

    private func howTo(_ option: Option) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("NICE PICK")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .tracking(1.6)
                        .foregroundStyle(tint)
                    Text("Add \(option.title) in 20 seconds")
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                WidgetPreviewFrame(family: option.family) {
                    option.content(sample, option.family)
                }
                .frame(maxWidth: option.family == .systemSmall ? 190 : .infinity)
                .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 14) {
                    howToStep(1, "Go to your Home Screen and touch and hold an empty spot until the apps jiggle.")
                    howToStep(2, "Tap Edit in the top corner, then Add Widget.")
                    howToStep(3, "Search AIscend, swipe to \(option.title)\(option.family == .systemMedium ? " (medium size)" : ""), then tap Add Widget.")
                }
                .padding(AIscendTheme.Spacing.medium)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.05)))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.07), lineWidth: 1))
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, AIscendTheme.Spacing.large)
            .padding(.bottom, 130)
        }
    }

    private func howToStep(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.system(size: 13, weight: .black, design: .rounded))
                .foregroundStyle(.black)
                .frame(width: 26, height: 26)
                .background(Circle().fill(WidgetPalette.glowGradient))
            Text(text)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Button

    private var bottomButton: some View {
        Button(action: primaryAction) {
            Text(buttonTitle)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Color.black)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(Capsule().fill(selected == nil ? Color(white: 0.32) : Color.white))
        }
        .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.97, pressedOpacity: 0.9))
        // A pick is required before moving on.
        .disabled(selected == nil)
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.top, AIscendTheme.Spacing.large)
        .padding(.bottom, AIscendTheme.Spacing.medium)
        .background(
            LinearGradient(colors: [.clear, AIscendTheme.Colors.canvasBottom.opacity(0.9), AIscendTheme.Colors.canvasBottom], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
        )
        .accessibilityIdentifier("routine-widget-picker-continue")
    }

    private var buttonTitle: String {
        if showingHowTo { return "Done" }
        if selected == nil { return "Pick a widget" }
        if selectedIsLocked { return "Unlock \(selected?.title ?? "widget")" }
        return "Add this widget"
    }

    private func primaryAction() {
        guard let selected else { return }
        if showingHowTo {
            AIscendHaptics.success()
            AIscendSound.success.play()
            WidgetCenter.shared.reloadAllTimelines()
            onDone()
            return
        }
        if selectedIsLocked {
            onUnlock()
            return
        }
        UserDefaults.standard.set(selected.id, forKey: Self.pickedDefaultsKey)
        AnalyticsManager.logRaw("routine_widget_picked", parameters: ["widget": selected.id])
        AIscendHaptics.mediumImpact()
        AIscendSound.advance.play()
        showingHowTo = true
    }
}
