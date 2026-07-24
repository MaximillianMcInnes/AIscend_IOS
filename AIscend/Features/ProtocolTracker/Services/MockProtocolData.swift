//
//  MockProtocolData.swift
//  AIscend
//

import Foundation

enum MockProtocolData {
    static let userId = "mock-user"
    private static let calendar = Calendar.current
    private static let now = Date.now

    static let protocols: [AIScendProtocol] = [
        AIScendProtocol(
            id: "testosterone-cypionate",
            userId: userId,
            name: "Testosterone Cypionate",
            category: .hormone,
            doseAmount: 150,
            doseUnit: "mg",
            frequencyType: .customDays,
            frequencyDays: [1, 5],
            startDate: calendar.date(byAdding: .day, value: -93, to: now) ?? now,
            endDate: nil,
            halfLifeHours: 192,
            status: .active,
            notes: "Logged dose timing and response context only.",
            createdAt: calendar.date(byAdding: .day, value: -94, to: now) ?? now
        ),
        AIScendProtocol(
            id: "retatrutide",
            userId: userId,
            name: "Retatrutide",
            category: .glp1,
            doseAmount: 1,
            doseUnit: "mg",
            frequencyType: .weekly,
            frequencyDays: [2],
            startDate: calendar.date(byAdding: .day, value: -11, to: now) ?? now,
            endDate: calendar.date(byAdding: .day, value: 84, to: now),
            halfLifeHours: 144,
            status: .active,
            notes: "Tracking only. Review any changes with a professional.",
            createdAt: calendar.date(byAdding: .day, value: -12, to: now) ?? now
        ),
        AIScendProtocol(
            id: "bpc-157",
            userId: userId,
            name: "BPC-157",
            category: .recovery,
            doseAmount: 250,
            doseUnit: "mcg",
            frequencyType: .daily,
            frequencyDays: [1, 2, 3, 4, 5, 6, 7],
            startDate: calendar.date(byAdding: .day, value: -3, to: now) ?? now,
            endDate: calendar.date(byAdding: .day, value: 18, to: now),
            halfLifeHours: 6,
            status: .active,
            notes: "Recovery log context.",
            createdAt: calendar.date(byAdding: .day, value: -4, to: now) ?? now
        ),
        AIScendProtocol(
            id: "electrolytes",
            userId: userId,
            name: "Electrolytes",
            category: .supplement,
            doseAmount: 1,
            doseUnit: "serving",
            frequencyType: .daily,
            frequencyDays: [1, 2, 3, 4, 5, 6, 7],
            startDate: calendar.date(byAdding: .day, value: -45, to: now) ?? now,
            endDate: nil,
            halfLifeHours: nil,
            status: .active,
            notes: "Hydration support tracking.",
            createdAt: calendar.date(byAdding: .day, value: -45, to: now) ?? now
        ),
        AIScendProtocol(
            id: "tb-500",
            userId: userId,
            name: "TB-500",
            category: .recovery,
            doseAmount: 2,
            doseUnit: "mg",
            frequencyType: .weekly,
            frequencyDays: [5],
            startDate: calendar.date(byAdding: .day, value: -14, to: now) ?? now,
            endDate: calendar.date(byAdding: .day, value: 42, to: now),
            halfLifeHours: 48,
            status: .paused,
            notes: "Paused pending review.",
            createdAt: calendar.date(byAdding: .day, value: -16, to: now) ?? now
        ),
        AIScendProtocol(
            id: "skincare-routine",
            userId: userId,
            name: "Skincare routine",
            category: .skincare,
            doseAmount: 1,
            doseUnit: "routine",
            frequencyType: .daily,
            frequencyDays: [1, 2, 3, 4, 5, 6, 7],
            startDate: calendar.date(byAdding: .day, value: -60, to: now) ?? now,
            endDate: nil,
            halfLifeHours: nil,
            status: .active,
            notes: "AM and PM adherence.",
            createdAt: calendar.date(byAdding: .day, value: -60, to: now) ?? now
        ),
        AIScendProtocol(
            id: "vitamin-d3",
            userId: userId,
            name: "Vitamin D3",
            category: .supplement,
            doseAmount: 1,
            doseUnit: "softgel",
            frequencyType: .daily,
            frequencyDays: [1, 2, 3, 4, 5, 6, 7],
            startDate: calendar.date(byAdding: .day, value: -21, to: now) ?? now,
            endDate: nil,
            halfLifeHours: nil,
            status: .active,
            notes: "Supplement adherence only.",
            createdAt: calendar.date(byAdding: .day, value: -21, to: now) ?? now
        )
    ]

