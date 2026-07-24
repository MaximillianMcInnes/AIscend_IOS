//
//  BloodworkDocumentsView.swift
//  AIscend
//

import SwiftUI
import UniformTypeIdentifiers

#if canImport(UIKit)
import UIKit
#endif

struct BloodworkDocumentsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var service: ProtocolTrackerService

    @State private var showingAddTest = false
    @State private var showingUpload = false
    @State private var showingCompare = false
    @State private var toastMessage: String?

    private var sortedTests: [BloodTest] {
        service.bloodTests.sorted { $0.testDate > $1.testDate }
    }

    private var latestTest: BloodTest? {
        sortedTests.first
    }

    private var previousTest: BloodTest? {
        sortedTests.dropFirst().first
    }

    private var outOfRangeMarkers: [BloodMarker] {
        latestTest.map(BloodworkAnalytics.getOutOfRangeMarkers) ?? []
    }

    private var improvingMarkers: [BloodMarker] {
        guard let latestTest else { return [] }
        return BloodworkAnalytics.getImprovingMarkers(currentTest: latestTest, previousTest: previousTest)
    }

    private var worseningMarkers: [BloodMarker] {
        guard let latestTest else { return [] }
        return BloodworkAnalytics.getWorseningMarkers(currentTest: latestTest, previousTest: previousTest)
    }

    private var nextRetestDate: Date? {
        guard let latest = latestTest?.testDate else { return nil }
        return Calendar.current.date(byAdding: .day, value: 90, to: latest)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    topBar
                    hero
                    summaryGrid
                    actionRow

                    if service.isLoading {
                        ProtocolTrackerSkeletonRows(count: 3)
                    } else if sortedTests.isEmpty {
                        BloodworkEmptyState {
                            showingAddTest = true
                        }
                    } else {
                        BloodInsightCard(insights: BloodworkAnalytics.insights(for: sortedTests))
                        BloodCategoryOverview(tests: sortedTests)
                        outOfRangeTrend
                        panelTrendCards
                        recentTests
                    }

                    BloodworkDisclaimer()
                }
                .padding(.horizontal, 22)
                .padding(.top, 26)
                .padding(.bottom, ProtocolTrackerTheme.tabBarClearance)
            }
            .toolbar(.hidden, for: .navigationBar)

            if let toastMessage {
                Text(toastMessage)
                    .font(.system(size: 12, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Capsule(style: .continuous).fill(ProtocolTrackerTheme.card.opacity(0.98)))
                    .overlay(Capsule(style: .continuous).stroke(ProtocolTrackerTheme.borderStrong, lineWidth: 1))
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $showingAddTest) {
            AddBloodTestFlow(service: service) { message in
                showToast(message)
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingUpload) {
            BloodworkUploadReviewView(service: service) { message in
                showToast(message)
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingCompare) {
            BloodTestCompareView(tests: sortedTests)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                showingAddTest = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.white.opacity(0.07)))
                    .overlay(Circle().stroke(ProtocolTrackerTheme.borderStrong, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add blood test")
        }
        .padding(.bottom, 18)
    }

    private var hero: some View {
        ProtocolTrackerHeroCard(accent: ProtocolTrackerTheme.accentBlue) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Blood Work")
                            .font(.system(size: 34, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)

                        Text("Track biomarkers, trends, and health signals over time.")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    }

                    Spacer()

                    Image(systemName: "waveform.path.ecg.rectangle.fill")
                        .font(.system(size: 22, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                        .frame(width: 48, height: 48)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(ProtocolTrackerTheme.accentBlue.opacity(0.14)))
                }

                Text("Educational tracking only. Reference ranges differ by lab, sex, age, method, and unit.")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var summaryGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            BloodSummaryCard(title: "Tests", value: "\(sortedTests.count)", detail: "uploaded/logged", symbol: "doc.text.fill", tint: ProtocolTrackerTheme.accentBlue)
            BloodSummaryCard(title: "Out of range", value: "\(outOfRangeMarkers.count)", detail: "latest markers", symbol: "exclamationmark.triangle.fill", tint: ProtocolTrackerTheme.warning)
            BloodSummaryCard(title: "Improving", value: "\(improvingMarkers.count)", detail: "vs previous", symbol: "arrow.up.right", tint: ProtocolTrackerTheme.accentGreen)
            BloodSummaryCard(title: "Worsening", value: "\(worseningMarkers.count)", detail: "trend worth monitoring", symbol: "arrow.down.right", tint: ProtocolTrackerTheme.accentRed)
            BloodSummaryCard(title: "Next retest", value: nextRetestDate?.formatted(.dateTime.month(.abbreviated).day()) ?? "Set", detail: "suggested cadence", symbol: "calendar.badge.clock", tint: ProtocolTrackerTheme.accentPurple)
                .gridCellColumns(2)
        }
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            bloodAction("Add Blood Test", "plus.circle.fill") { showingAddTest = true }
            bloodAction("Upload PDF / Image", "arrow.up.doc.fill") { showingUpload = true }
            bloodAction("Compare Tests", "rectangle.split.2x1.fill") { showingCompare = true }
        }
    }

    private var outOfRangeTrend: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 14) {
                BloodSectionHeader(title: "Out-of-range count over time", detail: "Based on user-entered lab ranges")
                BloodMarkerTrendChart(points: sortedTests.reversed().map { test in
                    BloodChartPoint(date: test.testDate, value: Double(test.outOfRangeCount), label: test.testName)
                }, tint: ProtocolTrackerTheme.warning)
            }
        }
    }

    private var panelTrendCards: some View {
        VStack(spacing: 12) {
            BloodPanelTrendCard(title: "Hormone panel trend", categories: [.hormones], tests: sortedTests, tint: ProtocolTrackerTheme.accentPurple)
            BloodPanelTrendCard(title: "Lipid panel trend", categories: [.lipids], tests: sortedTests, tint: ProtocolTrackerTheme.accentGreen)
            BloodPanelTrendCard(title: "Liver / kidney safety trend", categories: [.liver, .kidney], tests: sortedTests, tint: ProtocolTrackerTheme.warning)
        }
    }

    private var recentTests: some View {
        VStack(alignment: .leading, spacing: 12) {
            BloodSectionHeader(title: "Recent blood tests", detail: "Open a test to review markers")

            ForEach(sortedTests) { test in
                NavigationLink {
                    BloodTestDetailView(service: service, test: test)
                } label: {
                    BloodTestCard(test: test)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func bloodAction(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .black))
                Text(title)
                    .font(.system(size: 10, weight: .black))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 70)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(ProtocolTrackerTheme.card.opacity(0.94)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(ProtocolTrackerTheme.borderStrong, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func showToast(_ message: String) {
        withAnimation(.easeInOut(duration: 0.2)) {
            toastMessage = message
        }
        Task {
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.2)) {
                    toastMessage = nil
                }
            }
        }
    }
}

