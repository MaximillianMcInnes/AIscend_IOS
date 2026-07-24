//
//  InventoryService.swift
//  AIscend
//

import Foundation

struct InventoryService {
    func fetchInventory(userID: String?) async -> [InventoryItem] {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userID) else {
            return []
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return []
        }

        do {
            let snapshot = try await ProtocolTrackerFirestoreCodec.getDocuments(
                ProtocolTrackerFirestoreCodec.collection(userID: userID, .inventoryItems)
                    .order(by: "createdAt", descending: true)
            )
            let items = snapshot.documents.compactMap { InventoryItem(firestoreID: $0.documentID, data: $0.data()) }
            return items
        } catch {
            return []
        }
        #else
        return []
        #endif
    }

    func addInventoryItem(_ item: InventoryItem, userID: String?) async {
        await saveInventoryItem(item, userID: userID)
    }

    func saveInventoryItem(_ item: InventoryItem, userID: String?) async {
        guard let userID = ProtocolTrackerFirestoreCodec.normalizedUserID(userID) else {
            return
        }

        #if canImport(FirebaseFirestore)
        guard ProtocolTrackerFirestoreCodec.canUseFirestore else {
            return
        }

        do {
            try await ProtocolTrackerFirestoreCodec.setData(
                item.firestorePayload(),
                on: ProtocolTrackerFirestoreCodec.collection(userID: userID, .inventoryItems).document(item.id),
                merge: true
            )
        } catch {
            return
        }
        #endif
    }

    func updateRemainingAmountAfterDoseLogged(_ item: InventoryItem, doseAmount: Double) -> InventoryItem {
        var updated = item
        updated.remainingAmount = max(item.remainingAmount - doseAmount, 0)
        updated.remainingDoses = calculateRemainingDoses(remainingAmount: updated.remainingAmount, doseSize: updated.doseSize)
        return updated
    }

    func calculateRemainingDoses(remainingAmount: Double, doseSize: Double) -> Int {
        guard doseSize > 0 else { return 0 }
        return max(Int(floor(remainingAmount / doseSize)), 0)
    }

    func calculateProjectedRunOutDate(remainingDoses: Int, dosesPerWeek: Double = 4) -> Date? {
        guard remainingDoses > 0, dosesPerWeek > 0 else {
            return nil
        }

        let days = Int(ceil((Double(remainingDoses) / dosesPerWeek) * 7))
        return Calendar.current.date(byAdding: .day, value: days, to: .now)
    }

    func usageVelocityDosesPerWeek(item: InventoryItem, protocols: [AIScendProtocol], logs: [DoseLog], now: Date = .now) -> Double? {
        if let protocolItem = linkedProtocol(for: item, protocols: protocols) {
            switch protocolItem.frequencyType {
            case .daily:
                return 7
            case .weekly:
                return 1
            case .customDays:
                return protocolItem.frequencyDays.isEmpty ? nil : Double(Set(protocolItem.frequencyDays).count)
            case .asNeeded:
                break
            }
        }

        guard let windowStart = Calendar.current.date(byAdding: .day, value: -30, to: now) else {
            return nil
        }

        let matchedLogs = logs.filter { log in
            log.status == .completed
            && (log.takenAt ?? log.scheduledFor) >= windowStart
            && matches(item: item, log: log, protocols: protocols)
        }
        guard matchedLogs.count >= 2 else {
            return nil
        }
        return (Double(matchedLogs.count) / 30) * 7
    }

    func projectedRunOutDate(item: InventoryItem, protocols: [AIScendProtocol], logs: [DoseLog], now: Date = .now) -> Date? {
        guard item.remainingDoses > 0,
              let velocity = usageVelocityDosesPerWeek(item: item, protocols: protocols, logs: logs, now: now),
              velocity > 0 else {
            return nil
        }
        let days = Int(ceil((Double(item.remainingDoses) / velocity) * 7))
        return Calendar.current.date(byAdding: .day, value: days, to: now)
    }

    func reorderDate(item: InventoryItem, protocols: [AIScendProtocol], logs: [DoseLog], leadTimeDays: Int = 7, now: Date = .now) -> Date? {
        guard let runOut = projectedRunOutDate(item: item, protocols: protocols, logs: logs, now: now) else {
            return nil
        }
        return Calendar.current.date(byAdding: .day, value: -leadTimeDays, to: runOut)
    }

    func isLowStock(_ item: InventoryItem) -> Bool {
        item.remainingDoses <= item.lowStockThreshold
    }

    private func linkedProtocol(for item: InventoryItem, protocols: [AIScendProtocol]) -> AIScendProtocol? {
        protocols.first { protocolItem in
            if let linkedProtocolId = item.linkedProtocolId, linkedProtocolId == protocolItem.id {
                return true
            }
            if let itemPeptideId = item.peptideId, let peptideId = protocolItem.peptideId, itemPeptideId == peptideId {
                return true
            }
            return item.name.localizedCaseInsensitiveContains(protocolItem.name)
                || protocolItem.name.localizedCaseInsensitiveContains(item.name)
        }
    }

    private func matches(item: InventoryItem, log: DoseLog, protocols: [AIScendProtocol]) -> Bool {
        if let inventoryItemId = log.inventoryItemId, inventoryItemId == item.id {
            return true
        }
        guard let protocolItem = protocols.first(where: { $0.id == log.protocolId }) else {
            return false
        }
        return linkedProtocol(for: item, protocols: [protocolItem]) != nil
    }
}
