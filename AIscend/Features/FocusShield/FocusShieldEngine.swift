//
//  FocusShieldEngine.swift
//  AIscend
//

import Foundation

enum FocusShieldPhase: Equatable {
    case idle
    case running
    case paused
    case resting
    case completed
}

@MainActor
final class FocusShieldEngine: ObservableObject {
    @Published private(set) var phase: FocusShieldPhase = .idle
    @Published private(set) var remainingSeconds: Int

    let config: FocusShieldConfig

    private var elapsedInPhase = 0
    private let focusSeconds: Int
    private var timer: Timer?

    init(config: FocusShieldConfig) {
        self.config = config
        self.focusSeconds = max(config.durationMinutes * 60, 1)
        self.remainingSeconds = focusSeconds
    }

    var totalPhaseSeconds: Int {
        phase == .resting ? config.restSeconds : focusSeconds
    }

    var progress: Double {
        guard totalPhaseSeconds > 0 else { return 1 }
        return min(Double(elapsedInPhase) / Double(totalPhaseSeconds), 1)
    }

    func start() {
        guard phase == .idle else { return }
        phase = .running
        elapsedInPhase = 0
        remainingSeconds = focusSeconds
        scheduleTimer()
    }

    func pause() {
        guard phase == .running || phase == .resting else { return }
        phase = .paused
        timer?.invalidate()
    }

    func resume() {
        guard phase == .paused else { return }
        phase = elapsedInPhase >= focusSeconds ? .resting : .running
        scheduleTimer()
    }

    func beginRest() {
        guard config.restSeconds > 0 else {
            complete()
            return
        }
        phase = .resting
        elapsedInPhase = 0
        remainingSeconds = config.restSeconds
        scheduleTimer()
    }

    func complete() {
        timer?.invalidate()
        phase = .completed
    }

    func stopEarly() {
        timer?.invalidate()
        phase = .idle
        elapsedInPhase = 0
        remainingSeconds = focusSeconds
    }

    private func scheduleTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
    }

    private func tick() {
        guard phase == .running || phase == .resting else { return }

        elapsedInPhase += 1
        remainingSeconds = max(totalPhaseSeconds - elapsedInPhase, 0)

        guard elapsedInPhase >= totalPhaseSeconds else { return }

        if phase == .running {
            beginRest()
        } else {
            complete()
        }
    }

    deinit {
        timer?.invalidate()
    }
}