private struct BloodSummaryCard: View {
    let title: String
    let value: String
    let detail: String
    let symbol: String
    let tint: Color

    var body: some View {
        ProtocolTrackerGlassCard(padding: 15) {
            VStack(alignment: .leading, spacing: 13) {
                HStack {
                    Image(systemName: symbol)
                        .font(.system(size: 14, weight: .black))
                        .foregroundStyle(tint)
                    Spacer()
                }

                Text(value)
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 12, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    Text(detail)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(ProtocolTrackerTheme.textMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct BloodTestCard: View {
    let test: BloodTest

    var body: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: test.source == .manual ? "list.clipboard.fill" : "doc.text.magnifyingglass")
                        .font(.system(size: 18, weight: .black))
                        .foregroundStyle(test.status == .normal ? ProtocolTrackerTheme.accentGreen : ProtocolTrackerTheme.warning)
                        .frame(width: 42, height: 42)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))

                    VStack(alignment: .leading, spacing: 4) {
                        Text(test.testName)
                            .font(.system(size: 18, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                            .lineLimit(1)
                        Text("\(test.labName.isEmpty ? "Lab not set" : test.labName) - \(test.testDate.formatted(.dateTime.month(.abbreviated).day().year()))")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    }

                    Spacer()

                    MarkerFlagBadge(flag: test.outOfRangeCount == 0 ? .normal : .unknown, titleOverride: test.outOfRangeCount == 0 ? nil : "\(test.outOfRangeCount) out")
                }

                HStack(spacing: 8) {
                    chip("\(test.markers.count) markers")
                    chip(test.fastingStatus.title)
                    chip(test.source.title)
                }
            }
        }
    }

    private func chip(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .black))
            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(Capsule(style: .continuous).fill(Color.white.opacity(0.06)))
    }
}

private struct MarkerCard: View {
    let marker: BloodMarker
    let history: [BloodChartPoint]

    var body: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(marker.name)
                            .font(.system(size: 17, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        Text(marker.category.title)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    }
                    Spacer()
                    MarkerFlagBadge(flag: marker.flag)
                }

                HStack(alignment: .firstTextBaseline) {
                    Text(marker.valueLabel)
                        .font(.system(size: 24, weight: .black, design: .rounded))
                        .foregroundStyle(color(for: marker.flag))
                    Spacer()
                    trendLabel
                }

                Text(marker.referenceLabel)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)

                if history.count > 1 {
                    BloodMarkerTrendChart(points: history, tint: color(for: marker.flag))
                        .frame(height: 54)
                }

                if !marker.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(marker.notes)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                }
            }
        }
    }

    @ViewBuilder
    private var trendLabel: some View {
        if marker.trend == .new {
            Text("New")
                .font(.system(size: 12, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textMuted)
        } else {
            Text("\(marker.trend.title) \(marker.percentChange.map { abs($0).formatted(.number.precision(.fractionLength(0...1))) + "%" } ?? "")")
                .font(.system(size: 12, weight: .black))
                .foregroundStyle(marker.trend == .up ? ProtocolTrackerTheme.accentGreen : ProtocolTrackerTheme.warning)
        }
    }

    private func color(for flag: BloodMarkerFlag) -> Color {
        switch flag {
        case .low, .high:
            ProtocolTrackerTheme.warning
        case .normal:
            ProtocolTrackerTheme.accentGreen
        case .unknown:
            ProtocolTrackerTheme.textSecondary
        }
    }
}

