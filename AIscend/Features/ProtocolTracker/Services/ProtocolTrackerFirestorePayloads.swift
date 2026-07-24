//
//  ProtocolTrackerFirestorePayloads.swift
//  AIscend
//

import Foundation

extension AIScendProtocol {
    init?(firestoreID: String, data: [String: Any]) {
        guard ProtocolTrackerFirestoreCodec.string("recordType", in: data) != "catalogueProtocolGroup" else {
            return nil
        }
        let statusRaw = ProtocolTrackerFirestoreCodec.string("status", in: data, default: ProtocolStatus.active.rawValue)
        let categoryRaw = ProtocolTrackerFirestoreCodec.string("category", in: data, default: ProtocolCategory.peptide.rawValue)
        let frequencyRaw = ProtocolTrackerFirestoreCodec.string("frequencyType", in: data, default: ProtocolFrequencyType.customDays.rawValue)
        guard
            let category = ProtocolCategory(rawValue: categoryRaw),
            let frequencyType = ProtocolFrequencyType(rawValue: frequencyRaw),
            let status = ProtocolStatus(rawValue: statusRaw)
        else {
            return nil
        }

        let name = ProtocolTrackerFirestoreCodec.string(
            "name",
            in: data,
            default: ProtocolTrackerFirestoreCodec.string("peptideName", in: data)
        )
        let frequency = ProtocolTrackerFirestoreCodec.string(
            "frequency",
            in: data,
            default: frequencyType.title
        )
        let updatedAt = ProtocolTrackerFirestoreCodec.optionalDate("updatedAt", in: data)

        self.init(
            id: ProtocolTrackerFirestoreCodec.string("id", in: data, default: firestoreID),
            userId: ProtocolTrackerFirestoreCodec.string("userId", in: data, default: ProtocolTrackerFirestoreCodec.string("uid", in: data)),
            peptideId: data["peptideId"] as? String,
            name: name,
            category: category,
            doseAmount: ProtocolTrackerFirestoreCodec.double("doseAmount", in: data),
            doseUnit: ProtocolTrackerFirestoreCodec.string("doseUnit", in: data),
            route: ProtocolTrackerFirestoreCodec.string("route", in: data, default: "unspecified"),
            frequencyType: frequencyType,
            frequency: frequency,
            frequencyDays: ProtocolTrackerFirestoreCodec.intArray("frequencyDays", in: data),
            startDate: ProtocolTrackerFirestoreCodec.date("startDate", in: data),
            endDate: ProtocolTrackerFirestoreCodec.optionalDate("endDate", in: data),
            halfLifeHours: ProtocolTrackerFirestoreCodec.optionalDouble("halfLifeHours", in: data),
            onsetHours: ProtocolTrackerFirestoreCodec.optionalDouble("onsetHours", in: data),
            peakHours: ProtocolTrackerFirestoreCodec.optionalDouble("peakHours", in: data),
            steadyStateMultiplier: ProtocolTrackerFirestoreCodec.double("steadyStateMultiplier", in: data, default: 5),
            storageConditions: ProtocolTrackerFirestoreCodec.string("storageConditions", in: data),
            commonDosingUnits: ProtocolTrackerFirestoreCodec.stringArray("commonDosingUnits", in: data),
            pharmacokineticSource: ProtocolTrackerFirestoreCodec.string("pharmacokineticSource", in: data),
            bioavailabilityOptional: ProtocolTrackerFirestoreCodec.optionalDouble("bioavailabilityOptional", in: data),
            status: status,
            notes: ProtocolTrackerFirestoreCodec.string("notes", in: data),
            createdAt: ProtocolTrackerFirestoreCodec.date("createdAt", in: data),
            updatedAt: updatedAt,
            lastLoggedAt: ProtocolTrackerFirestoreCodec.optionalDate("lastLoggedAt", in: data),
            totalLogs: ProtocolTrackerFirestoreCodec.int("totalLogs", in: data),
            catalogueItemId: data["catalogueItemId"] as? String,
            sourceTemplateId: data["sourceTemplateId"] as? String,
            catalogueVersion: data["catalogueVersion"] as? String,
            protocolGroupId: data["protocolGroupId"] as? String,
            catalogueGoal: data["catalogueGoal"] as? String,
            reminderHour: data["reminderHour"] as? Int,
            reminderMinute: data["reminderMinute"] as? Int
        )
    }