    static let doseLogs: [DoseLog] = [
        completedLog(id: "dose-testosterone-1", protocolId: "testosterone-cypionate", doseAmount: 150, doseUnit: "mg", daysAgo: 8),
        completedLog(id: "dose-testosterone-2", protocolId: "testosterone-cypionate", doseAmount: 150, doseUnit: "mg", daysAgo: 5),
        completedLog(id: "dose-retatrutide-1", protocolId: "retatrutide", doseAmount: 1, doseUnit: "mg", daysAgo: 7),
        completedLog(id: "dose-retatrutide-2", protocolId: "retatrutide", doseAmount: 1, doseUnit: "mg", daysAgo: 1),
        completedLog(id: "dose-bpc-1", protocolId: "bpc-157", doseAmount: 250, doseUnit: "mcg", daysAgo: 1),
        completedLog(id: "dose-tb-1", protocolId: "tb-500", doseAmount: 2, doseUnit: "mg", daysAgo: 8)
    ]

    static let inventoryItems: [InventoryItem] = [
        InventoryItem(id: "inv-ghk-cu", userId: userId, name: "GHK-Cu", category: .peptide, totalAmount: 250, remainingAmount: 248, unit: "mg", doseSize: 1, remainingDoses: 124, vialCount: 5, source: "Pharmacy", expiryDate: calendar.date(byAdding: .month, value: 8, to: now), lowStockThreshold: 8, reorderReminderDate: nil, createdAt: now),
        InventoryItem(id: "inv-retatrutide", userId: userId, name: "Retatrutide", category: .glp1, totalAmount: 50, remainingAmount: 46, unit: "mg", doseSize: 4.18, remainingDoses: 11, vialCount: 5, source: "Logged supplier", expiryDate: calendar.date(byAdding: .month, value: 5, to: now), lowStockThreshold: 3, reorderReminderDate: calendar.date(byAdding: .day, value: 10, to: now), createdAt: now),
        InventoryItem(id: "inv-bpc", userId: userId, name: "BPC-157", category: .recovery, totalAmount: 5_000, remainingAmount: 1_250, unit: "mcg", doseSize: 250, remainingDoses: 5, vialCount: 1, source: "Logged source", expiryDate: calendar.date(byAdding: .month, value: 2, to: now), lowStockThreshold: 6, reorderReminderDate: calendar.date(byAdding: .day, value: 4, to: now), createdAt: now),
        InventoryItem(id: "inv-electrolytes", userId: userId, name: "Electrolytes", category: .supplement, totalAmount: 30, remainingAmount: 18, unit: "servings", doseSize: 1, remainingDoses: 18, vialCount: 0, source: "Pantry", expiryDate: nil, lowStockThreshold: 7, reorderReminderDate: nil, createdAt: now),
        InventoryItem(id: "inv-vitamin-d3", userId: userId, name: "Vitamin D3", category: .supplement, totalAmount: 60, remainingAmount: 10, unit: "pills", doseSize: 1, remainingDoses: 10, vialCount: 0, source: "SantaCruz Med", expiryDate: calendar.date(byAdding: .month, value: 14, to: now), lowStockThreshold: 20, reorderReminderDate: nil, createdAt: now)
    ]