private struct MarkerFlagBadge: View {
    let flag: BloodMarkerFlag
    var titleOverride: String?

    var body: some View {
        Text(titleOverride ?? flag.title)
            .font(.system(size: 11, weight: .black))
            .foregroundStyle(tint)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(Capsule(style: .continuous).fill(tint.opacity(0.13)))
    }

    private var tint: Color {
        switch flag {
        case .low, .high:
            ProtocolTrackerTheme.warning
        case .normal:
            ProtocolTrackerTheme.accentGreen
        case .unknown:
            ProtocolTrackerTheme.accentBlue
        }
    }
}

private struct AddBloodTestFlow: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var service: ProtocolTrackerService
    let onComplete: (String) -> Void

    @State private var step = 0
    @State private var testName = ""
    @State private var labName = ""
    @State private var testDate = Date.now
    @State private var fastingStatus: BloodTestFastingStatus = .unknown
    @State private var notes = ""
    @State private var markers: [BloodMarker] = []
    @State private var editingMarker: BloodMarker?
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    flowActionBar
                    stepHeader

                    switch step {
                    case 0:
                        metadataStep
                    case 1:
                        markersStep
                    default:
                        reviewStep
                    }

                    BloodworkDisclaimer()
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 34)
            }
            .background(ProtocolTrackerTheme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $editingMarker) { marker in
                AddMarkerModal(initialMarker: marker) { updated in
                    if let index = markers.firstIndex(where: { $0.markerId == marker.markerId }) {
                        markers[index] = updated
                    } else {
                        markers.append(updated)
                    }
                    editingMarker = nil
                }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
        }
    }

    private var flowActionBar: some View {
        HStack {
            Button("Cancel") { dismiss() }
                .font(.system(size: 13, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
            Spacer()
            Text("Add Blood Test")
                .font(.system(size: 15, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
            Spacer()
            Button(step == 2 ? (isSaving ? "Saving" : "Save") : "Next") {
                advance()
            }
            .font(.system(size: 13, weight: .black))
            .foregroundStyle(canAdvance && !isSaving ? ProtocolTrackerTheme.accentBlue : ProtocolTrackerTheme.textMuted)
            .disabled(!canAdvance || isSaving)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.055)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(ProtocolTrackerTheme.border, lineWidth: 1))
    }

    private var stepHeader: some View {
        HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { index in
                Capsule(style: .continuous)
                    .fill(index <= step ? ProtocolTrackerTheme.accentBlue : Color.white.opacity(0.08))
                    .frame(height: 6)
            }
        }
    }

    private var metadataStep: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 14) {
                BloodSectionHeader(title: "Test metadata", detail: "Enter the lab context exactly as you want it tracked.")
                labeledField("Test name", text: $testName)
                labeledField("Lab name", text: $labName)
                DatePicker("Test date", selection: $testDate, displayedComponents: .date)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    .tint(ProtocolTrackerTheme.accentBlue)
                Picker("Fasting status", selection: $fastingStatus) {
                    ForEach(BloodTestFastingStatus.allCases) { status in
                        Text(status.title).tag(status)
                    }
                }
                .pickerStyle(.segmented)
                labeledField("Notes", text: $notes, axis: .vertical)
            }
        }
    }

    private var markersStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            ProtocolTrackerGlassCard {
                HStack {
                    BloodSectionHeader(title: "Markers", detail: "Add value, unit, and the lab-provided range.")
                    Spacer()
                    Button {
                        editingMarker = BloodMarker(
                            markerId: UUID().uuidString,
                            name: "",
                            category: .hormones,
                            value: 0,
                            unit: "",
                            referenceMin: nil,
                            referenceMax: nil,
                            referenceText: "",
                            optimalMin: nil,
                            optimalMax: nil,
                            flag: .unknown,
                            previousValue: nil,
                            trend: .new,
                            percentChange: nil,
                            notes: ""
                        )
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(ProtocolTrackerTheme.accentBlue.opacity(0.22)))
                    }
                    .buttonStyle(.plain)
                }
            }

            if markers.isEmpty {
                BloodworkEmptyState(title: "No markers yet", message: "Add the markers from your lab report. AIScend will flag values only against the ranges you enter.") {
                    editingMarker = BloodMarker(markerId: UUID().uuidString, name: "", category: .hormones, value: 0, unit: "", referenceMin: nil, referenceMax: nil, referenceText: "", optimalMin: nil, optimalMax: nil, flag: .unknown, previousValue: nil, trend: .new, percentChange: nil, notes: "")
                }
            } else {
                ForEach(markers) { marker in
                    Button {
                        editingMarker = marker
                    } label: {
                        MarkerCard(marker: marker, history: [])
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var reviewStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            BloodTestCard(test: draftTest)
            ForEach(BloodworkAnalytics.groupMarkersByCategory(draftTest.markers), id: \.category) { group in
                ProtocolTrackerGlassCard {
                    VStack(alignment: .leading, spacing: 12) {
                        BloodSectionHeader(title: group.category.title, detail: "\(group.markers.count) markers")
                        ForEach(group.markers) { marker in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(marker.name)
                                        .font(.system(size: 14, weight: .black))
                                        .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                                    Text(marker.referenceLabel)
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(ProtocolTrackerTheme.textMuted)
                                }
                                Spacer()
                                Text(marker.valueLabel)
                                    .font(.system(size: 13, weight: .black, design: .rounded))
                                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                                MarkerFlagBadge(flag: marker.flag)
                            }
                        }
                    }
                }
            }
        }
    }

    private var draftTest: BloodTest {
        let hydrated = BloodworkAnalytics.hydratedMarkers(markers, previousTests: service.bloodTests, testDate: testDate, userId: service.userId)
        let hasAttention = hydrated.contains { $0.flag == .low || $0.flag == .high }
        return BloodTest(
            id: UUID().uuidString,
            userId: service.userId,
            testName: normalizedTestName,
            labName: labName.trimmingCharacters(in: .whitespacesAndNewlines),
            testDate: testDate,
            createdAt: .now,
            updatedAt: .now,
            fastingStatus: fastingStatus,
            notes: notes,
            source: .manual,
            status: hasAttention ? .attention : .normal,
            markers: hydrated
        )
    }

    private var normalizedTestName: String {
        let trimmed = testName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Blood Work" : trimmed
    }

    private var canAdvance: Bool {
        switch step {
        case 0:
            return !normalizedTestName.isEmpty
        case 1:
            return !markers.isEmpty
        default:
            return !markers.isEmpty
        }
    }

    private func advance() {
        if step < 2 {
            step += 1
            return
        }
        save()
    }

    private func save() {
        isSaving = true
        let test = draftTest
        Task {
            await service.addBloodTest(test)
            await MainActor.run {
                isSaving = false
                onComplete("Blood test saved.")
                dismiss()
            }
        }
    }

    private func labeledField(_ title: String, text: Binding<String>, axis: Axis = .horizontal) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 11, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textMuted)
            TextField(title, text: text, axis: axis)
                .lineLimit(axis == .vertical ? 3...5 : 1...1)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                .padding(13)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
        }
    }
}

