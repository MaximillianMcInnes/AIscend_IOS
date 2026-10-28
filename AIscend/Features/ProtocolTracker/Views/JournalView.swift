//
//  JournalView.swift
//  AIscend
//

import SwiftUI

struct JournalView: View {
    @ObservedObject var service: ProtocolTrackerService
    @State private var searchText = ""
    @State private var showingWellbeingLog = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                header
                filterCard

                Text("Today")
                    .font(.system(size: 13, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    .padding(.top, 6)

                if service.journalEntries.isEmpty {
                    ProtocolTrackerGlassCard {
                        Text("No reflections yet. Add a wellbeing log to track hunger, mood, energy, sleep, appetite, nausea, and side effects.")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    }
                } else {
                    ForEach(filteredEntries) { entry in
                    journalCard(
                        title: entry.title,
                        time: entry.createdAt.formatted(.dateTime.hour().minute()),
                        body: entry.body,
                        tags: entry.tags,
                        related: relatedProtocols(for: entry)
                    )
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 30)
            .padding(.bottom, ProtocolTrackerTheme.tabBarClearance)
        }
        .sheet(isPresented: $showingWellbeingLog) {
            WellbeingLogView(service: service)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Journal")
                    .font(.system(size: 12, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)

                Text("Daily reflections")
                    .font(.system(size: 29, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
            }

            Spacer()

            Button {
                showingWellbeingLog = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.06)))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(ProtocolTrackerTheme.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private var filterCard: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 15) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(ProtocolTrackerTheme.textMuted)
                    TextField("Search entries...", text: $searchText)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                }

                Divider().overlay(ProtocolTrackerTheme.border)

                Text("Filter")
                    .font(.system(size: 11, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textMuted)

                HStack(spacing: 12) {
                    pill("All", selected: true)
                    pill("This Week", selected: false)
                    pill("This Month", selected: false)
                }

                Divider().overlay(ProtocolTrackerTheme.border)

                Text("Protocols")
                    .font(.system(size: 11, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textMuted)

                HStack(spacing: 10) {
                    pill("All", selected: true)
                    ForEach(service.protocols.prefix(3)) { protocolItem in
                        protocolPill(protocolItem.name, tint: ProtocolTrackerTheme.statusColor(for: protocolItem.status))
                    }
                }
            }
        }
    }

    private var filteredEntries: [JournalEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return service.journalEntries
            .filter { entry in
                query.isEmpty
                    || entry.title.lowercased().contains(query)
                    || entry.body.lowercased().contains(query)
                    || entry.tags.joined(separator: " ").lowercased().contains(query)
            }
            .sorted { $0.createdAt > $1.createdAt }
    }

    private func relatedProtocols(for entry: JournalEntry) -> String {
        let names = entry.relatedProtocolIds.compactMap { id in
            service.protocols.first { $0.id == id }?.name
        }
        return names.isEmpty ? "General wellbeing" : names.joined(separator: ", ")
    }

    private func journalCard(title: String, time: String, body: String, tags: [String], related: String) -> some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 13) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    Text(time)
                        .font(.system(size: 12, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.textMuted)
                }

                Text(body)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    ForEach(tags, id: \.self) { tag in
                        pill("#\(tag)", selected: false)
                    }
                }

                Divider().overlay(ProtocolTrackerTheme.border)

                Text("Related:  \(related)")
                    .font(.system(size: 12, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textMuted)
            }
        }
    }

    private func pill(_ title: String, selected: Bool) -> some View {
        Text(selected ? "checkmark \(title)" : title)
            .font(.system(size: 12, weight: .black))
            .foregroundStyle(selected ? ProtocolTrackerTheme.textPrimary : ProtocolTrackerTheme.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Capsule(style: .continuous).fill(selected ? Color.white.opacity(0.09) : Color.white.opacity(0.05)))
    }

    private func protocolPill(_ title: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            ProtocolTrackerStatusDot(color: tint, size: 5)
            Text(title)
        }
        .font(.system(size: 12, weight: .black))
        .foregroundStyle(ProtocolTrackerTheme.textSecondary)
    }
}

private struct WellbeingLogView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var service: ProtocolTrackerService

    @State private var protocolId = ""
    @State private var hunger = 5.0
    @State private var mood = 5.0
    @State private var energy = 5.0
    @State private var sleep = 5.0
    @State private var nausea = 1.0
    @State private var appetite = 5.0
    @State private var sideEffects = ""
    @State private var notes = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Protocol") {
                    Picker("Related protocol", selection: $protocolId) {
                        Text("General wellbeing").tag("")
                        ForEach(service.protocols) { protocolItem in
                            Text(protocolItem.name).tag(protocolItem.id)
                        }
                    }
                }

                Section("Ratings") {
                    ratingSlider("Hunger", value: $hunger)
                    ratingSlider("Mood", value: $mood)
                    ratingSlider("Energy", value: $energy)
                    ratingSlider("Sleep", value: $sleep)
                    ratingSlider("Nausea", value: $nausea)
                    ratingSlider("Appetite", value: $appetite)
                }

                Section("Notes") {
                    TextField("Side effects, comma separated", text: $sideEffects)
                    TextField("Notes", text: $notes, axis: .vertical)
                }

                Section {
                    Text("Track subjective markers only. AIscend does not diagnose symptoms or recommend protocol changes.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(ProtocolTrackerTheme.background.ignoresSafeArea())
            .navigationTitle("Wellbeing log")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                        dismiss()
                    }
                }
            }
        }
    }

    private func ratingSlider(_ title: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int(value.wrappedValue.rounded()))/10")
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: 1...10, step: 1)
                .tint(ProtocolTrackerTheme.accentBlue)
        }
    }

    private func save() {
        let linkedProtocol = service.protocols.first { $0.id == protocolId }
        let ratings = [
            "hunger": Int(hunger.rounded()),
            "mood": Int(mood.rounded()),
            "energy": Int(energy.rounded()),
            "sleep": Int(sleep.rounded()),
            "nausea": Int(nausea.rounded()),
            "appetite": Int(appetite.rounded())
        ]

        service.logWellbeing(
            WellbeingLog(
                userId: service.userId,
                protocolId: protocolId.isEmpty ? nil : protocolId,
                peptideId: linkedProtocol?.peptideId,
                ratings: ratings,
                sideEffects: sideEffects
                    .split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty },
                notes: notes
            )
        )
    }
}
