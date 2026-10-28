//
//  HealthKitHydrationSync.swift
//  AIscend
//
//  Writes hydration and electrolyte logs to Apple Health as dietary samples.
//  Opt-in only: nothing is requested or written until the user enables the
//  "Apple Health" toggle on the hydration page.
//

import Foundation

#if canImport(HealthKit)
import HealthKit
#endif

@MainActor
final class HealthKitHydrationSync {
    static let shared = HealthKitHydrationSync()

    #if canImport(HealthKit)
    private let healthStore: HKHealthStore? = HKHealthStore.isHealthDataAvailable() ? HKHealthStore() : nil

    private var writeTypes: Set<HKSampleType> {
        let identifiers: [HKQuantityTypeIdentifier] = [
            .dietaryWater,
            .dietarySodium,
            .dietaryPotassium,
            .dietaryMagnesium,
            .dietaryCaffeine
        ]
        return Set(identifiers.compactMap { HKQuantityType.quantityType(forIdentifier: $0) })
    }
    #endif

    private init() {}

    var isAvailable: Bool {
        #if canImport(HealthKit)
        healthStore != nil
        #else
        false
        #endif
    }

    /// Requests write access. Returns true when the request completed; HealthKit does not
    /// reveal whether write access was actually granted, so saves may still silently fail.
    func requestAuthorization() async -> Bool {
        #if canImport(HealthKit)
        guard let healthStore else { return false }
        do {
            try await healthStore.requestAuthorization(toShare: writeTypes, read: [])
            return true
        } catch {
            return false
        }
        #else
        return false
        #endif
    }

    /// Saves one sample per non-zero nutrient and returns the sample UUIDs so the
    /// log can delete them again later.
    func save(_ entry: DrinkLogEntry) async -> [String] {
        #if canImport(HealthKit)
        guard let healthStore else { return [] }

        let metadata: [String: Any] = [
            HKMetadataKeyExternalUUID: entry.id,
            HKMetadataKeyFoodType: entry.drinkName
        ]
        var samples: [HKQuantitySample] = []

        func append(_ identifier: HKQuantityTypeIdentifier, _ value: Double, _ unit: HKUnit) {
            guard value > 0, let type = HKQuantityType.quantityType(forIdentifier: identifier) else { return }
            samples.append(
                HKQuantitySample(
                    type: type,
                    quantity: HKQuantity(unit: unit, doubleValue: value),
                    start: entry.loggedAt,
                    end: entry.loggedAt,
                    metadata: metadata
                )
            )
        }

        let milligram = HKUnit.gramUnit(with: .milli)
        append(.dietaryWater, Double(entry.amountMl), .literUnit(with: .milli))
        append(.dietarySodium, Double(entry.sodiumMg), milligram)
        append(.dietaryPotassium, Double(entry.potassiumMg), milligram)
        append(.dietaryMagnesium, Double(entry.magnesiumMg), milligram)
        append(.dietaryCaffeine, Double(entry.caffeineMg), milligram)

        guard !samples.isEmpty else { return [] }

        do {
            try await healthStore.save(samples)
            return samples.map(\.uuid.uuidString)
        } catch {
            return []
        }
        #else
        return []
        #endif
    }

    func delete(sampleIDs: [String]) async {
        #if canImport(HealthKit)
        guard let healthStore, !sampleIDs.isEmpty else { return }
        let uuids = Set(sampleIDs.compactMap(UUID.init(uuidString:)))
        guard !uuids.isEmpty else { return }

        let predicate = HKQuery.predicateForObjects(with: uuids)
        for type in writeTypes {
            _ = try? await healthStore.deleteObjects(of: type, predicate: predicate)
        }
        #endif
    }
}
