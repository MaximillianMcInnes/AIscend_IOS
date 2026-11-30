//
//  LoopGuidesViews.swift
//  AIscend
//
//  "Your guides" in Routine › My plan, plus the paused check-in card on the Routine home.
//

import StoreKit
import SwiftUI

// MARK: - Section in My plan

struct LoopGuidesSection: View {
    @ObservedObject var weeklyCheckIn: WeeklyCheckInStore
    @ObservedObject var myRoutine: MyRoutineStore
    @ObservedObject var photoStore: DailyPhotoStore
    let scans: [PersistedScanRecord]
    let isPremium: Bool
    let onUnlock: () -> Void

    private var latest: PersistedScanRecord? { LatestCompletedScanSelector.latest(in: scans) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink {
                WeeklyCheckInSettingsView(store: weeklyCheckIn, photoStore: photoStore)
            } label: {
                GuideRow(title: "Weekly check-in", detail: checkInDetail, symbol: "camera.fill")
            }
            .accessibilityIdentifier("guide-weekly-checkin")
            NavigationLink {
                MyRoutineView(store: myRoutine)
            } label: {
                GuideRow(title: "My routine", detail: routineDetail, symbol: "list.bullet.clipboard")
            }
            .accessibilityIdentifier("guide-my-routine")
            NavigationLink {
                BarberCardView(payload: latest?.payload, isPremium: isPremium, onUnlock: onUnlock)
            } label: {
                GuideRow(title: "Barber card", detail: "What to ask for, from your scan", symbol: "scissors")
            }
            .accessibilityIdentifier("guide-barber-card")
            NavigationLink {
                ShavingBumpPlanView(scanFoundBumps: ShavingBumpPlan.scanFoundBumps(latest?.payload))
            } label: {
                GuideRow(title: "Shaving bumps", detail: "Shave, aftercare and when to get help", symbol: "drop.triangle")
            }
            .accessibilityIdentifier("guide-shaving")
            NavigationLink {
                ScanSteadinessView(steadiness: ScanSteadiness.make(scans: scans, isPremium: isPremium))
            } label: {
                GuideRow(title: "How steady your scans are", detail: "How much your numbers move by themselves", symbol: "waveform.path.ecg")
            }
            .accessibilityIdentifier("guide-scan-steadiness")
        }
        .buttonStyle(.plain)
    }

    private var checkInDetail: String {
        guard let schedule = weeklyCheckIn.schedule else { return "Pick a day: one 2-minute photo a week" }
        return schedule.pausedAt != nil ? "Paused" : "\(schedule.weekdayName)s at \(schedule.timeText)"
    }

    private var routineDetail: String {
        let count = myRoutine.products.count
        guard count > 0 else { return "Add what you already use" }
        let flags = MyRoutineCheck.flags(for: myRoutine.products)
        return "\(count) \(count == 1 ? "product" : "products") · " + (flags.isEmpty ? "no clashes" : "\(flags.count) to look at")
    }
}

private struct GuideRow: View {
    let title: String
    let detail: String
    let symbol: String

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(detail)
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}

/// Shared page frame for the guides.
private struct GuidePage<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    content()
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, AIscendTheme.Spacing.medium)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .preferredColorScheme(.dark)
    }
}

private struct GuideText: View {
    let text: String
    var color: Color = AIscendTheme.Colors.textSecondary
    var size: CGFloat = 15

    init(_ text: String, color: Color = AIscendTheme.Colors.textSecondary, size: CGFloat = 15) {
        self.text = text
        self.color = color
        self.size = size
    }

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .medium, design: .rounded))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Weekly check-in

struct WeeklyCheckInSettingsView: View {
    @ObservedObject var store: WeeklyCheckInStore
    @ObservedObject var photoStore: DailyPhotoStore

    @State private var weekday = Calendar.current.component(.weekday, from: .now)
    @State private var time = Calendar.current.date(from: DateComponents(hour: 19, minute: 0)) ?? .now

