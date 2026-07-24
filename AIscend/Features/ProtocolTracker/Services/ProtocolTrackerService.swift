//
//  ProtocolTrackerService.swift
//  AIscend
//

import Foundation

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

@MainActor
final class ProtocolTrackerService: ObservableObject {
    @Published private(set) var protocols: [AIScendProtocol]
    @Published private(set) var doseLogs: [DoseLog]
    @Published private(set) var inventoryItems: [InventoryItem]
    @Published private(set) var metrics: [Metric]
    @Published private(set) var bloodTests: [BloodTest]
    @Published private(set) var bloodworkResults: [BloodworkResult]
    @Published private(set) var documents: [ProtocolTrackerDocument]
    @Published private(set) var journalEntries: [JournalEntry]
    @Published private(set) var activeLevelSnapshots: [ActiveLevelSnapshot]
    @Published private(set) var levelModels: [LevelModel]
    @Published private(set) var catalogueProtocolGroups: [CatalogueProtocolGroup]
    @Published private(set) var isPremium: Bool
    @Published private(set) var isLoading = false
    @Published private(set) var userDisplayName: String?

    private(set) var userId: String

    private let inventoryService = InventoryService()
    private let metricsService = MetricsService()
    private let bloodworkDocumentsService = BloodworkDocumentsService()
    private let journalService = JournalService()
    private let activeLevelModelService = ActiveLevelModelService()
    private let peptideFirestoreService = PeptideProtocolFirestoreService()

    var featureGate: ProtocolFeatureGate {
        ProtocolFeatureGate(isPremium: isPremium, protocolCount: protocols.count)
    }

    init(userId: String = "local-user", userDisplayName: String? = nil, isPremium: Bool = false) {
        self.userId = userId
        self.userDisplayName = Self.normalizedDisplayName(userDisplayName)
        self.isPremium = isPremium
        protocols = []
        doseLogs = []
        inventoryItems = []
        metrics = []
        bloodTests = []
        bloodworkResults = []
        documents = []
        journalEntries = []
        activeLevelSnapshots = []
        levelModels = []
        catalogueProtocolGroups = []
    }

    func applyAuthenticatedUserID(_ userId: String?, displayName: String? = nil) async {
        self.userId = userId ?? "local-user"
        applySessionDisplayName(displayName)
        await refreshAll()
    }

    func applySessionDisplayName(_ displayName: String?) {
        if let normalizedName = Self.normalizedDisplayName(displayName) {
            userDisplayName = normalizedName
        }
    }

    func updatePremiumAccess(_ isPremium: Bool) {
        self.isPremium = isPremium
    }

    func refreshAll() async {
        isLoading = true
        defer { isLoading = false }

        async let fetchedProtocols = fetchProtocols()
        async let fetchedDoseLogs = fetchDoseLogs()
        async let fetchedInventory = inventoryService.fetchInventory(userID: userId)
        async let fetchedMetrics = metricsService.fetchMetrics(userID: userId)
        async let fetchedBloodTests = bloodworkDocumentsService.fetchBloodTests(userID: userId)
        async let fetchedBloodwork = bloodworkDocumentsService.fetchBloodworkResults(userID: userId)
        async let fetchedDocuments = bloodworkDocumentsService.fetchDocuments(userID: userId)
        async let fetchedJournal = journalService.fetchJournalEntries(userID: userId)
        async let fetchedLevelModels = activeLevelModelService.fetchLevelModels(userID: userId)
        async let fetchedUserDisplayName = fetchUserDisplayName()
        async let fetchedCatalogueGroups = fetchCatalogueProtocolGroups()

        protocols = await fetchedProtocols
        doseLogs = await fetchedDoseLogs
        inventoryItems = await fetchedInventory
        metrics = await fetchedMetrics
        bloodTests = await fetchedBloodTests
        bloodworkResults = await fetchedBloodwork
        documents = await fetchedDocuments
        journalEntries = await fetchedJournal
        levelModels = await fetchedLevelModels
        catalogueProtocolGroups = await fetchedCatalogueGroups
        if let fetchedUserDisplayName = await fetchedUserDisplayName {
            userDisplayName = fetchedUserDisplayName
        }
        refreshActiveLevelSnapshots()
    }