    static let metrics: [Metric] = [
        Metric(id: "metric-weight", userId: userId, type: .weight, value: 149.2, unit: "lb", loggedAt: now, protocolId: "retatrutide", notes: "Morning weigh-in"),
        Metric(id: "metric-waist", userId: userId, type: .waist, value: 30.8, unit: "in", loggedAt: calendar.date(byAdding: .day, value: -2, to: now) ?? now, protocolId: nil, notes: "Relaxed measurement"),
        Metric(id: "metric-energy", userId: userId, type: .energy, value: 7, unit: "/10", loggedAt: now, protocolId: nil, notes: "Steady"),
        Metric(id: "metric-sleep", userId: userId, type: .sleep, value: 7.4, unit: "h", loggedAt: now, protocolId: nil, notes: "Good recovery")
    ]

    static let bloodworkResults: [BloodworkResult] = [
        BloodworkResult(id: "bw-testosterone", userId: userId, testDate: calendar.date(byAdding: .day, value: -17, to: now) ?? now, markerName: "Total Testosterone", value: 720, unit: "ng/dL", rangeLow: 300, rangeHigh: 1000, status: .normal, category: .hormones, documentId: "doc-bloodwork"),
        BloodworkResult(id: "bw-alt", userId: userId, testDate: calendar.date(byAdding: .day, value: -17, to: now) ?? now, markerName: "ALT", value: 61, unit: "U/L", rangeLow: 7, rangeHigh: 56, status: .flaggedForReview, category: .liver, documentId: "doc-bloodwork"),
        BloodworkResult(id: "bw-hdl", userId: userId, testDate: calendar.date(byAdding: .day, value: -17, to: now) ?? now, markerName: "HDL", value: 39, unit: "mg/dL", rangeLow: 40, rangeHigh: 90, status: .low, category: .lipids, documentId: "doc-bloodwork")
    ]

    static var bloodTests: [BloodTest] {
        let latestDate = calendar.date(byAdding: .day, value: -17, to: now) ?? now
        let baselineDate = calendar.date(byAdding: .day, value: -108, to: now) ?? now
        let baseline = BloodTest(
            id: "blood-baseline",
            userId: userId,
            testName: "Baseline Performance Panel",
            labName: "AIScend Demo Lab",
            testDate: baselineDate,
            createdAt: baselineDate,
            updatedAt: baselineDate,
            fastingStatus: .fasted,
            notes: "Imported demo baseline. Educational tracking only.",
            source: .manual,
            status: .attention,
            markers: [
                bloodMarker("total-testosterone", "Total Testosterone", .hormones, 640, "ng/dL", 300, 1000, nil, .normal, nil),
                bloodMarker("free-testosterone", "Free Testosterone", .hormones, 118, "pg/mL", 46, 224, nil, .normal, nil),
                bloodMarker("hdl", "HDL", .lipids, 35, "mg/dL", 40, 90, nil, .low, nil),
                bloodMarker("ldl", "LDL", .lipids, 118, "mg/dL", 0, 130, nil, .normal, nil),
                bloodMarker("alt", "ALT", .liver, 44, "U/L", 7, 56, nil, .normal, nil),
                bloodMarker("creatinine", "Creatinine", .kidney, 1.05, "mg/dL", 0.7, 1.3, nil, .normal, nil),
                bloodMarker("vitamin-d", "Vitamin D", .vitaminsMinerals, 31, "ng/mL", 30, 100, nil, .normal, nil)
            ]
        )
        let latestRaw = BloodTest(
            id: "blood-latest",
            userId: userId,
            testName: "June Blood Work",
            labName: "AIScend Demo Lab",
            testDate: latestDate,
            createdAt: latestDate,
            updatedAt: latestDate,
            fastingStatus: .fasted,
            notes: "Review any outside-reference-range markers with a clinician.",
            source: .pdfUpload,
            status: .attention,
            markers: [
                bloodMarker("total-testosterone", "Total Testosterone", .hormones, 720, "ng/dL", 300, 1000, 640, .normal, 12.5),
                bloodMarker("free-testosterone", "Free Testosterone", .hormones, 142, "pg/mL", 46, 224, 118, .normal, 20.3),
                bloodMarker("estradiol", "Estradiol", .hormones, 34, "pg/mL", 15, 32, nil, .high, nil),
                bloodMarker("hdl", "HDL", .lipids, 39, "mg/dL", 40, 90, 35, .low, 11.4),
                bloodMarker("ldl", "LDL", .lipids, 104, "mg/dL", 0, 130, 118, .normal, -11.9),
                bloodMarker("alt", "ALT", .liver, 61, "U/L", 7, 56, 44, .high, 38.6),
                bloodMarker("creatinine", "Creatinine", .kidney, 1.12, "mg/dL", 0.7, 1.3, 1.05, .normal, 6.7),
                bloodMarker("vitamin-d", "Vitamin D", .vitaminsMinerals, 42, "ng/mL", 30, 100, 31, .normal, 35.5)
            ]
        )
        return [latestRaw, baseline]
    }