    func firestorePayload() -> [String: Any] {
        [
            "id": id,
            "userId": userId,
            "peptideId": peptideId as Any,
            "peptideName": name,
            "name": name,
            "category": category.rawValue,
            "doseAmount": doseAmount,
            "doseUnit": doseUnit,
            "route": route,
            "frequencyType": frequencyType.rawValue,
            "frequency": frequencyLabel,
            "frequencyDays": frequencyDays,
            "startDate": startDate,
            "endDate": endDate as Any,
            "halfLifeHours": halfLifeHours as Any,
            "onsetHours": onsetHours as Any,
            "peakHours": peakHours as Any,
            "steadyStateMultiplier": steadyStateMultiplier,
            "storageConditions": storageConditions,
            "commonDosingUnits": commonDosingUnits,
            "pharmacokineticSource": pharmacokineticSource,
            "bioavailabilityOptional": bioavailabilityOptional as Any,
            "status": status.rawValue,
            "notes": notes,
            "createdAt": createdAt,
            "updatedAt": updatedAt ?? Date.now,
            "lastLoggedAt": lastLoggedAt as Any,
            "totalLogs": totalLogs,
            "catalogueItemId": catalogueItemId as Any,
            "sourceTemplateId": sourceTemplateId as Any,
            "catalogueVersion": catalogueVersion as Any,
            "protocolGroupId": protocolGroupId as Any,
            "catalogueGoal": catalogueGoal as Any,
            "reminderHour": reminderHour as Any,
            "reminderMinute": reminderMinute as Any
        ]
    }
}

extension CatalogueProtocolGroup {
    init?(firestoreID: String, data: [String: Any]) {
        guard ProtocolTrackerFirestoreCodec.string("recordType", in: data) == "catalogueProtocolGroup" else { return nil }
        self.init(
            id: ProtocolTrackerFirestoreCodec.string("id", in: data, default: firestoreID),
            userId: ProtocolTrackerFirestoreCodec.string("userId", in: data),
            name: ProtocolTrackerFirestoreCodec.string("name", in: data),
            sourceTemplateId: data["sourceTemplateId"] as? String,
            catalogueVersion: data["catalogueVersion"] as? String,
            goal: (data["goal"] as? String).flatMap(PeptideGoal.init(rawValue:)),
            createdAt: ProtocolTrackerFirestoreCodec.date("createdAt", in: data),
            startDate: ProtocolTrackerFirestoreCodec.date("startDate", in: data),
            compoundTrackerIds: ProtocolTrackerFirestoreCodec.stringArray("compoundTrackerIds", in: data),
            notes: data["notes"] as? String,
            isActive: data["isActive"] as? Bool ?? true
        )
    }

    func firestorePayload() -> [String: Any] {
        [
            "recordType": "catalogueProtocolGroup",
            "id": id,
            "userId": userId,
            "name": name,
            "sourceTemplateId": sourceTemplateId as Any,
            "catalogueVersion": catalogueVersion as Any,
            "goal": goal?.rawValue as Any,
            "createdAt": createdAt,
            "startDate": startDate,
            "compoundTrackerIds": compoundTrackerIds,
            "notes": notes as Any,
            "isActive": isActive
        ]
    }
}

