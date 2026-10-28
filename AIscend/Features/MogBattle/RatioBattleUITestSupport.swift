//
//  RatioBattleUITestSupport.swift
//  AIscend
//

import SwiftUI

struct RatioBattleUITestConfiguration: Identifiable {
    let id: String
    let result: RatioBattleResult
    let personAName: String
    let personBName: String
    let initialSlideID: String?
    let reduceMotion: Bool
    let largeDynamicType: Bool

    static func current(arguments: [String] = ProcessInfo.processInfo.arguments) -> RatioBattleUITestConfiguration? {
        guard let argument = arguments.first(where: { $0.hasPrefix("--uitest-ratio-battle=") }) else { return nil }
        let rawScenario = String(argument.dropFirst("--uitest-ratio-battle=".count))
        guard let result = result(for: rawScenario) else { return nil }
        let initialRequest = value(for: "--uitest-ratio-battle-initial=", in: arguments)
        let initialSlideID = slideID(for: initialRequest, result: result)
        let usesLongNames = rawScenario == RatioBattlePreviewFixtures.RegressionScenario.longNames.rawValue
        let launchToken = value(for: "--uitest-ratio-battle-token=", in: arguments) ?? UUID().uuidString

        return RatioBattleUITestConfiguration(
            id: "\(rawScenario)-\(initialRequest ?? "intro")-\(launchToken)",
            result: result,
            personAName: usesLongNames ? "Alexandria Montgomery-Wellington" : "Person A",
            personBName: usesLongNames ? "Christopher Jean-Baptiste Rodriguez" : "Person B",
            initialSlideID: initialSlideID,
            reduceMotion: arguments.contains("--uitest-reduce-motion"),
            largeDynamicType: arguments.contains("--uitest-large-dynamic-type")
        )
    }

    private static func result(for rawScenario: String) -> RatioBattleResult? {
        if let scenario = RatioBattlePreviewFixtures.Scenario(rawValue: rawScenario) {
            return RatioBattlePreviewFixtures.result(scenario)
        }
        if let scenario = RatioBattlePreviewFixtures.RegressionScenario(rawValue: rawScenario) {
            return RatioBattlePreviewFixtures.regressionResult(scenario)
        }
        return nil
    }

    private static func value(for prefix: String, in arguments: [String]) -> String? {
        arguments.first(where: { $0.hasPrefix(prefix) }).map { String($0.dropFirst(prefix.count)) }
    }

    private static func slideID(for request: String?, result: RatioBattleResult) -> String? {
        switch request {
        case "overall", "verdict": return RatioBattleFlowSlide.verdictID
        case "pillars": return RatioBattleFlowSlide.pillarsID
        case "firstRatio": return result.comparisons.first.map { "ratio-\($0.id)" }
        case "firstCategory": return result.comparisons.first.map { "category-\($0.category.id)" }
        default: return nil
        }
    }
}

struct RatioBattleUITestPresentationModifier: ViewModifier {
    @Binding var configuration: RatioBattleUITestConfiguration?

    func body(content: Content) -> some View {
        content.fullScreenCover(item: $configuration) { configuration in
            RatioBattleResultsFlowView(
                result: configuration.result,
                personAImage: nil,
                personBImage: nil,
                personAName: configuration.personAName,
                personBName: configuration.personBName,
                battleID: "uitest-\(configuration.id)",
                initialSlideID: configuration.initialSlideID,
                onClose: { self.configuration = nil },
                onComplete: { self.configuration = nil }
            )
            .environment(\.ratioBattleReduceMotionOverride, configuration.reduceMotion ? true : nil)
            .environment(\.dynamicTypeSize, configuration.largeDynamicType ? .accessibility3 : .large)
        }
    }
}