private struct AddMarkerModal: View {
    @Environment(\.dismiss) private var dismiss
    @State private var marker: BloodMarker
    @State private var search = ""
    let onSave: (BloodMarker) -> Void

    init(initialMarker: BloodMarker, onSave: @escaping (BloodMarker) -> Void) {
        _marker = State(initialValue: initialMarker)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    markerActionBar
                    searchCard
                    valueCard
                    rangeCard
                    notesCard
                    BloodworkDisclaimer()
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 32)
            }
            .background(ProtocolTrackerTheme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var markerActionBar: some View {
        HStack {
            Button("Cancel") { dismiss() }
                .font(.system(size: 13, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
            Spacer()
            Text("Add Marker")
                .font(.system(size: 15, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
            Spacer()
            Button("Save") {
                saveMarker()
            }
            .font(.system(size: 13, weight: .black))
            .foregroundStyle(canSaveMarker ? ProtocolTrackerTheme.accentBlue : ProtocolTrackerTheme.textMuted)
            .disabled(!canSaveMarker)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.055)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(ProtocolTrackerTheme.border, lineWidth: 1))
    }

    private var canSaveMarker: Bool {
        !marker.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        && !marker.unit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func saveMarker() {
        var updated = marker
        updated.flag = BloodworkAnalytics.calculateMarkerFlag(value: marker.value, referenceMin: marker.referenceMin, referenceMax: marker.referenceMax)
        if updated.markerId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            updated.markerId = BloodworkAnalytics.normalized(updated.name)
        }
        onSave(updated)
        dismiss()
    }

    private var searchCard: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                BloodSectionHeader(title: "Marker", detail: "Search definitions or enter a custom marker.")
                textField("Search marker by name", text: $search)
                textField("Name", text: $marker.name)
                Picker("Category", selection: $marker.category) {
                    ForEach(BloodworkCategory.allCases) { category in
                        Text(category.title).tag(category)
                    }
                }
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)

                ForEach(BloodMarkerDefinitionSeed.match(for: search).prefix(5)) { definition in
                    Button {
                        marker.markerId = definition.markerId
                        marker.name = definition.name
                        marker.category = definition.category
                        marker.unit = definition.commonUnits.first ?? marker.unit
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(definition.name)
                                    .font(.system(size: 13, weight: .black))
                                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                                Text(definition.category.title)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(ProtocolTrackerTheme.textMuted)
                            }
                            Spacer()
                            Image(systemName: "plus.circle.fill")
                                .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private var valueCard: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                BloodSectionHeader(title: "Value", detail: "Use the unit shown on your report.")
                numberField("Value", value: $marker.value)
                textField("Unit", text: $marker.unit)
            }
        }
    }

    private var rangeCard: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                BloodSectionHeader(title: "Reference range", detail: "Enter lab-provided range or text.")
                optionalNumberField("Reference min", value: $marker.referenceMin)
                optionalNumberField("Reference max", value: $marker.referenceMax)
                textField("Reference text", text: $marker.referenceText)
                optionalNumberField("Optimal min", value: $marker.optimalMin)
                optionalNumberField("Optimal max", value: $marker.optimalMax)
            }
        }
    }

    private var notesCard: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                BloodSectionHeader(title: "Notes", detail: "Optional context, not interpretation.")
                textField("Notes", text: $marker.notes, axis: .vertical)
            }
        }
    }

    private func textField(_ title: String, text: Binding<String>, axis: Axis = .horizontal) -> some View {
        TextField(title, text: text, axis: axis)
            .lineLimit(axis == .vertical ? 3...5 : 1...1)
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
            .padding(13)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
    }

    private func numberField(_ title: String, value: Binding<Double>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
            Spacer()
            TextField(title, value: value, format: .number)
                .keyboardType(.decimalPad)
                .font(.system(size: 14, weight: .black, design: .rounded))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                .multilineTextAlignment(.trailing)
        }
        .padding(13)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
    }

    private func optionalNumberField(_ title: String, value: Binding<Double?>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
            Spacer()
            TextField(title, value: value, format: .number)
                .keyboardType(.decimalPad)
                .font(.system(size: 14, weight: .black, design: .rounded))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                .multilineTextAlignment(.trailing)
        }
        .padding(13)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
    }
}