extension DoseLog {
    init?(firestoreID: String, data: [String: Any]) {
        let type = ProtocolTrackerFirestoreCodec.string("type", in: data, default: "dose")
        guard type == "dose" else {
            return nil
        }

        guard let status = DoseLogStatus(rawValue: ProtocolTrackerFirestoreCodec.string("status", in: data)) else {
            return nil
        }

        let doseAmount = ProtocolTrackerFirestoreCodec.double(
            "doseAmount",
            in: data,
            default: ProtocolTrackerFirestoreCodec.double("amount", in: data)
        )
        let doseUnit = ProtocolTrackerFirestoreCodec.string(
            "doseUnit",
            in: data,
            default: ProtocolTrackerFirestoreCodec.string("unit", in: data)
        )
        let takenAt = ProtocolTrackerFirestoreCodec.optionalDate("takenAt", in: data)

        self.init(
            id: ProtocolTrackerFirestoreCodec.string("id", in: data, default: firestoreID),
            userId: ProtocolTrackerFirestoreCodec.string("userId", in: data),
            protocolId: ProtocolTrackerFirestoreCodec.string("protocolId", in: data),
            peptideId: data["peptideId"] as? String,
            type: type,
            doseAmount: doseAmount,
            doseUnit: doseUnit,
            route: ProtocolTrackerFirestoreCodec.string("route", in: data, default: "unspecified"),
            takenAt: takenAt,
            scheduledFor: ProtocolTrackerFirestoreCodec.date("scheduledFor", in: data, default: takenAt ?? .now),
            status: status,
            inventoryItemId: data["inventoryItemId"] as? String,
            injectionSite: data["injectionSite"] as? String,
            notes: ProtocolTrackerFirestoreCodec.string("notes", in: data),
            sideEffects: ProtocolTrackerFirestoreCodec.stringArray("sideEffects", in: data),
            createdAt: ProtocolTrackerFirestoreCodec.date("createdAt", in: data)
        )
    }

    func firestorePayload() -> [String: Any] {
        [
            "id": id,
            "userId": userId,
            "protocolId": protocolId,
            "peptideId": peptideId as Any,
            "type": type,
            "amount": doseAmount,
            "unit": doseUnit,
            "doseAmount": doseAmount,
            "doseUnit": doseUnit,
            "route": route,
            "takenAt": takenAt as Any,
            "scheduledFor": scheduledFor,
            "status": status.rawValue,
            "inventoryItemId": inventoryItemId as Any,
            "injectionSite": injectionSite as Any,
            "notes": notes,
            "sideEffects": sideEffects,
            "createdAt": createdAt
        ]
    }
}

extension InventoryItem {
    init?(firestoreID: String, data: [String: Any]) {
        let categoryRaw = ProtocolTrackerFirestoreCodec.string("category", in: data, default: InventoryCategory.peptide.rawValue)
        guard let category = InventoryCategory(rawValue: categoryRaw) else {
            return nil
        }

        self.init(
            id: ProtocolTrackerFirestoreCodec.string("id", in: data, default: firestoreID),
            userId: ProtocolTrackerFirestoreCodec.string("userId", in: data),
            peptideId: data["peptideId"] as? String,
            linkedProtocolId: data["linkedProtocolId"] as? String,
            name: ProtocolTrackerFirestoreCodec.string("name", in: data),
            category: category,
            form: ProtocolTrackerFirestoreCodec.string("form", in: data, default: "other"),
            totalAmount: ProtocolTrackerFirestoreCodec.double("totalAmount", in: data),
            remainingAmount: ProtocolTrackerFirestoreCodec.double("remainingAmount", in: data),
            unit: ProtocolTrackerFirestoreCodec.string("unit", in: data),
            doseSize: ProtocolTrackerFirestoreCodec.double("doseSize", in: data),
            remainingDoses: ProtocolTrackerFirestoreCodec.int("remainingDoses", in: data),
            vialCount: ProtocolTrackerFirestoreCodec.int("vialCount", in: data),
            source: ProtocolTrackerFirestoreCodec.string("source", in: data),
            reconstitutionVolumeML: ProtocolTrackerFirestoreCodec.optionalDouble("reconstitutionVolumeML", in: data),
            diluent: ProtocolTrackerFirestoreCodec.string("diluent", in: data),
            expiryDate: ProtocolTrackerFirestoreCodec.optionalDate("expiryDate", in: data),
            lowStockThreshold: ProtocolTrackerFirestoreCodec.int("lowStockThreshold", in: data),
            reorderReminderDate: ProtocolTrackerFirestoreCodec.optionalDate("reorderReminderDate", in: data),
            createdAt: ProtocolTrackerFirestoreCodec.date("createdAt", in: data),
            updatedAt: ProtocolTrackerFirestoreCodec.optionalDate("updatedAt", in: data)
        )
    }