    var body: some View {
        GuidePage(title: "Weekly check-in") {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Text("One photo a week")
                    .aiscendTextStyle(.cardTitle)
                GuideText("Two minutes, same light and angle as last week. Cendi reminds you once, on the day you pick. Any photo that week counts.")
                GuideText("Miss two weeks in a row and AIscend pauses your check-ins and asks whether you still want it, so you aren't paying for weeks you don't use.", color: AIscendTheme.Colors.textMuted, size: 13.5)
            }
            .routineHomeCard()

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                HStack {
                    Text("Day")
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Spacer()
                    Picker("Day", selection: $weekday) {
                        ForEach(1...7, id: \.self) { day in
                            Text(Calendar.current.weekdaySymbols[day - 1]).tag(day)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(AIscendTheme.Colors.accentGlow)
                    .accessibilityIdentifier("checkin-weekday")
                }
                DatePicker("Reminder", selection: $time, displayedComponents: .hourAndMinute)
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Button {
                    let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
                    store.setUp(weekday: weekday, hour: parts.hour ?? 19, minute: parts.minute ?? 0)
                } label: {
                    AIscendButtonLabel(title: store.schedule == nil ? "Start weekly check-ins" : "Save", leadingSymbol: "bell.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("checkin-save")

                if let schedule = store.schedule {
                    GuideText(schedule.pausedAt != nil
                              ? "Paused. Save to start again from this week."
                              : "On: \(schedule.weekdayName)s at \(schedule.timeText).",
                              color: AIscendTheme.Colors.textMuted, size: 13.5)
                    Button("Turn off check-ins", role: .destructive) { store.turnOff() }
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .frame(minHeight: 44)
                }
            }
            .routineHomeCard()

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Toggle(isOn: Binding(get: { photoStore.backsUpPhotos }, set: { photoStore.setBacksUpPhotos($0) })) {
                    Text("Back up photos to my account")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                }
                .tint(AIscendTheme.Colors.accentPrimary)
                .accessibilityIdentifier("checkin-photo-backup")
                GuideText(photoStore.backsUpPhotos
                          ? "On: progress photos upload privately to your account so they survive a new phone. Deleting a photo here deletes the backed-up copy too."
                          : "Off: progress photos stay on this iPhone and AIscend doesn't upload them. Deleting the app deletes them.",
                          color: AIscendTheme.Colors.textMuted, size: 13.5)
                if !photoStore.backsUpPhotos, photoStore.entriesByDay.values.contains(where: { $0.photoUrl != nil }) {
                    GuideText("Photos you backed up before stay in your account until you delete them or your account.", color: AIscendTheme.Colors.textMuted, size: 13.5)
                }
            }
            .routineHomeCard()
        }
        .onAppear {
            if let schedule = store.schedule {
                weekday = schedule.weekday
                time = Calendar.current.date(from: DateComponents(hour: schedule.hour, minute: schedule.minute)) ?? time
            }
        }
    }
}

/// On the Routine home: says the check-ins paused and offers resume or cancel.
/// Also runs the two-missed-weeks check and keeps the weekly reminder in place.
struct WeeklyCheckInHomeCard: View {
    @ObservedObject var store: WeeklyCheckInStore
    @ObservedObject var photoStore: DailyPhotoStore
    let isPremium: Bool

    @State private var showingManageSubscriptions = false

    private var photoDays: Set<String> { Set(photoStore.entriesByDay.keys) }

    var body: some View {
        Group {
            if store.isPaused {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Label("Check-ins paused", systemImage: "pause.circle.fill")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    GuideText(isPremium
                              ? "You missed two weekly check-ins in a row, so I've stopped the reminder. If you're not using AIscend right now, cancel and come back when you are."
                              : "You missed two weekly check-ins in a row, so I've stopped the reminder.")
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        Button("Resume") { store.resume() }
                            .buttonStyle(AIscendButtonStyle(variant: .primary))
                            .accessibilityIdentifier("checkin-resume")
                        if isPremium {
                            Button("Cancel or manage plan") { showingManageSubscriptions = true }
                                .buttonStyle(AIscendButtonStyle(variant: .secondary))
                                .accessibilityIdentifier("checkin-manage-plan")
                        }
                    }
                }
                .routineHomeCard()
            }
        }
        .task(id: photoDays.count) {
            await store.refresh(photoDays: photoDays)
        }
        .manageSubscriptionsSheet(isPresented: $showingManageSubscriptions)
    }
}

// MARK: - My routine

struct MyRoutineView: View {
    @ObservedObject var store: MyRoutineStore

    @State private var showingAdd = false
    @State private var showingPaste = false

    private var flags: [MyRoutineFlag] { MyRoutineCheck.flags(for: store.products) }