    func createProtocol(_ protocolItem: AIScendProtocol) async -> Bool {
        guard featureGate.canUse(.unlimitedProtocols) else {
            return false
        }

        let hydratedProtocol = CompoundPharmacokineticDatabase.applyProfileIfAvailable(to: protocolItem)
        protocols.insert(hydratedProtocol, at: 0)
        refreshActiveLevelSnapshots()
        await saveProtocol(hydratedProtocol)
        return true
    }

    func createCataloguePlan(_ plan: CatalogueProtocolCreationPlan) async -> Bool {
        guard !plan.trackers.isEmpty,
              featureGate.canUse(.unlimitedProtocols),
              plan.trackers.count == 1 || isPremium else {
            return false
        }

        let hydrated = plan.trackers.map(CompoundPharmacokineticDatabase.applyProfileIfAvailable)
        protocols.insert(contentsOf: hydrated, at: 0)
        if let group = plan.group {
            catalogueProtocolGroups.insert(group, at: 0)
            await saveCatalogueProtocolGroup(group)
        }
        for tracker in hydrated {
            await saveProtocol(tracker)
            await ProtocolReminderScheduler.scheduleIfConfigured(tracker)
        }
        for item in plan.inventoryItems {
            await addInventoryItem(item)
            PeptideCatalogueLogger.event("inventory_created", id: item.id)
        }
        refreshActiveLevelSnapshots()
        PeptideCatalogueLogger.event(plan.group == nil ? "compound_tracker_created_from_catalogue" : "protocol_created_from_stack", id: plan.group?.sourceTemplateId ?? hydrated.first?.catalogueItemId)
        return true
    }

    func updateProtocol(_ protocolItem: AIScendProtocol) async {
        let hydratedProtocol = CompoundPharmacokineticDatabase.applyProfileIfAvailable(to: protocolItem)
        if let index = protocols.firstIndex(where: { $0.id == hydratedProtocol.id }) {
            protocols[index] = hydratedProtocol
        } else {
            protocols.insert(hydratedProtocol, at: 0)
        }
        refreshActiveLevelSnapshots()
        await saveProtocol(hydratedProtocol)
    }

    func archiveProtocol(_ protocolItem: AIScendProtocol) async {
        var archived = protocolItem
        archived.status = .archived
        archived.updatedAt = .now
        await updateProtocol(archived)
    }

    func setProtocolStatus(_ protocolItem: AIScendProtocol, status: ProtocolStatus) async {
        var updated = protocolItem
        updated.status = status
        updated.updatedAt = .now
        if status == .completed, updated.endDate == nil {
            updated.endDate = .now
        }
        await updateProtocol(updated)
    }

    func deleteProtocol(_ protocolItem: AIScendProtocol) async {
        protocols.removeAll { $0.id == protocolItem.id }
        doseLogs.removeAll { $0.protocolId == protocolItem.id }
        refreshActiveLevelSnapshots()

        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userId) else {
            return
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return
        }

