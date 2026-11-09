//
//  WakeUpViews.swift
//  AIscend
//
//  The wake-up session (count to 15, or an accessible alternative) and its
//  settings. Stop is always on screen and never needs the movement, the sensor
//  or a permission.
//

import SwiftUI

struct WakeUpSessionView: View {
    /// Returns whether today's completion was recorded.
    let onComplete: () -> Bool
    let onClose: () -> Void
    /// A try-out from settings: nothing is recorded.
    var isPreview = false

    @ObservedObject private var store = WakeUpStore.shared
    @StateObject private var counter = MotionRepCounter()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var task: WakeUpTask?
    @State private var tapCounting = false
    @State private var manualCount = 0
    @State private var finished = false

    private var activeTask: WakeUpTask { task ?? store.preferences.task }
    private var usesSensor: Bool { activeTask.usesMotion && !tapCounting && counter.status != .unavailable }
    private var count: Int {
        min(usesSensor ? JumpDetector.reps(landings: counter.landings, task: activeTask) : manualCount, activeTask.target)
    }
    private var reachedTarget: Bool { count >= activeTask.target }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            VStack(spacing: AIscendTheme.Spacing.medium) {
                header
                if finished {
                    Spacer()
                    doneView
                    Spacer()
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: AIscendTheme.Spacing.medium) {
                            HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                                CendiView(mood: reachedTarget ? .celebrating : .happy, size: 52, outfit: .training, isInteractive: false)
                                    .accessibilityHidden(true)
                                CendiBubble(text: cendiLine)
                            }
                            if activeTask == .noMovement {
                                noMovementCard
                            } else {
                                counterRing
                                methodCard
                                if activeTask == .seated { seatedCue }
                            }
                        }
                        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    }
                    footer
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear(perform: startSensorIfNeeded)
        .onDisappear { counter.stop() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { startSensorIfNeeded() } else { counter.stop() }
        }
        .onChange(of: tapCounting) { _, _ in startSensorIfNeeded() }
        .onChange(of: activeTask) { _, _ in
            manualCount = 0
            startSensorIfNeeded()
        }
        .accessibilityIdentifier("wake-up-session")
    }

    private var cendiLine: String {
        if reachedTarget { return activeTask == .noMovement ? "Morning. You're up." : "15! That's you awake." }
        switch activeTask {
        case .jumps, .jumpingJacks:
            return count == 0 ? "Morning! 15 and we're done. Go at your own pace." : "\(activeTask.target - count) to go."
        case .seated:
            return "Seated today. Slow and comfortable, only as far as feels OK."
        case .noMovement:
            return "No jumping needed. Let's just get you up."
        }
    }

    // MARK: Header

    private var header: some View {
        HStack {
            Button(action: stop) {
                Label("Stop", systemImage: "xmark")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(Color.white.opacity(0.1)))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Closes the wake-up session without counting it")
            .accessibilityIdentifier("wake-up-stop")
            Spacer()
            Menu {
                ForEach(WakeUpTask.allCases) { option in
                    Button {
                        task = option
                    } label: {
                        Label(option.title, systemImage: option.symbol)
                    }
                }
            } label: {
                Label("Switch", systemImage: "arrow.triangle.2.circlepath")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(Color.white.opacity(0.1)))
            }
            .accessibilityLabel("Switch to another wake-up task")
            .accessibilityIdentifier("wake-up-switch")
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.top, AIscendTheme.Spacing.small)
    }

    // MARK: Counter

    private var counterRing: some View {
        ZStack {
            RoutineHomeRing(
                progress: Double(count) / Double(activeTask.target),
                tint: reachedTarget ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentGlow,
                lineWidth: 14
            )
            .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.8), value: count)
            VStack(spacing: 0) {
                Text("\(count)")
                    .font(.system(size: 72, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .fixedSize()
                Text("of \(activeTask.target)")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
        }
        .frame(width: 220, height: 220)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count) of \(activeTask.target) \(activeTask == .seated ? "movements" : "reps")")
        .accessibilityIdentifier("wake-up-count")
    }

    /// Says exactly how the number is produced.
    private var methodCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            if usesSensor {
                Label(sensorTitle, systemImage: sensorSymbol)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(counter.status == .noSignal ? AIscendTheme.Colors.accentAmber : AIscendTheme.Colors.textPrimary)
                Text(counter.status == .noSignal
                     ? "Hold the phone firmly in one hand or put it in a zipped pocket. Or switch to tap counting."
                     : "Your phone's motion sensor estimates each landing\(activeTask == .jumpingJacks ? " (two landings make one jack)" : ""). It can miss or double-count, so fix it with − and +. Motion data stays in memory on this phone and isn't saved or sent.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Label("Tap counting", systemImage: "hand.tap")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(activeTask.usesMotion && counter.status == .unavailable
                     ? "This device has no motion sensor the app can use, so you count: tap after each one. The app doesn't check."
                     : "You count: tap after each one. The app doesn't check.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if activeTask.usesMotion, counter.status != .unavailable {
                Button(tapCounting ? "Use the motion sensor" : "Count by tapping instead") { tapCounting.toggle() }
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .buttonStyle(.plain)
                    .frame(minHeight: 36)
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
    }

    private var sensorTitle: String {
        switch counter.status {
        case .tracking: "Motion sensor: listening"
        case .noSignal: "Not picking up jumps"
        case .idle: "Motion sensor paused"
        case .unavailable: "Motion sensor unavailable"
        }
    }

    private var sensorSymbol: String {
        counter.status == .noSignal ? "exclamationmark.triangle" : "dot.radiowaves.left.and.right"
    }

    /// The NHS sitting exercises, in the order the count reaches them.
    private var seatedCue: some View {
        let (title, steps): (String, [String]) = switch count {
        case 0..<5: ("Chest stretch, \(count + 1) of 5", [
            "Sit upright, away from the back of the chair. Pull your shoulders back and down, arms out to the sides.",
            "Gently push your chest forward and up until you feel a stretch. Hold 5 to 10 seconds."
        ])
        case 5..<10: ("Twist to the left, \(count - 4) of 5", [
            "Feet flat, cross your arms and reach for your shoulders.",
            "Without moving your hips, turn your upper body left as far as is comfortable. Hold 5 seconds."
        ])
        default: ("Twist to the right, \(min(count - 9, 5)) of 5", [
            "Feet flat, arms crossed, hands on shoulders.",
            "Turn your upper body right as far as is comfortable. Hold 5 seconds."
        ])
        }
        return VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            ForEach(steps, id: \.self) { line in
                Text(line)
                    .font(.system(size: 13.5))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("From the NHS sitting exercises. Use a solid chair without wheels. Stretch only as far as is comfortable.")
                .font(.system(size: 11.5))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(AIscendTheme.Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
    }

    private var noMovementCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(["Sit up and put your feet on the floor.", "Open the curtains or switch a light on.", "Tap I'm up when you're ready."], id: \.self) { line in
                Label(line, systemImage: "circle")
                    .font(.system(size: 15))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
    }

    // MARK: Footer

    @ViewBuilder
    private var footer: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            if activeTask != .noMovement, !reachedTarget {
                if usesSensor {
                    HStack(spacing: AIscendTheme.Spacing.medium) {
                        correctionButton("minus", label: "Remove one") { adjust(-1) }
                        correctionButton("plus", label: "Add one") { adjust(1) }
                    }
                } else {
                    Button { adjust(1) } label: {
                        AIscendButtonLabel(title: activeTask == .seated ? "Done one" : "Tap after each one", leadingSymbol: "hand.tap.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    .accessibilityIdentifier("wake-up-tap")
                }
            }
            if reachedTarget || activeTask == .noMovement {
                Button(action: complete) {
                    AIscendButtonLabel(title: activeTask == .noMovement ? "I'm up" : "Finish", leadingSymbol: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("wake-up-finish")
            }
            Button("I'm awake, stop for today", action: stop)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .buttonStyle(.plain)
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.bottom, AIscendTheme.Spacing.medium)
    }

    private func correctionButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Capsule().fill(Color.white.opacity(0.1)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var doneView: some View {
        VStack(spacing: AIscendTheme.Spacing.medium) {
            CendiView(mood: .celebrating, size: 120, outfit: .training, isInteractive: false)
                .accessibilityHidden(true)
            Text("Morning done")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text(isPreview ? "That was a preview, so nothing was recorded." : "Ticked off in today's plan.")
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
            Button(action: onClose) {
                AIscendButtonLabel(title: "Close").frame(maxWidth: .infinity)
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .accessibilityIdentifier("wake-up-close")
        }
    }

    // MARK: Actions

    private func startSensorIfNeeded() {
        if usesSensor, scenePhase == .active { counter.start() } else { counter.stop() }
    }

    private func adjust(_ delta: Int) {
        AIscendHaptics.lightTap()
        if usesSensor {
            counter.adjust(by: activeTask == .jumpingJacks ? delta * 2 : delta)
        } else {
            manualCount = min(max(manualCount + delta, 0), activeTask.target)
        }
        if reachedTarget { AIscendHaptics.success() }
    }

    private func complete() {
        counter.stop()
        guard isPreview || onComplete() else {
            AIscendHaptics.error()
            return
        }
        AIscendSound.success.play()
        withAnimation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.85)) { finished = true }
    }

    private func stop() {
        counter.stop()
        onClose()
    }
}

// MARK: - Settings

struct WakeUpSettingsView: View {
    let appNotificationsEnabled: Bool

    @ObservedObject private var store = WakeUpStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var draft = WakeUpStore.shared.preferences
    @State private var saving = false
    @State private var testMessage: String?
    @State private var showingPreview = false

    private static let weekdayOrder = [2, 3, 4, 5, 6, 7, 1]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Morning wake-up", isOn: $draft.enabled)
                        .accessibilityIdentifier("wake-up-enabled")
                } footer: {
                    Text(deliveryExplanation)
                }

                if draft.enabled {
                    Section("When") {
                        DatePicker("Time", selection: timeBinding, displayedComponents: .hourAndMinute)
                        CareWeekdayPicker(weekdays: $draft.weekdays)
                    }
                    Section {
                        ForEach(WakeUpTask.allCases) { option in
                            Button {
                                draft.task = option
                            } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: option.symbol)
                                        .frame(width: 26)
                                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(option.title).foregroundStyle(AIscendTheme.Colors.textPrimary)
                                        Text(option.detail)
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    Spacer(minLength: 0)
                                    if draft.task == option {
                                        Image(systemName: "checkmark").foregroundStyle(AIscendTheme.Colors.accentGlow)
                                    }
                                }
                            }
                            .accessibilityAddTraits(draft.task == option ? .isSelected : [])
                        }
                    } header: {
                        Text("Wake-up task")
                    } footer: {
                        Text("You can switch task during the session too. Stopping the alarm never depends on the task.")
                    }
                    Section("Sound") {
                        if WakeUpScheduler.alarmKitAvailable {
                            Text("System alarms use the iOS alarm sound and sound even on silent, until you tap Stop. Apps can't change the alarm sound's volume.")
                                .font(.system(size: 13))
                                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        }
                        Toggle(WakeUpScheduler.alarmKitAvailable ? "Sound for notification reminders" : "Play the notification sound", isOn: $draft.soundOn)
                    }
                }

                Section {
                    Button("Preview the wake-up session") { showingPreview = true }
                        .accessibilityIdentifier("wake-up-preview")
                    Button("Send a test in 1 minute") { Task { await sendTest() } }
                        .disabled(!draft.enabled)
                    if let testMessage {
                        Text(testMessage)
                            .font(.system(size: 13))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    }
                } header: {
                    Text("Try it")
                } footer: {
                    Text("The test uses the same delivery as your real wake-up, so you can check sound and the Start button.")
                }

                Section {
                    Label(statusText, systemImage: statusSymbol)
                        .font(.system(size: 13.5))
                        .accessibilityIdentifier("wake-up-status")
                    if needsSettings, let url = URL(string: UIApplication.openSettingsURLString) {
                        Link("Open iPhone Settings", destination: url)
                    }
                } header: {
                    Text("Status")
                }
            }
            .scrollContentBackground(.hidden)
            .background(AIscendBackdrop())
            .navigationTitle("Morning wake-up")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Saving…" : "Save") { Task { await save() } }
                        .disabled(saving || draft == store.preferences)
                        .accessibilityIdentifier("wake-up-save")
                }
            }
            .task { await store.refreshStatus() }
            .fullScreenCover(isPresented: $showingPreview) {
                WakeUpSessionView(onComplete: { true }, onClose: { showingPreview = false }, isPreview: true)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var deliveryExplanation: String {
        WakeUpScheduler.alarmKitAvailable
            ? "Uses a real iOS alarm: it sounds through silent mode and Focus, and iOS shows its own Stop button. Start opens the wake-up session. If you don't allow alarms, AIscend uses a notification reminder instead, which follows silent mode and Focus."
            : "On this iOS version AIscend can only send a notification reminder, not a true alarm. It follows silent mode and Focus and plays one short sound. Keep your usual alarm."
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: {
                var c = DateComponents()
                c.hour = draft.minutes / 60
                c.minute = draft.minutes % 60
                return Calendar.current.date(from: c) ?? .now
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                draft.minutes = (c.hour ?? 7) * 60 + (c.minute ?? 0)
            }
        )
    }

    private var statusText: String {
        switch store.status {
        case .off: "Off. Nothing is scheduled."
        case .alarm: "Alarm set for \(store.preferences.timeLabel) on \(daysLabel). iOS confirmed it."
        case .reminder(_, let denied):
            denied
                ? "Alarms aren't allowed for AIscend, so a notification reminder is set for \(store.preferences.timeLabel) instead. It won't sound on silent."
                : "Notification reminder set for \(store.preferences.timeLabel) on \(daysLabel). iOS confirmed it."
        case .blockedInSettings: "Notifications are off for AIscend in iPhone Settings, so nothing can be scheduled."
        case .offInApp: "All notifications are switched off in AIscend's Notifications settings."
        case .failed: "iOS didn't confirm the schedule. Try saving again."
        }
    }

    private var statusSymbol: String {
        switch store.status {
        case .alarm, .reminder: "checkmark.circle.fill"
        case .off: "moon.zzz"
        default: "exclamationmark.triangle.fill"
        }
    }

    private var needsSettings: Bool {
        if case .reminder(_, true) = store.status { return true }
        return store.status == .blockedInSettings
    }

    private var daysLabel: String {
        let days = store.preferences.weekdays
        if Set(days) == Set(1...7) { return "every day" }
        if Set(days) == Set(2...6) { return "weekdays" }
        return Self.weekdayOrder.filter(days.contains).map { Calendar.current.shortWeekdaySymbols[$0 - 1] }.joined(separator: ", ")
    }

    private func save() async {
        saving = true
        await store.apply(draft, appNotificationsEnabled: appNotificationsEnabled)
        draft = store.preferences
        saving = false
        AIscendHaptics.selection()
    }

    private func sendTest() async {
        let ok = await WakeUpScheduler.scheduleTest(draft, appNotificationsEnabled: appNotificationsEnabled)
        testMessage = ok
            ? "Test scheduled for one minute from now. Lock your phone to see it as you would in the morning."
            : "The test couldn't be scheduled. Check the status below."
    }
}
