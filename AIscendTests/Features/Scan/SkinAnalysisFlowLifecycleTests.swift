//
//  SkinAnalysisFlowLifecycleTests.swift
//  AIscendTests
//

import Foundation
import Testing
import UIKit
@testable import AIscend

struct SkinAnalysisFlowLifecycleTests {
    @Test @MainActor
    func acceptedAnalysisReconnectsAfterBackgroundWithoutStaleTaskOverwritingResume() async throws {
        let service = LifecycleSkinAnalysisService()
        let viewModel = SkinAnalysisFlowViewModel(service: service)

        viewModel.select(image: UIImage(), data: Data([0xFF, 0xD8, 0xFF]))
        viewModel.beginAnalysis()

        let reachedProcessing = await eventually {
            if case .processing = viewModel.phase { return true }
            return false
        }
        #expect(reachedProcessing)

        viewModel.enterBackground()
        let keptPolling: Bool
        if case .processing = viewModel.phase { keptPolling = true } else { keptPolling = false }
        #expect(keptPolling, "An accepted server job should keep polling while iOS grants background time.")

        viewModel.handleBackgroundTimeExpired()
        let paused: Bool
        if case .paused = viewModel.phase { paused = true } else { paused = false }
        #expect(paused, "Polling should pause cleanly once background time runs out.")

        viewModel.enterForeground()
        let resumed = await eventually {
            await service.resumeCallCount > 0
        }
        #expect(resumed)

        try await Task.sleep(nanoseconds: 80_000_000)
        let stillProcessing: Bool
        if case .processing = viewModel.phase { stillProcessing = true } else { stillProcessing = false }
        #expect(stillProcessing, "The cancelled pre-background task must not overwrite the resumed task's phase.")

        viewModel.pauseForDismissal()
    }

    @Test @MainActor
    func acceptedAnalysisPausesForReconnectInsteadOfShowingTimeoutFailure() async {
        let viewModel = SkinAnalysisFlowViewModel(service: TimeoutAfterAcceptanceSkinAnalysisService())
        viewModel.select(image: UIImage(), data: Data([0xFF, 0xD8, 0xFF]))

        viewModel.beginAnalysis()

        let paused = await eventually {
            if case .paused = viewModel.phase { return true }
            return false
        }
        #expect(paused)
    }

    @Test @MainActor
    func longWaitWarningAppearsOnlyAfterAcceptedAnalysisExceedsDelay() async {
        let service = LifecycleSkinAnalysisService()
        let viewModel = SkinAnalysisFlowViewModel(
            service: service,
            longWaitWarningDelay: 0.12
        )

        viewModel.select(image: UIImage(), data: Data([0xFF, 0xD8, 0xFF]))
        viewModel.beginAnalysis()
        #expect(!viewModel.isTakingLongerThanExpected)

        let reachedProcessing = await eventually {
            if case .processing = viewModel.phase { return true }
            return false
        }
        #expect(reachedProcessing)
        #expect(!viewModel.isTakingLongerThanExpected)

        let warningAppeared = await eventually {
            viewModel.isTakingLongerThanExpected
        }
        #expect(warningAppeared)

        viewModel.pauseForDismissal()
    }

    @MainActor
    private func eventually(
        attempts: Int = 100,
        condition: @escaping @MainActor () async -> Bool
    ) async -> Bool {
        for _ in 0..<attempts {
            if await condition() { return true }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return false
    }
}

private actor TimeoutAfterAcceptanceSkinAnalysisService: SkinAnalysisFlowServicing {
    func start(
        imageData: Data,
        onProgress: (@Sendable (SkinAnalysisServiceProgress) async -> Void)?,
        onAccepted: (@Sendable (String) async -> Void)?
    ) async throws -> SavedSkinScan {
        await onAccepted?("16bb9d77-a3d1-4d89-94a8-0ed949f67729")
        await onProgress?(.processing)
        throw SkinAnalysisAPIError.timedOut
    }

    func resume(
        onProgress: (@Sendable (SkinAnalysisServiceProgress) async -> Void)?
    ) async throws -> SavedSkinScan? {
        throw SkinAnalysisAPIError.timedOut
    }
}

private actor LifecycleSkinAnalysisService: SkinAnalysisFlowServicing {
    private(set) var resumeCallCount = 0

    func start(
        imageData: Data,
        onProgress: (@Sendable (SkinAnalysisServiceProgress) async -> Void)?,
        onAccepted: (@Sendable (String) async -> Void)?
    ) async throws -> SavedSkinScan {
        await onProgress?(.uploading)
        await onAccepted?("16bb9d77-a3d1-4d89-94a8-0ed949f67729")
        await onProgress?(.processing)
        try await Task.sleep(nanoseconds: 30_000_000_000)
        throw CancellationError()
    }

    func resume(
        onProgress: (@Sendable (SkinAnalysisServiceProgress) async -> Void)?
    ) async throws -> SavedSkinScan? {
        resumeCallCount += 1
        await onProgress?(.processing)
        try await Task.sleep(nanoseconds: 30_000_000_000)
        throw CancellationError()
    }
}

struct SkinLabsStepScheduleTests {
    @Test
    func sevenStepsSpanAboutTwoAndAHalfMinutesWithEvenPacing() {
        let steps = SkinLabsLiveActivityAttributes.steps
        #expect(steps.count == 7)
        #expect(SkinAnalysisPresentationStage.allCases.count == steps.count)
        #expect((140...160).contains(SkinLabsLiveActivityAttributes.expectedDuration))
        let durations = steps.map(\.duration)
        #expect((durations.max() ?? 0) - (durations.min() ?? 0) <= 10)
    }

    @Test
    func scheduleWalksEveryStepAndHoldsOnTheLast() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let attributes = SkinLabsLiveActivityAttributes(startedAt: start)
        #expect(SkinLabsLiveActivityAttributes.stepIndex(at: start, startedAt: start) == 0)
        for index in SkinLabsLiveActivityAttributes.steps.indices {
            let midpoint = attributes.interval(forStep: index).lowerBound.addingTimeInterval(1)
            #expect(SkinLabsLiveActivityAttributes.stepIndex(at: midpoint, startedAt: start) == index)
        }
        let wayLate = start.addingTimeInterval(SkinLabsLiveActivityAttributes.expectedDuration * 3)
        #expect(SkinAnalysisPresentationStage.scheduled(at: wayLate, acceptedAt: start) == .finalising)
    }
}