    static let documents: [ProtocolTrackerDocument] = [
        ProtocolTrackerDocument(id: "doc-bloodwork", userId: userId, type: .bloodwork, fileUrl: URL(string: "https://example.com/bloodwork.pdf")!, title: "May bloodwork panel", uploadedAt: calendar.date(byAdding: .day, value: -17, to: now) ?? now, tags: ["bloodwork", "baseline"]),
        ProtocolTrackerDocument(id: "doc-progress-photo", userId: userId, type: .progressPhoto, fileUrl: URL(string: "https://example.com/progress.jpg")!, title: "Week 4 progress photo", uploadedAt: calendar.date(byAdding: .day, value: -3, to: now) ?? now, tags: ["photo", "cut"])
    ]

    static let journalEntries: [JournalEntry] = [
        JournalEntry(id: "journal-1", userId: userId, title: "Week 4 check-in", body: "Appetite felt lower than baseline. Energy stayed usable. No conclusions, just context for review.", mood: 7, energy: 7, hunger: 4, sleep: 7.2, sideEffects: ["Mild nausea"], tags: ["weekly", "appetite"], relatedProtocolIds: ["retatrutide"], createdAt: calendar.date(byAdding: .day, value: -2, to: now) ?? now),
        JournalEntry(id: "journal-2", userId: userId, title: "Recovery note", body: "Knee felt calmer after training. Keep logging sessions and soreness patterns.", mood: 8, energy: 6, hunger: 6, sleep: 6.8, sideEffects: [], tags: ["recovery"], relatedProtocolIds: ["bpc-157", "tb-500"], createdAt: calendar.date(byAdding: .day, value: -5, to: now) ?? now)
    ]

    static var activeLevelSnapshots: [ActiveLevelSnapshot] {
        protocols.map {
            ActiveLevelSnapshot(
                id: "snapshot-\($0.id)",
                userId: userId,
                protocolId: $0.id,
                estimatedAmount: ActiveLevelCalculator.estimatedAmount(for: $0, logs: doseLogs),
                calculatedAt: now
            )
        }
    }

    private static func completedLog(id: String, protocolId: String, doseAmount: Double, doseUnit: String, daysAgo: Int) -> DoseLog {
        let takenAt = calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now
        return DoseLog(
            id: id,
            userId: userId,
            protocolId: protocolId,
            doseAmount: doseAmount,
            doseUnit: doseUnit,
            takenAt: takenAt,
            scheduledFor: takenAt,
            status: .completed,
            injectionSite: nil,
            notes: "Mock completed log",
            sideEffects: [],
            createdAt: takenAt
        )
    }

    private static func bloodMarker(
        _ id: String,
        _ name: String,
        _ category: BloodworkCategory,
        _ value: Double,
        _ unit: String,
        _ referenceMin: Double?,
        _ referenceMax: Double?,
        _ previousValue: Double?,
        _ flag: BloodMarkerFlag,
        _ percentChange: Double?
    ) -> BloodMarker {
        BloodMarker(
            markerId: id,
            name: name,
            category: category,
            value: value,
            unit: unit,
            referenceMin: referenceMin,
            referenceMax: referenceMax,
            referenceText: "",
            optimalMin: nil,
            optimalMax: nil,
            flag: flag,
            previousValue: previousValue,
            trend: BloodworkAnalytics.calculateTrend(current: value, previous: previousValue),
            percentChange: percentChange,
            notes: ""
        )
    }
}