    func firestorePayload() -> [String: Any] {
        [
            "id": id,
            "userId": userId,
            "peptideId": peptideId as Any,
            "linkedProtocolId": linkedProtocolId as Any,
            "name": name,
            "category": category.rawValue,
            "form": form,
            "totalAmount": totalAmount,
            "remainingAmount": remainingAmount,
            "unit": unit,
            "doseSize": doseSize,
            "remainingDoses": remainingDoses,
            "vialCount": vialCount,
            "source": source,
            "reconstitutionVolumeML": reconstitutionVolumeML as Any,
            "diluent": diluent,
            "expiryDate": expiryDate as Any,
            "lowStockThreshold": lowStockThreshold,
            "reorderReminderDate": reorderReminderDate as Any,
            "createdAt": createdAt,
            "updatedAt": updatedAt ?? Date.now
        ]
    }
}

extension Metric {
    init?(firestoreID: String, data: [String: Any]) {
        guard let type = MetricType(rawValue: ProtocolTrackerFirestoreCodec.string("type", in: data)) else {
            return nil
        }

        self.init(
            id: ProtocolTrackerFirestoreCodec.string("id", in: data, default: firestoreID),
            userId: ProtocolTrackerFirestoreCodec.string("userId", in: data),
            type: type,
            value: ProtocolTrackerFirestoreCodec.double("value", in: data),
            unit: ProtocolTrackerFirestoreCodec.string("unit", in: data),
            loggedAt: ProtocolTrackerFirestoreCodec.date("loggedAt", in: data),
            protocolId: data["protocolId"] as? String,
            notes: ProtocolTrackerFirestoreCodec.string("notes", in: data)
        )
    }

    func firestorePayload() -> [String: Any] {
        [
            "id": id,
            "userId": userId,
            "type": type.rawValue,
            "value": value,
            "unit": unit,
            "loggedAt": loggedAt,
            "protocolId": protocolId as Any,
            "notes": notes
        ]
    }
}

extension BloodworkResult {
    init?(firestoreID: String, data: [String: Any]) {
        guard
            let status = BloodworkStatus(rawValue: ProtocolTrackerFirestoreCodec.string("status", in: data)),
            let categoryRaw = data["category"] as? String
        else {
            return nil
        }
        let category = BloodworkCategory(legacyRawValue: categoryRaw)

        self.init(
            id: ProtocolTrackerFirestoreCodec.string("id", in: data, default: firestoreID),
            userId: ProtocolTrackerFirestoreCodec.string("userId", in: data),
            testDate: ProtocolTrackerFirestoreCodec.date("testDate", in: data),
            markerName: ProtocolTrackerFirestoreCodec.string("markerName", in: data),
            value: ProtocolTrackerFirestoreCodec.double("value", in: data),
            unit: ProtocolTrackerFirestoreCodec.string("unit", in: data),
            rangeLow: ProtocolTrackerFirestoreCodec.optionalDouble("rangeLow", in: data),
            rangeHigh: ProtocolTrackerFirestoreCodec.optionalDouble("rangeHigh", in: data),
            status: status,
            category: category,
            documentId: data["documentId"] as? String
        )
    }

    func firestorePayload() -> [String: Any] {
        [
            "id": id,
            "userId": userId,
            "testDate": testDate,
            "markerName": markerName,
            "value": value,
            "unit": unit,
            "rangeLow": rangeLow as Any,
            "rangeHigh": rangeHigh as Any,
            "status": status.rawValue,
            "category": category.rawValue,
            "documentId": documentId as Any
        ]
    }
}