private struct BloodTestDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var service: ProtocolTrackerService
    let test: BloodTest
    @State private var copiedCSV = false

    private var sortedTests: [BloodTest] {
        service.bloodTests.sorted { $0.testDate < $1.testDate }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                detailHeader
                BloodTestCard(test: test)
                actionRow
                estimatedActiveLevelsOnTestDate

                ForEach(BloodworkAnalytics.groupMarkersByCategory(test.markers), id: \.category) { group in
                    VStack(alignment: .leading, spacing: 12) {
                        BloodSectionHeader(title: group.category.title, detail: "\(group.markers.count) markers")
                        ForEach(group.markers) { marker in
                            NavigationLink {
                                BiomarkerDetailView(markerName: marker.name, tests: sortedTests)
                            } label: {
                                MarkerCard(marker: marker, history: history(for: marker.name))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                BloodworkDisclaimer()
            }
            .padding(.horizontal, 22)
            .padding(.top, 24)
            .padding(.bottom, ProtocolTrackerTheme.tabBarClearance)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var detailHeader: some View {
        HStack(alignment: .center) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 14, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.white.opacity(0.07)))
                    .overlay(Circle().stroke(ProtocolTrackerTheme.border, lineWidth: 1))
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 3) {
                Text(test.testName)
                    .font(.system(size: 22, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                Text("Blood work detail")
                    .font(.system(size: 11, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textMuted)
            }

            Spacer()
        }
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            detailAction("Edit test", "pencil") {}
            detailAction("Delete test", "trash.fill") {
                Task {
                    await service.deleteBloodTest(test)
                    dismiss()
                }
            }
            detailAction(copiedCSV ? "CSV copied" : "Export CSV", "square.and.arrow.up") {
                exportCSV()
            }
        }
    }

    private func detailAction(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 11, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(ProtocolTrackerTheme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var estimatedActiveLevelsOnTestDate: some View {
        let contexts = ActiveLevelCalculator.bloodTestLevelContexts(
            protocols: service.protocols,
            logs: service.doseLogs,
            testDate: test.testDate
        )

        return ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 13) {
                BloodSectionHeader(title: "Estimated active levels on test date", detail: "Possible context - not proof of cause")

                if contexts.isEmpty {
                    Text("No active protocols were available to model alongside this blood test.")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                } else {
                    ForEach(contexts) { context in
                        bloodLevelContextRow(context)
                    }
                }

                Text("Level modelling is an approximation based on dose logs and half-life assumptions. It does not represent measured blood concentration and should not be used to make medical decisions.")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func bloodLevelContextRow(_ context: BloodTestLevelContext) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(context.compoundName)
                        .font(.system(size: 14, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    Text(lastDoseLine(for: context))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(ProtocolTrackerTheme.textMuted)
                }
                Spacer()
                confidenceBadge(context.confidence)
            }

            HStack(spacing: 8) {
                miniMetric("Estimate", context.estimatedActiveAmount.map { "\($0.formatted(.number.precision(.fractionLength(0...2)))) \(context.doseUnit)" } ?? "Cannot estimate")
                miniMetric("Relative", context.relativeLevelPercent.map { "\($0.formatted(.number.precision(.fractionLength(0...0))))%" } ?? "Insufficient data")
            }

            Text(context.reason)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(ProtocolTrackerTheme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(ProtocolTrackerTheme.border, lineWidth: 1))
    }

    private func miniMetric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 10, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textMuted)
            Text(value)
                .font(.system(size: 12, weight: .black, design: .rounded))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.045)))
    }

    private func lastDoseLine(for context: BloodTestLevelContext) -> String {
        guard let hours = context.hoursSinceLastDose, let lastDose = context.lastDoseAt else {
            return "Last dose before test unknown"
        }

        let timing = hours < 24
            ? "\(hours.formatted(.number.precision(.fractionLength(0...1))))h before test"
            : "\((hours / 24).formatted(.number.precision(.fractionLength(0...1))))d before test"
        return "Last dose \(lastDose.formatted(.dateTime.month(.abbreviated).day().hour().minute())) - \(timing)"
    }

    private func confidenceBadge(_ confidence: LevelModelConfidence) -> some View {
        let tint: Color = switch confidence {
        case .high: ProtocolTrackerTheme.accentGreen
        case .medium: ProtocolTrackerTheme.warning
        case .low: ProtocolTrackerTheme.accentRed
        }

        return Text("\(confidence.title) confidence")
            .font(.system(size: 10, weight: .black))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Capsule(style: .continuous).fill(tint.opacity(0.13)))
    }

    private func history(for markerName: String) -> [BloodChartPoint] {
        sortedTests.compactMap { test in
            guard let marker = test.markers.first(where: { BloodworkAnalytics.normalized($0.name) == BloodworkAnalytics.normalized(markerName) }) else {
                return nil
            }
            return BloodChartPoint(date: test.testDate, value: marker.value, label: marker.name)
        }
    }

    private func exportCSV() {
        let rows = ["marker,value,unit,reference,flag,trend,notes"]
            + test.markers.map { marker in
                [
                    marker.name,
                    marker.value.formatted(.number.precision(.fractionLength(0...3))),
                    marker.unit,
                    marker.referenceLabel,
                    marker.flag.rawValue,
                    marker.trend.rawValue,
                    marker.notes
                ]
                .map { $0.replacingOccurrences(of: "\"", with: "\"\"") }
                .map { "\"\($0)\"" }
                .joined(separator: ",")
            }
        let csv = rows.joined(separator: "\n")
        #if canImport(UIKit)
        UIPasteboard.general.string = csv
        #endif
        copiedCSV = true
    }
}

