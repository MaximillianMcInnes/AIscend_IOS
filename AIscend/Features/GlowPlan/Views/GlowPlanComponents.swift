//
//  GlowPlanComponents.swift
//  AIscend
//

import SwiftUI

// MARK: - Small pieces

struct GlowPlanBasisChip: View {
    let basis: GlowPlanBasis

    var body: some View {
        Text(basis.label)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(0.14), in: Capsule())
            .accessibilityLabel(basis.label)
    }

    private var tint: Color {
        switch basis {
        case .scanAndPreference: AIscendTheme.Colors.accentGlow
        case .preference: AIscendTheme.Colors.accentCyan
        case .general: AIscendTheme.Colors.textSecondary
        }
    }
}

struct GlowPlanSectionLabel: View {
    let title: String
    var detail: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
            Spacer(minLength: 0)
            if let detail {
                Text(detail)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
        }
        .accessibilityAddTraits(.isHeader)
    }
}

struct GlowPlanProgressBar: View {
    let progress: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule()
                    .fill(AIscendTheme.Colors.accentMint)
                    .frame(width: proxy.size.width * min(max(progress, 0), 1))
            }
        }
        .frame(height: 6)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int((progress * 100).rounded())) percent")
    }
}

// MARK: - Task row

/// A plan task: action, time and status, expanding to steps, the reason, limits,
/// cadence, materials, safety and every control.
struct GlowPlanTaskRow: View {
    @ObservedObject var store: GlowPlanStore
    let occurrence: GlowPlanOccurrence
    /// Controls only act on today; other dates are read-only apart from rescheduling.
    let isActionable: Bool

    @State private var expanded = false
    @State private var showingDatePicker = false
    @State private var pickedDate = Date()
    @State private var datePurpose: DatePurpose = .reschedule
    @State private var confirmingRemove = false

    private enum DatePurpose { case reschedule, booking }

    private var action: GlowPlanAction? { store.plan?.action(occurrence.actionID) }
    private var template: GlowPlanTemplate? { action.flatMap { GlowPlanCatalogue.template($0.templateID) } }