extension BloodMarker {
    init?(data: [String: Any]) {
        let name = ProtocolTrackerFirestoreCodec.string("name", in: data)
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        let category = BloodworkCategory(legacyRawValue: ProtocolTrackerFirestoreCodec.string("category", in: data, default: BloodworkCategory.other.rawValue))
        let flag = BloodMarkerFlag(rawValue: ProtocolTrackerFirestoreCodec.string("flag", in: data, default: BloodMarkerFlag.unknown.rawValue)) ?? .unknown
        let trend = BloodMarkerTrend(rawValue: ProtocolTrackerFirestoreCodec.string("trend", in: data, default: BloodMarkerTrend.new.rawValue)) ?? .new

        self.init(
            markerId: ProtocolTrackerFirestoreCodec.string("markerId", in: data, default: BloodworkAnalytics.normalized(name)),
            name: name,
            category: category,
            value: ProtocolTrackerFirestoreCodec.double("value", in: data),
            unit: ProtocolTrackerFirestoreCodec.string("unit", in: data),
            referenceMin: ProtocolTrackerFirestoreCodec.optionalDouble("referenceMin", in: data),
            referenceMax: ProtocolTrackerFirestoreCodec.optionalDouble("referenceMax", in: data),
            referenceText: ProtocolTrackerFirestoreCodec.string("referenceText", in: data),
            optimalMin: ProtocolTrackerFirestoreCodec.optionalDouble("optimalMin", in: data),
            optimalMax: ProtocolTrackerFirestoreCodec.optionalDouble("optimalMax", in: data),
            flag: flag,
            previousValue: ProtocolTrackerFirestoreCodec.optionalDouble("previousValue", in: data),
            trend: trend,
            percentChange: ProtocolTrackerFirestoreCodec.optionalDouble("percentChange", in: data),
            notes: ProtocolTrackerFirestoreCodec.string("notes", in: data)
        )
    }

    func firestorePayload() -> [String: Any] {
        [
            "markerId": markerId,
            "name": name,
            "category": category.rawValue,
            "value": value,
            "unit": unit,
            "referenceMin": referenceMin as Any,
            "referenceMax": referenceMax as Any,
            "referenceText": referenceText,
            "optimalMin": optimalMin as Any,
            "optimalMax": optimalMax as Any,
            "flag": flag.rawValue,
            "previousValue": previousValue as Any,
            "trend": trend.rawValue,
            "percentChange": percentChange as Any,
            "notes": notes
        ]
    }
}

extension BloodTest {
    init?(firestoreID: String, data: [String: Any]) {
        let fastingStatus = BloodTestFastingStatus(rawValue: ProtocolTrackerFirestoreCodec.string("fastingStatus", in: data, default: BloodTestFastingStatus.unknown.rawValue)) ?? .unknown
        let source = BloodTestSource(rawValue: ProtocolTrackerFirestoreCodec.string("source", in: data, default: BloodTestSource.manual.rawValue)) ?? .manual
        let status = BloodTestStatus(rawValue: ProtocolTrackerFirestoreCodec.string("status", in: data, default: BloodTestStatus.normal.rawValue)) ?? .normal
        let markers = ProtocolTrackerFirestoreCodec.dictionaryArray("markers", in: data).compactMap(BloodMarker.init(data:))

        self.init(
            id: ProtocolTrackerFirestoreCodec.string("id", in: data, default: firestoreID),
            userId: ProtocolTrackerFirestoreCodec.string("userId", in: data),
            testName: ProtocolTrackerFirestoreCodec.string("testName", in: data, default: "Blood Work"),
            labName: ProtocolTrackerFirestoreCodec.string("labName", in: data),
            testDate: ProtocolTrackerFirestoreCodec.date("testDate", in: data),
            createdAt: ProtocolTrackerFirestoreCodec.date("createdAt", in: data),
            updatedAt: ProtocolTrackerFirestoreCodec.date("updatedAt", in: data),
            fastingStatus: fastingStatus,
            notes: ProtocolTrackerFirestoreCodec.string("notes", in: data),
            source: source,
            status: status,
            markers: markers
        )
    }

    func firestorePayload() -> [String: Any] {
        [
            "id": id,
            "userId": userId,
            "testName": testName,
            "labName": labName,
            "testDate": testDate,
            "createdAt": createdAt,
            "updatedAt": updatedAt,
            "fastingStatus": fastingStatus.rawValue,
            "notes": notes,
            "source": source.rawValue,
            "status": status.rawValue,
            "markers": markers.map { $0.firestorePayload() }
        ]
    }
}

extension ProtocolTrackerDocument {
    init?(firestoreID: String, data: [String: Any]) {
        guard
            let type = ProtocolDocumentType(rawValue: ProtocolTrackerFirestoreCodec.string("type", in: data)),
            let fileUrl = ProtocolTrackerFirestoreCodec.url("fileUrl", in: data)
        else {
            return nil
        }

        self.init(
            id: ProtocolTrackerFirestoreCodec.string("id", in: data, default: firestoreID),
            userId: ProtocolTrackerFirestoreCodec.string("userId", in: data),
            type: type,
            fileUrl: fileUrl,
            title: ProtocolTrackerFirestoreCodec.string("title", in: data),
            uploadedAt: ProtocolTrackerFirestoreCodec.date("uploadedAt", in: data),
            tags: ProtocolTrackerFirestoreCodec.stringArray("tags", in: data)
        )
    }