private struct BiomarkerDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let markerName: String
    let tests: [BloodTest]

    private var values: [(test: BloodTest, marker: BloodMarker)] {
        tests.compactMap { test in
            guard let marker = test.markers.first(where: { BloodworkAnalytics.normalized($0.name) == BloodworkAnalytics.normalized(markerName) }) else {
                return nil
            }
            return (test, marker)
        }
        .sorted { $0.test.testDate < $1.test.testDate }
    }

    private var latest: BloodMarker? { values.last?.marker }
    private var previous: BloodMarker? { values.dropLast().last?.marker }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                markerHeader
                ProtocolTrackerHeroCard(accent: ProtocolTrackerTheme.accentPurple) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(markerName)
                            .font(.system(size: 30, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        Text("Timeline, reference ranges, and educational context.")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    }
                }

                ProtocolTrackerGlassCard {
                    VStack(alignment: .leading, spacing: 14) {
                        BloodSectionHeader(title: "Timeline", detail: "\(values.count) historical values")
                        BloodMarkerTrendChart(points: values.map { BloodChartPoint(date: $0.test.testDate, value: $0.marker.value, label: $0.marker.unit) }, tint: ProtocolTrackerTheme.accentPurple)
                    }
                }

                trendAnalysis
                historicalValues
                educationalSection
                BloodworkDisclaimer()
            }
            .padding(.horizontal, 22)
            .padding(.top, 24)
            .padding(.bottom, ProtocolTrackerTheme.tabBarClearance)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var markerHeader: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 14, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.white.opacity(0.07)))
                    .overlay(Circle().stroke(ProtocolTrackerTheme.border, lineWidth: 1))
            }
            .buttonStyle(.plain)

            Text("Marker detail")
                .font(.system(size: 13, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)

            Spacer()
        }
    }

    private var trendAnalysis: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                BloodSectionHeader(title: "Trend analysis", detail: "Educational insight, not medical advice")
                metric("Latest", latest?.valueLabel ?? "No value")
                metric("Previous", previous?.valueLabel ?? "No previous value")
                if let latest, let previous {
                    metric("Absolute change", "\((latest.value - previous.value).formatted(.number.precision(.fractionLength(0...2)))) \(latest.unit)")
                    metric("Percentage change", BloodworkAnalytics.calculatePercentChange(current: latest.value, previous: previous.value).map { "\($0.formatted(.number.precision(.fractionLength(0...1))))%" } ?? "Requires another result")
                    metric("Direction", BloodworkAnalytics.calculateTrend(current: latest.value, previous: previous.value).title)
                }
            }
        }
    }

    private var historicalValues: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                BloodSectionHeader(title: "Historical values", detail: "Each row uses that test's lab range")
                ForEach(values, id: \.test.id) { item in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.test.testDate.formatted(.dateTime.month(.abbreviated).day().year()))
                                .font(.system(size: 13, weight: .black))
                                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                            Text(item.marker.referenceLabel)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(ProtocolTrackerTheme.textMuted)
                        }
                        Spacer()
                        Text(item.marker.valueLabel)
                            .font(.system(size: 13, weight: .black, design: .rounded))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        MarkerFlagBadge(flag: item.marker.flag)
                    }
                }
            }
        }
    }

    private var educationalSection: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                BloodSectionHeader(title: "Educational section", detail: "Speak to a clinician if concerned")
                Text("What this marker generally reflects")
                    .font(.system(size: 14, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                Text("This marker can provide health-awareness context when reviewed alongside your full lab panel, symptoms, history, and the lab's method-specific range.")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                Text("Why it may be tracked")
                    .font(.system(size: 14, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                Text("People track it to understand trends over time and prepare better questions for qualified clinicians.")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                Text("Limitations")
                    .font(.system(size: 14, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                Text("Single values can be affected by timing, hydration, recent training, illness, assay method, medications, and unit conversions.")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
            }
        }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textMuted)
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct BloodworkUploadReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var service: ProtocolTrackerService
    let onComplete: (String) -> Void

    @State private var showingFileImporter = false
    @State private var selectedURL: URL?
    @State private var source: BloodTestSource = .pdfUpload

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                uploadActionBar
                ProtocolTrackerHeroCard(accent: ProtocolTrackerTheme.accentBlue) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Upload PDF / Image")
                            .font(.system(size: 26, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        Text("Upload the file for storage, then confirm all markers manually before saving health data.")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    }
                }

                ProtocolTrackerGlassCard {
                    VStack(alignment: .leading, spacing: 14) {
                        Picker("Source", selection: $source) {
                            Text("PDF").tag(BloodTestSource.pdfUpload)
                            Text("Image").tag(BloodTestSource.imageUpload)
                        }
                        .pickerStyle(.segmented)

                        Button {
                            showingFileImporter = true
                        } label: {
                            Label(selectedURL?.lastPathComponent ?? "Choose file", systemImage: "paperclip")
                                .font(.system(size: 14, weight: .black))
                                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(14)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
                        }
                        .buttonStyle(.plain)
                    }
                }

                BloodworkDisclaimer()
                Spacer()
            }
            .padding(20)
            .background(ProtocolTrackerTheme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .fileImporter(isPresented: $showingFileImporter, allowedContentTypes: [.pdf, .image], allowsMultipleSelection: false) { result in
                if case let .success(urls) = result {
                    selectedURL = urls.first
                }
            }
        }
    }

    private var uploadActionBar: some View {
        HStack {
            Button("Cancel") { dismiss() }
                .font(.system(size: 13, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
            Spacer()
            Text("Upload")
                .font(.system(size: 15, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
            Spacer()
            Button("Save metadata") { saveMetadata() }
                .font(.system(size: 13, weight: .black))
                .foregroundStyle(selectedURL == nil ? ProtocolTrackerTheme.textMuted : ProtocolTrackerTheme.accentBlue)
                .disabled(selectedURL == nil)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.055)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(ProtocolTrackerTheme.border, lineWidth: 1))
    }

    private func saveMetadata() {
        guard let selectedURL else { return }
        let document = ProtocolTrackerDocument(
            id: "blood-upload-\(UUID().uuidString)",
            userId: service.userId,
            type: .bloodwork,
            fileUrl: selectedURL,
            title: selectedURL.deletingPathExtension().lastPathComponent,
            uploadedAt: .now,
            tags: ["bloodwork", source.rawValue, "ai_extraction_coming_soon"]
        )
        Task {
            await service.addDocument(document)
            await MainActor.run {
                onComplete("Upload metadata saved. Manual review required before adding markers.")
                dismiss()
            }
        }
    }
}

private struct BloodTestCompareView: View {
    @Environment(\.dismiss) private var dismiss
    let tests: [BloodTest]

    private var latest: BloodTest? { tests.first }
    private var previous: BloodTest? { tests.dropFirst().first }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    compareActionBar
                    if let latest, let previous {
                        BloodInsightCard(insights: [
                            "\(BloodworkAnalytics.getOutOfRangeMarkers(latest).count) markers are outside the latest lab reference range.",
                            "\(BloodworkAnalytics.getImprovingMarkers(currentTest: latest, previousTest: previous).count) markers improved compared with the previous test.",
                            "\(BloodworkAnalytics.getWorseningMarkers(currentTest: latest, previousTest: previous).count) markers are trend worth monitoring."
                        ])
                        BloodTestCard(test: latest)
                        BloodTestCard(test: previous)
                    } else {
                        BloodworkEmptyState(title: "Add another test", message: "Comparisons become more useful after 2+ blood test entries.") {}
                    }
                    BloodworkDisclaimer()
                }
                .padding(20)
            }
            .background(ProtocolTrackerTheme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var compareActionBar: some View {
        HStack {
            Text("Compare Tests")
                .font(.system(size: 18, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.white.opacity(0.07)))
            }
            .buttonStyle(.plain)
        }
    }
}

private struct BloodCategoryOverview: View {
    let tests: [BloodTest]

    private var latest: BloodTest? {
        tests.sorted { $0.testDate > $1.testDate }.first
    }

    var body: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 14) {
                BloodSectionHeader(title: "Category health overview", detail: "Latest test by marker group")
                ForEach(BloodworkCategory.allCases) { category in
                    let markers = latest?.markers.filter { $0.category == category } ?? []
                    if !markers.isEmpty {
                        HStack {
                            Text(category.title)
                                .font(.system(size: 12, weight: .black))
                                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                            Spacer()
                            Text("\(markers.filter { $0.flag == .low || $0.flag == .high }.count) outside / \(markers.count)")
                                .font(.system(size: 12, weight: .black))
                                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                        }
                        ProtocolTrackerProgressBar(value: Double(markers.filter { $0.flag == .normal }.count) / Double(max(markers.count, 1)), tint: ProtocolTrackerTheme.accentGreen)
                    }
                }
            }
        }
    }
}