    var body: some View {
        GuidePage(title: "My routine") {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Text("Keep what you use")
                    .aiscendTextStyle(.cardTitle)
                GuideText("Add your products or paste the plan ChatGPT or a creator gave you. AIscend keeps them, flags clashes, and suggests one change at a time so your weekly photos can show what worked.")
                HStack(spacing: AIscendTheme.Spacing.small) {
                    Button("Add product") { showingAdd = true }
                        .buttonStyle(AIscendButtonStyle(variant: .primary))
                        .accessibilityIdentifier("routine-add")
                    Button("Paste a plan") { showingPaste = true }
                        .buttonStyle(AIscendButtonStyle(variant: .secondary))
                        .accessibilityIdentifier("routine-paste")
                }
            }
            .routineHomeCard()

            if !store.products.isEmpty {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    Text("Change first")
                        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                    GuideText(MyRoutineCheck.changeFirst(flags), color: AIscendTheme.Colors.textPrimary, size: 16)
                        .accessibilityIdentifier("routine-change-first")
                }
                .routineHomeCard()

                ForEach(flags) { flag in
                    VStack(alignment: .leading, spacing: 4) {
                        Label(flag.title, systemImage: flag.level == .clash ? "exclamationmark.triangle.fill" : "info.circle.fill")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(flag.level == .clash ? AIscendTheme.Colors.warning : AIscendTheme.Colors.textPrimary)
                        GuideText(flag.detail, size: 13.5)
                    }
                    .routineHomeCard()
                }

                VStack(alignment: .leading, spacing: 0) {
                    ForEach(store.products) { product in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(product.name)
                                    .font(.system(size: 15, weight: .medium, design: .rounded))
                                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                Text(([product.time.title] + product.actives.map(\.shortTitle).sorted() + (product.isSunscreen ? ["SPF"] : [])).joined(separator: " · "))
                                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                            }
                            Spacer(minLength: 0)
                            Button {
                                store.remove(product)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(product.name)")
                        }
                        .frame(minHeight: 48)
                    }
                }
                .routineHomeCard()
            }

            GuideText("Cosmetic guidance only. If a doctor or pharmacist told you how to use something, follow them. Your routine is saved on this iPhone.", color: AIscendTheme.Colors.textMuted, size: 12.5)
        }
        .sheet(isPresented: $showingAdd) {
            MyRoutineAddSheet { store.add([$0]) }
        }
        .sheet(isPresented: $showingPaste) {
            MyRoutinePasteSheet { store.add($0) }
        }
    }
}

