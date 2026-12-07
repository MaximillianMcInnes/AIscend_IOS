//
//  ConnectedSources.swift
//  AIscend
//
//  The apps that reach AIscend through Apple Health, and how to connect each one.
//  Pure logic, unit tested in ConnectedSourcesTests.
//

import Foundation

/// Calories and macros eaten on one day, as one app logged them.
struct NutritionDay: Equatable, Sendable {
    var kcal: Double
    var proteinGrams: Double?
    var carbsGrams: Double?
    var fatGrams: Double?
}

/// An app that writes into Apple Health (HKSource), seen in the last 30 days.
struct HealthSourceInfo: Hashable, Sendable {
    let name: String
    let bundleIdentifier: String
}

/// How to switch on Apple Health sharing in another app. Paths come from each app's own
/// help pages (checked 2026-12-02); menus move, so the copy says where, not every tap.
struct ConnectedAppGuide: Identifiable, Sendable {
    enum Kind: Sendable { case food, fitness }

    let id: String
    let name: String
    let symbol: String
    let kind: Kind
    let howTo: String
    /// Lowercased fragments matched against an HKSource's bundle ID or name.
    let matchFragments: [String]

    func matches(_ source: HealthSourceInfo) -> Bool {
        let haystack = (source.bundleIdentifier + " " + source.name).lowercased()
        return matchFragments.contains { haystack.contains($0) }
    }

    static let all: [ConnectedAppGuide] = [
        ConnectedAppGuide(id: "myfitnesspal", name: "MyFitnessPal", symbol: "fork.knife", kind: .food,
                          howTo: "In MyFitnessPal go to More › Apps & Devices › Apple Health and tap Connect. Allow nutrition.",
                          matchFragments: ["myfitnesspal"]),
        ConnectedAppGuide(id: "loseit", name: "Lose It!", symbol: "fork.knife", kind: .food,
                          howTo: "In Lose It! go to Profile › Automatic Tracking › Apple Health and turn on what to share.",
                          matchFragments: ["loseit", "lose it", "fitnow"]),
        ConnectedAppGuide(id: "cronometer", name: "Cronometer", symbol: "fork.knife", kind: .food,
                          howTo: "In Cronometer go to More › Connect Apps & Devices › Apple Health. Allow nutrition.",
                          matchFragments: ["cronometer"]),
        ConnectedAppGuide(id: "macrofactor", name: "MacroFactor", symbol: "fork.knife", kind: .food,
                          howTo: "In MacroFactor go to More › Integrations › Apple Health and let it write nutrition.",
                          matchFragments: ["macrofactor"]),
        ConnectedAppGuide(id: "yazio", name: "YAZIO", symbol: "fork.knife", kind: .food,
                          howTo: "In YAZIO go to Profile › Automatic tracking › Apple Health and tap Connect.",
                          matchFragments: ["yazio"]),
        ConnectedAppGuide(id: "garmin", name: "Garmin Connect", symbol: "applewatch", kind: .fitness,
                          howTo: "In Garmin Connect open Settings, find Apple Health under connected apps, and turn on steps and sleep.",
                          matchFragments: ["garmin"]),
        ConnectedAppGuide(id: "oura", name: "Oura", symbol: "circle.circle", kind: .fitness,
                          howTo: "In Oura go to Settings › Data sharing › Apple Health and turn on Connect to Health.",
                          matchFragments: ["ouraring", "com.oura"]),
        ConnectedAppGuide(id: "whoop", name: "WHOOP", symbol: "waveform.path.ecg", kind: .fitness,
                          howTo: "In WHOOP go to More › App Settings › Integrations › Apple Health and tap Connect.",
                          matchFragments: ["whoop"]),
        ConnectedAppGuide(id: "strava", name: "Strava", symbol: "figure.run", kind: .fitness,
                          howTo: "In Strava go to You › Settings › Manage Apps and Devices › Health and tap Connect.",
                          matchFragments: ["strava"])
    ]
}