private struct BloodInsightCard: View {
    let insights: [String]

    var body: some View {
        ProtocolTrackerHeroCard(accent: ProtocolTrackerTheme.accentPurple) {
            VStack(alignment: .leading, spacing: 12) {
                BloodSectionHeader(title: "Educational insights", detail: "Non-diagnostic trend notes")
                ForEach(insights, id: \.self) { insight in
                    Label(insight, systemImage: "sparkles")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

private struct BloodworkEmptyState: View {
    var title = "No blood work yet"
    var message = "Upload bloodwork to correlate biomarkers with protocols, or log a blood test manually when you have lab values."
    let action: () -> Void

    var body: some View {
        ProtocolTrackerEmptyStateCard(
            title: title,
            message: message,
            symbol: "drop.fill",
            actionTitle: "Add Blood Test",
            action: action
        )
    }
}

private struct BloodworkDisclaimer: View {
    var body: some View {
        ProtocolTrackerGlassCard(padding: 14) {
            Label(
                "AIScend is for tracking and education only. It does not diagnose, treat, or replace medical advice. Always discuss abnormal results with a qualified clinician.",
                systemImage: "cross.case.fill"
            )
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct BloodSectionHeader: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 15, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
            Text(detail)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
        }
    }
}

private struct BloodPanelTrendCard: View {
    let title: String
    let categories: [BloodworkCategory]
    let tests: [BloodTest]
    let tint: Color

    var body: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 14) {
                BloodSectionHeader(title: title, detail: "Average marker value per test")
                BloodMarkerTrendChart(points: points, tint: tint)
            }
        }
    }

    private var points: [BloodChartPoint] {
        tests.sorted { $0.testDate < $1.testDate }.compactMap { test in
            let values = test.markers.filter { categories.contains($0.category) }.map(\.value)
            guard !values.isEmpty else { return nil }
            return BloodChartPoint(date: test.testDate, value: values.reduce(0, +) / Double(values.count), label: test.testName)
        }
    }
}

private struct BloodChartPoint: Hashable {
    let date: Date
    let value: Double
    let label: String
}

private struct BloodMarkerTrendChart: View {
    let points: [BloodChartPoint]
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { proxy in
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.white.opacity(0.045))

                    Path { path in
                        let plotted = chartPoints(in: proxy.size)
                        guard let first = plotted.first else { return }
                        path.move(to: first)
                        for point in plotted.dropFirst() {
                            path.addLine(to: point)
                        }
                    }
                    .stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))

                    ForEach(Array(chartPoints(in: proxy.size).enumerated()), id: \.offset) { _, point in
                        Circle()
                            .fill(tint)
                            .frame(width: 7, height: 7)
                            .position(point)
                    }
                }
            }
            .frame(height: 86)

            if let latest = points.last {
                Text("\(latest.value.formatted(.number.precision(.fractionLength(0...2)))) latest")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(ProtocolTrackerTheme.textMuted)
            }
        }
    }

    private func chartPoints(in size: CGSize) -> [CGPoint] {
        guard !points.isEmpty else { return [] }
        let values = points.map(\.value)
        let minValue = values.min() ?? 0
        let maxValue = values.max() ?? 1
        let span = max(maxValue - minValue, 0.001)
        return points.enumerated().map { index, point in
            let x = points.count == 1 ? size.width / 2 : CGFloat(index) / CGFloat(points.count - 1) * max(size.width - 18, 1) + 9
            let normalized = (point.value - minValue) / span
            let y = size.height - 10 - CGFloat(normalized) * max(size.height - 20, 1)
            return CGPoint(x: x, y: y)
        }
    }
}
