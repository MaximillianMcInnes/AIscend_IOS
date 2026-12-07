import Foundation
import Testing

@testable import AIscend

struct ConnectedAppGuideTests {
    @Test func guidesMatchHealthSourcesByBundleOrName() {
        let mfp = ConnectedAppGuide.all.first { $0.id == "myfitnesspal" }!
        let garmin = ConnectedAppGuide.all.first { $0.id == "garmin" }!
        #expect(mfp.matches(HealthSourceInfo(name: "MyFitnessPal", bundleIdentifier: "com.myfitnesspal.mfp")))
        #expect(garmin.matches(HealthSourceInfo(name: "Connect", bundleIdentifier: "com.garmin.connect.mobile")))
        #expect(!garmin.matches(HealthSourceInfo(name: "iPhone", bundleIdentifier: "com.apple.health.81C3")))
    }
}
