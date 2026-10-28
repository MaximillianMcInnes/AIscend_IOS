//
//  NetworkStatusMonitor.swift
//  AIscend
//

import Foundation
import Network

enum NetworkConnectionStatus: Equatable, Sendable {
    case checking
    case online
    case limited
    case offline

    var needsConnectionNotice: Bool {
        self == .offline
    }
}

enum NetworkProbeResult: Equatable, Sendable {
    case reachable(responseTime: TimeInterval)
    case unreachable
}

enum NetworkConnectionPolicy {
    static let slowResponseThreshold: TimeInterval = 2.5

    static func status(
        for result: NetworkProbeResult,
        isConstrained: Bool,
        slowResponseThreshold: TimeInterval = slowResponseThreshold
    ) -> NetworkConnectionStatus {
        switch result {
        case .unreachable:
            return .offline
        case let .reachable(responseTime):
            return isConstrained || responseTime >= slowResponseThreshold ? .limited : .online
        }
    }
}

private enum LiveNetworkProbe {
    static let requestTimeout: TimeInterval = 4

    static func run() async -> NetworkProbeResult {
        guard let url = URL(string: "https://captive.apple.com/hotspot-detect.html") else {
            return .unreachable
        }

        let configuration = URLSessionConfiguration.ephemeral
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.timeoutIntervalForRequest = requestTimeout
        configuration.timeoutIntervalForResource = requestTimeout
        configuration.waitsForConnectivity = false
        configuration.urlCache = nil

        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.timeoutInterval = requestTimeout
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        let startedAt = Date()

        do {
            let (data, response) = try await session.data(for: request)
            guard
                let httpResponse = response as? HTTPURLResponse,
                (200..<300).contains(httpResponse.statusCode),
                let body = String(data: data, encoding: .utf8),
                body.localizedCaseInsensitiveContains("Success")
            else {
                return .unreachable
            }

            return .reachable(responseTime: Date().timeIntervalSince(startedAt))
        } catch {
            return .unreachable
        }
    }
}

@MainActor
final class NetworkStatusMonitor: ObservableObject {
    @Published private(set) var isOnline: Bool = true
    @Published private(set) var status: NetworkConnectionStatus = .checking

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "uk.co.aiscend.network-status")
    private let performsActiveProbes: Bool
    private let probe: @Sendable () async -> NetworkProbeResult
    private let pathFailureGraceNanoseconds: UInt64
    private let probeIntervalNanoseconds: UInt64

    private var pathIsSatisfied = false
    private var pathIsConstrained = false
    private var probeTask: Task<Void, Never>?
    private var pathFailureTask: Task<Void, Never>?
    private var periodicProbeTask: Task<Void, Never>?

    init(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        performsActiveProbes: Bool = false,
        pathFailureGrace: TimeInterval = 6,
        probeInterval: TimeInterval = 20,
        probe: @escaping @Sendable () async -> NetworkProbeResult = { await LiveNetworkProbe.run() }
    ) {
        self.performsActiveProbes = performsActiveProbes
        self.probe = probe
        pathFailureGraceNanoseconds = Self.nanoseconds(for: pathFailureGrace)
        probeIntervalNanoseconds = Self.nanoseconds(for: probeInterval)

        if arguments.contains("--uitest-network-offline") {
            status = .offline
            isOnline = false
            return
        }

        if arguments.contains("--uitest-network-limited") {
            status = .limited
            isOnline = true
            return
        }

        monitor.pathUpdateHandler = { [weak self] path in
            let isSatisfied = path.status == .satisfied
            let isConstrained = path.isConstrained

            Task { @MainActor in
                self?.handlePathUpdate(
                    isSatisfied: isSatisfied,
                    isConstrained: isConstrained
                )
            }
        }
        monitor.start(queue: queue)

        if performsActiveProbes {
            startPeriodicProbes()
        }
    }

    deinit {
        probeTask?.cancel()
        pathFailureTask?.cancel()
        periodicProbeTask?.cancel()
        monitor.cancel()
    }

    /// Re-checks real internet reachability, for example when the app returns to the foreground.
    func refreshNow() {
        guard performsActiveProbes, pathIsSatisfied, probeTask == nil else { return }

        let probe = self.probe
        let failureGrace = pathFailureGraceNanoseconds
        let isConstrained = pathIsConstrained

        probeTask = Task { [weak self] in
            let startedAt = ContinuousClock.now
            let firstResult = await probe()
            guard !Task.isCancelled else { return }

            let result: NetworkProbeResult
            if firstResult == .unreachable {
                let elapsed = startedAt.duration(to: .now)
                let elapsedNanoseconds = Self.nanoseconds(for: elapsed)
                if elapsedNanoseconds < failureGrace {
                    try? await Task.sleep(nanoseconds: failureGrace - elapsedNanoseconds)
                }
                guard !Task.isCancelled else { return }
                result = await probe()
            } else {
                result = firstResult
            }

            guard !Task.isCancelled else { return }
            self?.finishProbe(result, pathWasConstrained: isConstrained)
        }
    }

    private func handlePathUpdate(isSatisfied: Bool, isConstrained: Bool) {
        pathIsSatisfied = isSatisfied
        pathIsConstrained = isConstrained

        if isSatisfied {
            pathFailureTask?.cancel()
            pathFailureTask = nil

            if performsActiveProbes {
                refreshNow()
            } else {
                updateStatus(isConstrained ? .limited : .online)
            }
            return
        }

        probeTask?.cancel()
        probeTask = nil
        guard pathFailureTask == nil else { return }

        let failureGrace = pathFailureGraceNanoseconds
        pathFailureTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: failureGrace)
            guard !Task.isCancelled, let self, !self.pathIsSatisfied else { return }
            self.pathFailureTask = nil
            self.updateStatus(.offline)
        }
    }

    private func finishProbe(_ result: NetworkProbeResult, pathWasConstrained: Bool) {
        probeTask = nil
        guard pathIsSatisfied else { return }

        updateStatus(
            NetworkConnectionPolicy.status(
                for: result,
                isConstrained: pathIsConstrained || pathWasConstrained
            )
        )
    }

    private func startPeriodicProbes() {
        let interval = probeIntervalNanoseconds
        periodicProbeTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: interval)
                guard !Task.isCancelled else { return }
                self?.refreshNow()
            }
        }
    }

    private func updateStatus(_ newStatus: NetworkConnectionStatus) {
        status = newStatus
        isOnline = newStatus != .offline
    }

    nonisolated private static func nanoseconds(for interval: TimeInterval) -> UInt64 {
        UInt64(max(0, interval) * 1_000_000_000)
    }

    nonisolated private static func nanoseconds(for duration: Duration) -> UInt64 {
        let components = duration.components
        let seconds = max(0, components.seconds)
        let attoseconds = max(0, components.attoseconds)
        let secondsPart = UInt64(seconds) * 1_000_000_000
        let fractionalPart = UInt64(attoseconds / 1_000_000_000)
        return secondsPart + fractionalPart
    }
}