        do {
            try await ProtocolTrackerFirestoreCodec.deleteDocument(
                ProtocolTrackerFirestoreCodec.collection(userID: userID, .protocols).document(protocolItem.id)
            )
        } catch {
            return
        }
        #endif
    }

    func addDoseLog(_ doseLog: DoseLog) async {
        doseLogs.insert(doseLog, at: 0)
        if doseLog.status == .completed,
           let index = protocols.firstIndex(where: { $0.id == doseLog.protocolId }) {
            protocols[index].lastLoggedAt = doseLog.takenAt ?? .now
            protocols[index].totalLogs += 1
            protocols[index].updatedAt = .now
            await saveProtocol(protocols[index])
        }
        refreshActiveLevelSnapshots()
        await saveDoseLog(doseLog)
        await updateInventoryAfterDoseLogged(doseLog)
        // Future reminder expansion: reschedule protocol reminders after each completed/missed/skipped status update.
    }

    func markScheduledDose(_ doseLog: DoseLog, as status: DoseLogStatus) async {
        var updated = doseLog
        updated.status = status
        if status == .completed, updated.takenAt == nil {
            updated.takenAt = .now
        }

        if let index = doseLogs.firstIndex(where: { $0.id == updated.id }) {
            doseLogs[index] = updated
        } else {
            doseLogs.insert(updated, at: 0)
        }

        refreshActiveLevelSnapshots()
        await saveDoseLog(updated)
    }

    func addMetric(_ metric: Metric) async {
        metrics.insert(metric, at: 0)
        await metricsService.addMetric(metric, userID: userId)
    }

    func addInventoryItem(_ item: InventoryItem) async {
        inventoryItems.insert(item, at: 0)
        await inventoryService.addInventoryItem(item, userID: userId)
    }

    func inventoryRunOutDate(for item: InventoryItem) -> Date? {
        inventoryService.projectedRunOutDate(item: item, protocols: protocols, logs: doseLogs)
    }

    func inventoryReorderDate(for item: InventoryItem) -> Date? {
        inventoryService.reorderDate(item: item, protocols: protocols, logs: doseLogs)
    }

    func inventoryUsageVelocity(for item: InventoryItem) -> Double? {
        inventoryService.usageVelocityDosesPerWeek(item: item, protocols: protocols, logs: doseLogs)
    }

    func addBloodTest(_ test: BloodTest) async {
        let hydrated = hydratedBloodTest(test)
        bloodTests.insert(hydrated, at: 0)
        await bloodworkDocumentsService.storeBloodTest(hydrated, userID: userId)
    }

    func updateBloodTest(_ test: BloodTest) async {
        let hydrated = hydratedBloodTest(test)
        if let index = bloodTests.firstIndex(where: { $0.id == hydrated.id }) {
            bloodTests[index] = hydrated
        } else {
            bloodTests.insert(hydrated, at: 0)
        }
        await bloodworkDocumentsService.storeBloodTest(hydrated, userID: userId)
    }

    func deleteBloodTest(_ test: BloodTest) async {
        bloodTests.removeAll { $0.id == test.id }
        await bloodworkDocumentsService.deleteBloodTest(test, userID: userId)
    }

    func addBloodworkResult(_ result: BloodworkResult) async {
        let status = bloodworkDocumentsService.status(value: result.value, rangeLow: result.rangeLow, rangeHigh: result.rangeHigh)
        var reviewed = result
        reviewed.status = status
        bloodworkResults.insert(reviewed, at: 0)
        await bloodworkDocumentsService.storeBloodworkManualEntry(reviewed, userID: userId)
    }

    private func hydratedBloodTest(_ test: BloodTest) -> BloodTest {
        var updated = test
        let previousTests = bloodTests.filter { $0.id != test.id }
        updated.markers = BloodworkAnalytics.hydratedMarkers(
            test.markers,
            previousTests: previousTests,
            testDate: test.testDate,
            userId: test.userId
        )
        updated.status = updated.markers.contains { $0.flag == .low || $0.flag == .high } ? .attention : .normal
        updated.updatedAt = .now
        return updated
    }

    func addDocument(_ document: ProtocolTrackerDocument) async {
        documents.insert(document, at: 0)
        await bloodworkDocumentsService.storeDocumentMetadata(document, userID: userId)
        // Future export expansion: document metadata will feed PDF report generation for Pro users.
    }

    func addJournalEntry(_ entry: JournalEntry) async {
        journalEntries.insert(entry, at: 0)
        await journalService.createJournalEntry(entry, userID: userId)
        // Future AI integration: summarize user-entered journal data only; no advice, diagnosis, or dose recommendations.
    }

    func trendSummaries() -> [MetricTrendSummary] {
        metricsService.generateTrendSummaries(from: metricsForCurrentHistoryWindow())
    }

    func metricsForCurrentHistoryWindow() -> [Metric] {
        guard let historyWindowDays = featureGate.historyWindowDays,
              let startDate = Calendar.current.date(byAdding: .day, value: -historyWindowDays, to: .now) else {
            return metrics
        }

        return metrics.filter { $0.loggedAt >= startDate }
    }

    func activeLevelGraphPoints(for protocolItem: AIScendProtocol, range: ActiveLevelGraphRange) -> [ActiveLevelGraphPoint] {
        guard featureGate.canUse(.activeLevelGraphs) || range == .sevenDays else {
            return []
        }

        return ActiveLevelCalculator.graphPoints(for: protocolItem, logs: doseLogs, range: range)
    }

    func activeLevelStatus(for protocolItem: AIScendProtocol) -> ActiveLevelStatus {
        ActiveLevelCalculator.status(for: protocolItem, logs: doseLogs)
    }

    func activeLevelSummary(for protocolItem: AIScendProtocol) -> ActiveLevelSummary {
        ActiveLevelCalculator.summary(for: protocolItem, logs: doseLogs)
    }

    func activeLevelSummaries() -> [ActiveLevelSummary] {
        protocols
            .filter { $0.status == .active }
            .map { ActiveLevelCalculator.summary(for: $0, logs: doseLogs) }
    }

    func refreshActiveLevelSnapshots(at date: Date = .now) {
        activeLevelSnapshots = protocols.map { protocolItem in
            ActiveLevelSnapshot(
                id: "snapshot-\(protocolItem.id)",
                userId: userId,
                protocolId: protocolItem.id,
                estimatedAmount: ActiveLevelCalculator.estimatedAmount(for: protocolItem, logs: doseLogs, at: date),
                calculatedAt: date
            )
        }
        // Future active-level expansion: persist snapshots to active_level_snapshots for longitudinal chart caching.
    }

    func generateAndStoreLevelModel(for protocolItem: AIScendProtocol, range: ActiveLevelGraphRange = .thirtyDays) async {
        guard let model = ActiveLevelCalculator.model(
            for: protocolItem,
            logs: doseLogs,
            userId: userId,
            range: range
        ) else {
            return
        }

        if let index = levelModels.firstIndex(where: { $0.id == model.id }) {
            levelModels[index] = model
        } else {
            levelModels.insert(model, at: 0)
        }
        await activeLevelModelService.saveLevelModel(model, userID: userId)
    }

    func upcomingDoseLogs() -> [DoseLog] {
        ProtocolScheduler.upcomingLogs(protocols: protocols, userId: userId)
    }

    func addProtocol(_ protocolItem: AIScendProtocol) {
        Task {
            _ = await createProtocol(protocolItem)
        }
    }

    func logDose(_ doseLog: DoseLog) {
        Task {
            await addDoseLog(doseLog)
        }
    }

    func logWellbeing(_ wellbeingLog: WellbeingLog) {
        Task {
            await addWellbeingLog(wellbeingLog)
        }
    }

    func addWellbeingLog(_ wellbeingLog: WellbeingLog) async {
        for (key, value) in wellbeingLog.ratings {
            guard let type = MetricType(rawValue: key) else { continue }
            let metric = Metric(
                id: "\(wellbeingLog.id)-\(key)",
                userId: userId,
                type: type,
                value: Double(value),
                unit: "/10",
                loggedAt: wellbeingLog.loggedAt,
                protocolId: wellbeingLog.protocolId,
                notes: wellbeingLog.notes
            )
            metrics.insert(metric, at: 0)
            await metricsService.addMetric(metric, userID: userId)
        }

        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userId) else {
            return
        }

        do {
            try await peptideFirestoreService.logWellbeing(uid: userID, data: wellbeingLog)
        } catch {
            return
        }
    }

    private func updateInventoryAfterDoseLogged(_ doseLog: DoseLog) async {
        guard doseLog.status == .completed,
              let protocolItem = protocols.first(where: { $0.id == doseLog.protocolId }) else {
            return
        }

        guard let index = inventoryItems.firstIndex(where: { item in
            if let inventoryItemId = doseLog.inventoryItemId, item.id == inventoryItemId {
                return true
            }
            if let linkedProtocolId = item.linkedProtocolId, linkedProtocolId == protocolItem.id {
                return true
            }
            if let itemPeptideId = item.peptideId, let logPeptideId = doseLog.peptideId, itemPeptideId == logPeptideId {
                return true
            }
            return item.name.localizedCaseInsensitiveContains(protocolItem.name)
                || protocolItem.name.localizedCaseInsensitiveContains(item.name)
        }) else {
            return
        }

        let updated = inventoryService.updateRemainingAmountAfterDoseLogged(inventoryItems[index], doseAmount: doseLog.doseAmount)
        inventoryItems[index] = updated
        await inventoryService.saveInventoryItem(updated, userID: userId)
    }

    private func fetchProtocols() async -> [AIScendProtocol] {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userId) else {
            return []
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return []
        }

        do {
            let snapshot = try await ProtocolTrackerFirestoreCodec.getDocuments(
                ProtocolTrackerFirestoreCodec.collection(userID: userID, .protocols)
                    .order(by: "createdAt", descending: true)
            )
            let items = snapshot.documents
                .compactMap { AIScendProtocol(firestoreID: $0.documentID, data: $0.data()) }
                .map(CompoundPharmacokineticDatabase.applyProfileIfAvailable)
            return items
        } catch {
            return []
        }
        #else
        return []
        #endif
    }

    private func fetchCatalogueProtocolGroups() async -> [CatalogueProtocolGroup] {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userId) else { return [] }
        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else { return [] }
        do {
            let snapshot = try await ProtocolTrackerFirestoreCodec.getDocuments(
                ProtocolTrackerFirestoreCodec.collection(userID: userID, .protocols)
                    .whereField("recordType", isEqualTo: "catalogueProtocolGroup")
            )
            return snapshot.documents.compactMap { CatalogueProtocolGroup(firestoreID: $0.documentID, data: $0.data()) }
        } catch {
            return []
        }
        #else
        return []
        #endif
    }

    private func fetchDoseLogs() async -> [DoseLog] {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userId) else {
            return []
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return []
        }

        do {
            let snapshot = try await ProtocolTrackerFirestoreCodec.getDocuments(
                ProtocolTrackerFirestoreCodec.collection(userID: userID, .doseLogs)
                    .order(by: "scheduledFor", descending: true)
            )
            let items = snapshot.documents.compactMap { DoseLog(firestoreID: $0.documentID, data: $0.data()) }
            return items
        } catch {
            return []
        }
        #else
        return []
        #endif
    }

    private func fetchUserDisplayName() async -> String? {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userId) else {
            return nil
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return nil
        }

        let firestore = Firestore.firestore()
        let references = [
            firestore.collection("Users").document(userID),
            firestore.collection("users").document(userID)
        ]

        for reference in references {
            guard let snapshot = try? await ProtocolTrackerFirestoreCodec.getDocument(reference),
                  let data = snapshot.data() else {
                continue
            }

            for key in ["displayName", "firstName", "name", "fullName"] {
                if let displayName = Self.normalizedDisplayName(ProtocolTrackerFirestoreCodec.string(key, in: data)) {
                    return displayName
                }
            }
        }
        #endif

        return nil
    }

    private static func normalizedDisplayName(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private func saveProtocol(_ protocolItem: AIScendProtocol) async {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userId) else {
            return
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return
        }

        do {
            var payload = protocolItem.firestorePayload()
            payload["updatedAt"] = ProtocolTrackerFirestoreCodec.serverTimestamp
            try await ProtocolTrackerFirestoreCodec.setData(
                payload,
                on: ProtocolTrackerFirestoreCodec.collection(userID: userID, .protocols).document(protocolItem.id),
                merge: true
            )
        } catch {
            return
        }
        #endif
    }

    private func saveCatalogueProtocolGroup(_ group: CatalogueProtocolGroup) async {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userId) else { return }
        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else { return }
        do {
            try await ProtocolTrackerFirestoreCodec.setData(
                group.firestorePayload(),
                on: ProtocolTrackerFirestoreCodec.collection(userID: userID, .protocols).document(group.id),
                merge: true
            )
        } catch {
            return
        }
        #endif
    }

    private func saveDoseLog(_ doseLog: DoseLog) async {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userId) else {
            return
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return
        }

        do {
            var payload = doseLog.firestorePayload()
            if doseLog.status == .completed {
                payload["createdAt"] = ProtocolTrackerFirestoreCodec.serverTimestamp
            }
            try await ProtocolTrackerFirestoreCodec.setData(
                payload,
                on: ProtocolTrackerFirestoreCodec.collection(userID: userID, .doseLogs).document(doseLog.id),
                merge: true
            )
        } catch {
            return
        }
        #endif
    }
}

enum ProtocolTrackerFirestorePath {
    static func protocols(userId: String) -> String { "users/\(userId)/protocols/{protocolId}" }
    static func doseLogs(userId: String) -> String { "users/\(userId)/logs/{logId}" }
    static func inventoryItems(userId: String) -> String { "users/\(userId)/inventory/{itemId}" }
    static func metrics(userId: String) -> String { "users/\(userId)/metrics/{metricId}" }
    static func bloodTests(userId: String) -> String { "users/\(userId)/bloodTests/{bloodTestId}" }
    static func bloodworkResults(userId: String) -> String { "users/\(userId)/bloodwork_results/{bloodworkResultId}" }
    static func documents(userId: String) -> String { "users/\(userId)/documents/{documentId}" }
    static func journalEntries(userId: String) -> String { "users/\(userId)/journal_entries/{journalEntryId}" }
    static func activeLevelSnapshots(userId: String) -> String { "users/\(userId)/active_level_snapshots/{snapshotId}" }
    static func levelModels(userId: String) -> String { "users/\(userId)/levelModels/{modelId}" }
}