    func firestorePayload() -> [String: Any] {
        [
            "id": id,
            "userId": userId,
            "type": type.rawValue,
            "fileUrl": fileUrl.absoluteString,
            "title": title,
            "uploadedAt": uploadedAt,
            "tags": tags
        ]
    }
}

extension JournalEntry {
    init?(firestoreID: String, data: [String: Any]) {
        self.init(
            id: ProtocolTrackerFirestoreCodec.string("id", in: data, default: firestoreID),
            userId: ProtocolTrackerFirestoreCodec.string("userId", in: data),
            title: ProtocolTrackerFirestoreCodec.string("title", in: data),
            body: ProtocolTrackerFirestoreCodec.string("body", in: data),
            mood: ProtocolTrackerFirestoreCodec.int("mood", in: data),
            energy: ProtocolTrackerFirestoreCodec.int("energy", in: data),
            hunger: ProtocolTrackerFirestoreCodec.int("hunger", in: data),
            sleep: ProtocolTrackerFirestoreCodec.double("sleep", in: data),
            sideEffects: ProtocolTrackerFirestoreCodec.stringArray("sideEffects", in: data),
            tags: ProtocolTrackerFirestoreCodec.stringArray("tags", in: data),
            relatedProtocolIds: ProtocolTrackerFirestoreCodec.stringArray("relatedProtocolIds", in: data),
            createdAt: ProtocolTrackerFirestoreCodec.date("createdAt", in: data)
        )
    }

    func firestorePayload() -> [String: Any] {
        [
            "id": id,
            "userId": userId,
            "title": title,
            "body": body,
            "mood": mood,
            "energy": energy,
            "hunger": hunger,
            "sleep": sleep,
            "sideEffects": sideEffects,
            "tags": tags,
            "relatedProtocolIds": relatedProtocolIds,
            "createdAt": createdAt
        ]
    }
}

extension LevelModelPoint {
    init?(data: [String: Any]) {
        self.init(
            id: ProtocolTrackerFirestoreCodec.string("id", in: data, default: UUID().uuidString),
            time: ProtocolTrackerFirestoreCodec.date("time", in: data),
            estimatedActiveAmount: ProtocolTrackerFirestoreCodec.double("estimatedActiveAmount", in: data),
            relativeLevelPercent: ProtocolTrackerFirestoreCodec.double("relativeLevelPercent", in: data)
        )
    }

    func firestorePayload() -> [String: Any] {
        [
            "id": id,
            "time": time,
            "estimatedActiveAmount": estimatedActiveAmount,
            "relativeLevelPercent": relativeLevelPercent
        ]
    }
}

extension LevelModel {
    init?(firestoreID: String, data: [String: Any]) {
        self.init(
            id: ProtocolTrackerFirestoreCodec.string("id", in: data, default: firestoreID),
            userId: ProtocolTrackerFirestoreCodec.string("userId", in: data),
            compoundName: ProtocolTrackerFirestoreCodec.string("compoundName", in: data),
            protocolId: ProtocolTrackerFirestoreCodec.string("protocolId", in: data),
            generatedAt: ProtocolTrackerFirestoreCodec.date("generatedAt", in: data),
            halfLifeHours: ProtocolTrackerFirestoreCodec.double("halfLifeHours", in: data),
            doseUnit: ProtocolTrackerFirestoreCodec.string("doseUnit", in: data),
            points: ProtocolTrackerFirestoreCodec.dictionaryArray("points", in: data).compactMap(LevelModelPoint.init(data:))
        )
    }

    func firestorePayload() -> [String: Any] {
        [
            "id": id,
            "userId": userId,
            "compoundName": compoundName,
            "protocolId": protocolId,
            "generatedAt": generatedAt,
            "halfLifeHours": halfLifeHours,
            "doseUnit": doseUnit,
            "points": points.map { $0.firestorePayload() }
        ]
    }
}