private struct MyRoutineAddSheet: View {
    let onSave: (MyRoutineProduct) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var actives: Set<SkinActive> = []
    @State private var isSunscreen = false
    @State private var time = MyRoutineTime.evening
    @State private var justStarted = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Product") {
                    TextField("Name, e.g. CeraVe SA Cleanser", text: $name)
                        .onChange(of: name) { _, new in
                            // Prefill from the name; the user can still change it.
                            actives.formUnion(MyRoutineCheck.actives(in: new))
                            if MyRoutineCheck.isSunscreen(new) { isSunscreen = true; time = .morning }
                        }
                        .accessibilityIdentifier("routine-add-name")
                    Picker("When", selection: $time) {
                        ForEach(MyRoutineTime.allCases) { Text($0.title).tag($0) }
                    }
                    Toggle("Sunscreen (SPF)", isOn: $isSunscreen)
                    Toggle("I started this in the last two weeks", isOn: $justStarted)
                }
                Section("What's in it") {
                    ForEach(SkinActive.allCases) { active in
                        Toggle(active.title, isOn: Binding(
                            get: { actives.contains(active) },
                            set: { if $0 { actives.insert(active) } else { actives.remove(active) } }
                        ))
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AIscendBackdrop())
            .navigationTitle("Add product")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        onSave(MyRoutineProduct(name: name.trimmingCharacters(in: .whitespaces), actives: actives, isSunscreen: isSunscreen, time: time, addedAt: justStarted ? .now : .distantPast))
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("routine-add-save")
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct MyRoutinePasteSheet: View {
    let onSave: ([MyRoutineProduct]) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""

    private var found: [MyRoutineProduct] { MyRoutineCheck.importPlan(text) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 180)
                        .accessibilityIdentifier("routine-paste-text")
                } header: {
                    Text("Paste your routine")
                } footer: {
                    Text("Read on this iPhone, not sent anywhere. Lines under a Morning or Night heading go to that time.")
                }
                if !found.isEmpty {
                    Section("Found \(found.count)") {
                        ForEach(found) { product in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(product.name)
                                Text(([product.time.title] + product.actives.map(\.shortTitle).sorted() + (product.isSunscreen ? ["SPF"] : [])).joined(separator: " · "))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AIscendBackdrop())
            .navigationTitle("Paste a plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add \(found.count)") {
                        onSave(found)
                        dismiss()
                    }
                    .disabled(found.isEmpty)
                    .accessibilityIdentifier("routine-paste-save")
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Barber card

struct BarberCardView: View {
    let payload: ScanPayload?
    let isPremium: Bool
    let onUnlock: () -> Void

    var body: some View {
        GuidePage(title: "Barber card") {
            if let payload {
                let lines = BarberCard.lines(from: payload)
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text("SHOW THIS AT THE BARBER")
                        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                    if let shape = BarberCard.faceShape(from: payload) {
                        GuideText("Face shape from your scan: \(shape.lowercased())", color: AIscendTheme.Colors.textMuted, size: 13.5)
                    }
                    if lines.isEmpty {
                        GuideText("Your last scan didn't flag anything to change in your cut or beard. Ask for a tidy version of what you have.", color: AIscendTheme.Colors.textPrimary, size: 16)
                    }
                    ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                        if isPremium || index == 0 {
                            Label(line, systemImage: "scissors")
                                .font(.system(size: 16, weight: .medium, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if !isPremium, lines.count > 1 {
                        Button(action: onUnlock) {
                            Label("\(lines.count - 1) more for your cut and beard in Premium", systemImage: "lock.fill")
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .routineHomeCard()
                .accessibilityIdentifier("barber-card")

                GuideText("A cut changes framing, not bone structure. About two weeks after the cut, take your weekly photo in the same light to compare.", color: AIscendTheme.Colors.textMuted, size: 13.5)
            } else {
                GuideText("Do a face scan first. The barber card is built from your scan's hair and face-shape findings.")
                    .routineHomeCard()
            }
        }
    }
}

// MARK: - Shaving bumps

struct ShavingBumpPlanView: View {
    let scanFoundBumps: Bool

    var body: some View {
        GuidePage(title: "Shaving bumps") {
            if scanFoundBumps {
                Label("Your skin scan picked up razor bumps.", systemImage: "checkmark.seal.fill")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            ForEach(ShavingBumpPlan.steps, id: \.title) { step in
                VStack(alignment: .leading, spacing: 4) {
                    Text(step.title)
                        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textSecondary)
                    GuideText(step.detail, color: AIscendTheme.Colors.textPrimary)
                }
                .routineHomeCard()
            }
            GuideText(ShavingBumpPlan.whenToGetHelp)
            GuideText(ShavingBumpPlan.source, color: AIscendTheme.Colors.textMuted, size: 12.5)
        }
    }
}

// MARK: - Scan steadiness

struct ScanSteadinessView: View {
    let steadiness: ScanSteadiness?

    var body: some View {
        GuidePage(title: "How steady your scans are") {
            if let steadiness {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text(steadiness.daysApart == 0 ? "Your last two scans, same day" : "Your last two scans, \(steadiness.daysApart) \(steadiness.daysApart == 1 ? "day" : "days") apart")
                        .aiscendTextStyle(.cardTitle)
                    ForEach(steadiness.rows) { row in
                        HStack {
                            Text(row.label)
                                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            Spacer()
                            Text("\(Int(row.older.rounded())) → \(Int(row.newer.rounded()))")
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            Text(row.change >= 0 ? "+\(Int(row.change.rounded()))" : "\(Int(row.change.rounded()))")
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                                .frame(minWidth: 40, alignment: .trailing)
                        }
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .frame(minHeight: 36)
                        .accessibilityElement(children: .combine)
                    }
                }
                .routineHomeCard()
                .accessibilityIdentifier("scan-steadiness")
                GuideText(steadiness.isSameSession
                          ? "These were taken close together, so most of this gap is the scan itself: light, angle and expression. A later change smaller than this gap isn't real progress yet."
                          : "These are \(steadiness.daysApart) days apart, so the gap mixes real change with scan noise. To see your noise level on its own, scan twice on the same day in the same light.")
            } else {
                GuideText("Scan twice on the same day, in the same light and angle. The difference between the two is how much your numbers move by themselves, so you know how big a change has to be before it's real.")
                    .routineHomeCard()
            }
        }
    }
}