    var body: some View {
        if let action, let template {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                header(action: action, template: template)
                if expanded {
                    details(action: action, template: template)
                        .transition(.opacity)
                }
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceMuted)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
            )
            .sheet(isPresented: $showingDatePicker) {
                datePickerSheet(action: action)
            }
            .confirmationDialog("Remove “\(template.title)”?", isPresented: $confirmingRemove, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { store.remove(actionID: action.id) }
            } message: {
                Text(template.projectID == nil
                     ? "You can add it back from Projects."
                     : "Steps that depend on it will be cancelled too. You can restore it from Projects.")
            }
        }
    }

    // MARK: Header

    private func header(action: GlowPlanAction, template: GlowPlanTemplate) -> some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            checkButton(template: template)

            Button {
                withAnimation(AIscendTheme.Motion.soft) { expanded.toggle() }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(template.title)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(occurrence.isClosed ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary)
                        .strikethrough(occurrence.status == .completed, color: AIscendTheme.Colors.textMuted)
                        .multilineTextAlignment(.leading)
                    HStack(spacing: 6) {
                        Text("\(action.estimatedMinutes) min")
                        Text("·")
                        Text(statusText(template: template))
                    }
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(statusColor)
                    if template.category != .foundations || action.basis != .general {
                        GlowPlanBasisChip(basis: action.basis)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(expanded ? "Hides details" : "Shows steps, why it was chosen and controls")

            Image(systemName: "chevron.down")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .rotationEffect(.degrees(expanded ? 180 : 0))
                .padding(.top, 4)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func checkButton(template: GlowPlanTemplate) -> some View {
        let done = occurrence.status == .completed
        let canTick = isActionable && template.decisions.isEmpty && [.pending, .snoozed, .completed].contains(occurrence.status)
        Button {
            if done {
                store.reopen(occurrence)
            } else {
                store.complete(occurrence)
                AIscendHaptics.success()
            }
        } label: {
            Image(systemName: done ? "checkmark.circle.fill" : symbolForStatus)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(done ? AIscendTheme.Colors.success : AIscendTheme.Colors.textSecondary)
                .frame(width: 32, height: 32)
        }
        .buttonStyle(.plain)
        .disabled(!canTick)
        .opacity(canTick || done ? 1 : 0.45)
        .accessibilityLabel(done ? "Completed: \(template.title). Double-tap to undo." : "Mark \(template.title) done")
    }

    private var symbolForStatus: String {
        switch occurrence.status {
        case .blocked: "lock.circle"
        case .cancelled: "xmark.circle"
        case .skipped: "arrow.uturn.right.circle"
        case .snoozed: "clock.arrow.circlepath"
        case .missed: "circle.dashed"
        default: "circle"
        }
    }

    private func statusText(template: GlowPlanTemplate) -> String {
        if let since = occurrence.overdueSince {
            return "Due since \(GlowPlanDates.display(since, calendar: store.calendar, style: "d MMM"))"
        }
        switch occurrence.status {
        case .completed: return occurrence.decision.map { "Done · \(label(for: $0, template: template))" } ?? "Done"
        case .skipped: return "Skipped"
        case .snoozed: return "Snoozed"
        case .cancelled:
            if case .cancelled(let reason) = gate { return reason }
            return "Cancelled"
        case .blocked:
            if case .blocked(let reason) = gate { return reason }
            return "Waiting"
        case .missed: return "Missed — carries on next time"
        case .pending: return template.decisions.isEmpty ? template.recurrence.cadenceText : "Needs your decision"
        }
    }

    private var gate: GlowPlanGate {
        guard let plan = store.plan else { return .ready }
        return GlowPlanCalendar.gate(for: occurrence.actionID, in: plan)
    }

    private var statusColor: Color {
        switch occurrence.status {
        case .completed: AIscendTheme.Colors.success
        case .blocked, .snoozed: AIscendTheme.Colors.accentAmber
        case .cancelled, .missed, .skipped: AIscendTheme.Colors.textMuted
        case .pending: AIscendTheme.Colors.textSecondary
        }
    }

    private func label(for decision: GlowPlanDecision, template: GlowPlanTemplate) -> String {
        template.decisions.first { $0.decision == decision }?.label ?? decision.title
    }

    // MARK: Details

    @ViewBuilder
    private func details(action: GlowPlanAction, template: GlowPlanTemplate) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            if let note = action.personalNote {
                Text(note)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }

            detailBlock("How to do it") {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array((action.tailoredSteps ?? template.steps).enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(index + 1).")
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                            Text(step)
                                .font(.system(size: 13))
                                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Text("Done when: \(template.completionCriterion)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
            }

            detailBlock("Why this?") {
                VStack(alignment: .leading, spacing: 6) {
                    GlowPlanBasisChip(basis: action.basis)
                    Text(action.reason)
                        .font(.system(size: 13))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(observations(for: action), id: \.id) { observation in
                        Text(observationLine(observation))
                            .font(.system(size: 12))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            detailBlock("What to expect") {
                VStack(alignment: .leading, spacing: 4) {
                    Text(template.outcome)
                    Text("What it can't do: \(template.limitations)")
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                .font(.system(size: 13))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            detailBlock("When") {
                Text(whenText(action: action))
                    .font(.system(size: 13))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            detailBlock("What you need") {
                VStack(alignment: .leading, spacing: 4) {
                    Text(template.materials.isEmpty ? "Nothing extra." : template.materials.joined(separator: ", "))
                    Text("Cost: \(template.cost.title)")
                    if let alternative = template.noPurchaseAlternative {
                        Text("No-purchase option: \(alternative)")
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }
                }
                .font(.system(size: 13))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            if let safety = template.safety {
                Label {
                    Text(safety).fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.shield")
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(AIscendTheme.Colors.accentAmber)
            }

            HStack(spacing: 6) {
                Text(template.evidence.title)
                ForEach(template.sourceIDs, id: \.self) { id in
                    if let source = GlowPlanSources.source(id), let url = URL(string: source.url) {
                        Link("Source", destination: url)
                            .accessibilityLabel("Source: \(source.title)")
                    }
                }
            }
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.textMuted)

            controls(action: action, template: template)
        }
    }

    private func detailBlock<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            content()
        }
    }

    private func observations(for action: GlowPlanAction) -> [GlowPlanObservation] {
        guard let assessment = store.plan?.assessment else { return [] }
        return action.observationIDs.compactMap { assessment.observation(id: $0) }
    }

    private func observationLine(_ observation: GlowPlanObservation) -> String {
        var line = "From your scan"
        if let scanned = store.plan?.assessment?.scannedAt {
            line += " on \(scanned.formatted(date: .abbreviated, time: .omitted))"
        }
        line += ": \(observation.label.lowercased()) read as “\(observation.value)”. Lighting, angle and distance can affect this reading."
        return line
    }

    private func whenText(action: GlowPlanAction) -> String {
        guard let plan = store.plan else { return action.recurrence.cadenceText }
        switch action.recurrence.rule {
        case .everyDays:
            if let due = GlowPlanCalendar.nextDue(action, in: plan, calendar: store.calendar) {
                return "\(action.recurrence.cadenceText). Next due \(GlowPlanDates.display(due, calendar: store.calendar))."
            }
            return "\(action.recurrence.cadenceText). Starts once the step before it is done."
        case .once:
            if let date = action.scheduledDate {
                return "Once, on \(GlowPlanDates.display(date, calendar: store.calendar))."
            }
            return "Once — waiting for a confirmed date."
        default:
            return action.recurrence.cadenceText + "."
        }
    }

    // MARK: Controls

    @ViewBuilder
    private func controls(action: GlowPlanAction, template: GlowPlanTemplate) -> some View {
        let open = occurrence.status == .pending || occurrence.status == .snoozed
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            if isActionable, open, !template.decisions.isEmpty {
                Text("Record your choice")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                GlowPlanFlowRow(spacing: 8) {
                    ForEach(template.decisions, id: \.decision) { option in
                        Button(option.label) { decide(option.decision, action: action) }
                            .buttonStyle(GlowPlanChipButtonStyle(prominent: option.decision.unlocksDependents))
                    }
                }
            }

            GlowPlanFlowRow(spacing: 8) {
                if isActionable, open {
                    Button("Skip") { store.skip(occurrence) }
                        .buttonStyle(GlowPlanChipButtonStyle())
                    Button(action.recurrence.isOneOff ? "Tomorrow" : "Later today") { store.snooze(occurrence) }
                        .buttonStyle(GlowPlanChipButtonStyle())
                }
                if action.recurrence.isOneOff, occurrence.status != .completed, occurrence.status != .cancelled {
                    Button(template.needsConfirmedDate ? "Change date" : "Reschedule") {
                        datePurpose = .reschedule
                        pickedDate = GlowPlanDates.date(from: occurrence.localDate, calendar: store.calendar) ?? Date()
                        showingDatePicker = true
                    }
                    .buttonStyle(GlowPlanChipButtonStyle())
                }
                if template.easierAlternativeID != nil, occurrence.status != .completed {
                    Button("Easier option") { store.replaceWithEasier(actionID: action.id) }
                        .buttonStyle(GlowPlanChipButtonStyle())
                }
                if template.category == .foundations {
                    Button("I already do this") { store.setAlreadyHandled(actionID: action.id, true) }
                        .buttonStyle(GlowPlanChipButtonStyle())
                }
                Button("Remove", role: .destructive) { confirmingRemove = true }
                    .buttonStyle(GlowPlanChipButtonStyle(destructive: true))
            }
        }
    }

    private func decide(_ decision: GlowPlanDecision, action: GlowPlanAction) {
        if decision == .booked {
            datePurpose = .booking
            pickedDate = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()
            showingDatePicker = true
            return
        }
        store.complete(occurrence, decision: decision)
        AIscendHaptics.success()
    }

    private func datePickerSheet(action: GlowPlanAction) -> some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                Text(datePurpose == .booking
                     ? "Enter the date you actually booked. Nothing is assumed until you confirm it."
                     : "Pick a new date. Steps that depend on this one move with it.")
                    .font(.system(size: 14))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                DatePicker("Date", selection: $pickedDate, in: Date()..., displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .tint(AIscendTheme.Colors.accentGlow)
                Spacer()
            }
            .padding(AIscendTheme.Spacing.large)
            .background(AIscendTheme.Colors.appBackground.ignoresSafeArea())
            .navigationTitle(datePurpose == .booking ? "Booking date" : "Reschedule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showingDatePicker = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let key = GlowPlanDates.key(for: pickedDate, calendar: store.calendar)
                        if datePurpose == .booking {
                            store.recordBooking(occurrence, appointmentDate: key)
                        } else {
                            store.reschedule(actionID: action.id, to: key)
                        }
                        showingDatePicker = false
                    }
                }
            }
        }
        .presentationDetents([.large])
        .preferredColorScheme(.dark)
    }
}

struct GlowPlanChipButtonStyle: ButtonStyle {
    var prominent = false
    var destructive = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(destructive ? AIscendTheme.Colors.error : (prominent ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 36)
            .background(
                Capsule().fill(prominent ? AIscendTheme.Colors.accentPrimary.opacity(0.45) : Color.white.opacity(0.07))
            )
            .overlay(Capsule().stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Wraps chips onto as many lines as needed.
struct GlowPlanFlowRow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                y += rowHeight + spacing
                x = 0
                rowHeight = 0
            }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: min(maxX, width), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            // Same wrap rule as sizeThatFits, with a hair of slack: bounds come back
            // pixel-rounded, and wrapping on that rounding put chips on a line the
            // measured height never included (they overlapped whatever sat below).
            if x > bounds.minX, x + size.width > bounds.maxX + 1 {
                y += rowHeight + spacing
                x = bounds.minX
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Value card

/// One concise card under the first useful starter actions. Copy follows the real access state.
struct GlowPlanValueCard: View {
    @ObservedObject var store: GlowPlanStore
    let onStartScan: () -> Void
    let onUnlock: () -> Void

    @State private var showsComparison = false

    private var isGated: Bool { store.renderState == .gatedPreview }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text(isGated ? "Turn your scan into your next steps." : "Your basics are covered. Make the next steps yours.")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(isGated
                 ? "Get a personalised schedule based on your results: what to try, how to do it, and when to maintain it."
                 : "Scan your face to build a day-by-day plan around your results and goals—with relevant grooming and styling steps, clear priorities, and weekly maintenance.")
                .font(.system(size: 14))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if !isGated, store.entitlement == .gated {
                Text("The face scan is free. Building the personalised plan from it is part of Premium.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if isGated { previewBlock }

            DisclosureGroup(isExpanded: $showsComparison) {
                comparisonTable.padding(.top, 8)
            } label: {
                Text("Basic vs personalised")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
            .tint(AIscendTheme.Colors.textSecondary)

            Button {
                store.trackCTA(isGated ? .unlockPlan : .startScan, source: "value_card")
                isGated ? onUnlock() : onStartScan()
            } label: {
                AIscendButtonLabel(title: isGated ? "Unlock my personalised plan" : "Start my scan", leadingSymbol: isGated ? "sparkles" : "faceid")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))

            Button(isGated ? "Keep basic routine" : "Continue with basics") {
                store.dismissValueCard()
            }
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.textSecondary)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 44)
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .aiscendPanel(.elevated)
    }

    @ViewBuilder
    private var previewBlock: some View {
        if let preview = store.preview() {
            VStack(alignment: .leading, spacing: 6) {
                GlowPlanBasisChip(basis: preview.action.basis)
                Text(preview.template.title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(preview.action.reason)
                    .font(.system(size: 13))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let first = (preview.action.tailoredSteps ?? preview.template.steps).first {
                    Text("First step: \(first)")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if preview.projectCount > 1 {
                    Text("\(preview.projectCount) projects selected from your scan and goals.")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                }
            }
            .padding(AIscendTheme.Spacing.small)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("EXAMPLE — NOT ABOUT YOU")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                Text("“Your scan read your face shape as round, and you picked hair. You'll test more height on top with closer sides before changing your cut.”")
                    .font(.system(size: 13))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Your own plan uses your scan and the goals you choose.")
                    .font(.system(size: 12))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(AIscendTheme.Spacing.small)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private static let rows: [(String, String, String)] = [
        ("Daily checklist and completion tracking", "Included", "Included"),
        ("General weekly/monthly upkeep", "Simple reminders", "Relevant scheduled maintenance"),
        ("Priorities based on usable scan findings", "Not included", "Included"),
        ("Grooming/style actions selected for your goals", "General starting points", "Selected for your findings and preferences"),
        ("Why each personalised action was chosen", "General explanation", "Linked observation/preference and rationale"),
        ("Multi-step projects and 60-day schedule", "Not included", "Included where appropriate"),
        ("Plan updates using new scans and feedback", "Not included", "Included, preserving progress")
    ]

    private var comparisonTable: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Self.rows.indices, id: \.self) { index in
                let row = Self.rows[index]
                VStack(alignment: .leading, spacing: 3) {
                    Text(row.0)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    HStack(alignment: .top) {
                        Text("Basic: \(row.1)")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("Personal: \(row.2)")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}
