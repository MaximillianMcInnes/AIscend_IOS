import AVFoundation
import Foundation
import UIKit

enum VoiceRecordingState: String, Sendable {
    case idle
    case requestingPermission
    case ready
    case recording
    case paused
    case processing
    case completed
    case failed
}

enum VoiceRecordingQualityIssue: String, Codable, CaseIterable, Sendable {
    case tooShort
    case tooQuiet
    case clipped
    case mostlySilence
    case corruptFile

    var title: String {
        switch self {
        case .tooShort: "Recording too short"
        case .tooQuiet: "Input too quiet"
        case .clipped: "Audio may be clipped"
        case .mostlySilence: "Mostly silence"
        case .corruptFile: "Recording unreadable"
        }
    }

    var guidance: String {
        switch self {
        case .tooShort: "Record for the full minimum duration before stopping."
        case .tooQuiet: "Move a little closer or check the selected microphone."
        case .clipped: "Move farther from the microphone and speak at a natural level."
        case .mostlySilence: "Make sure the microphone is unobstructed and speak through most of the prompt."
        case .corruptFile: "Retake the recording; this file cannot be analysed safely."
        }
    }
}

struct VoiceRecordingDiagnostics: Equatable, Sendable {
    let sampleRate: Double
    let channelCount: Int
    let duration: TimeInterval
    let peakAmplitude: Float
    let rmsAmplitude: Float
    let silencePercentage: Double
    let fileSizeBytes: Int64
    let localFilePath: String
}

struct RecordedVoiceFile: Sendable {
    let url: URL
    let recordingType: VoiceRecordingType
    let diagnostics: VoiceRecordingDiagnostics
    let qualityIssues: [VoiceRecordingQualityIssue]
    let microphoneRoute: String?

    var isUsable: Bool {
        !qualityIssues.contains(.tooShort) && !qualityIssues.contains(.corruptFile)
    }
}

struct VoiceRecordingConfiguration: Sendable {
    var sampleRate: Double = 44_100
    var minimumDuration: TimeInterval = 5
    var silenceRMSThreshold: Float = 0.008
    var quietRMSThreshold: Float = 0.015
    var clippingThreshold: Float = 0.985
    var maximumSilencePercentage: Double = 72

    static func `default`(for type: VoiceRecordingType) -> VoiceRecordingConfiguration {
        var value = VoiceRecordingConfiguration()
        switch type {
        case .baseline, .standardPhrase: value.minimumDuration = 8
        case .freeSpeech: value.minimumDuration = 20
        case .sustainedVowel, .pitchGlide: value.minimumDuration = 4
        case .exercise: value.minimumDuration = 5
        }
        return value
    }
}

enum VoiceRecordingError: LocalizedError {
    case permissionDenied
    case missingMicrophone
    case recorderUnavailable
    case invalidState
    case tooShort(required: TimeInterval, actual: TimeInterval)
    case corruptFile
    case interrupted

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            "Microphone access is needed to record a voice sample. Enable Microphone access for AIscend in Settings."
        case .missingMicrophone:
            "No microphone input is available. Connect or select a microphone and try again."
        case .recorderUnavailable:
            "The recorder could not start. Check that another app is not using the microphone."
        case .invalidState:
            "The recorder is not ready for that action."
        case .tooShort(let required, let actual):
            "This sample is \(Int(actual.rounded())) seconds. Record for at least \(Int(required.rounded())) seconds."
        case .corruptFile:
            "The recording file could not be read. Please retake it."
        case .interrupted:
            "Recording paused because audio was interrupted. Review the microphone and resume when ready."
        }
    }
}

enum VoiceRecordingQualityEvaluator {
    static func evaluate(
        samples: [Float],
        sampleRate: Double,
        channelCount: Int,
        fileSizeBytes: Int64,
        localFilePath: String,
        configuration: VoiceRecordingConfiguration
    ) -> (VoiceRecordingDiagnostics, [VoiceRecordingQualityIssue]) {
        let duration = sampleRate > 0 ? Double(samples.count) / sampleRate / Double(max(1, channelCount)) : 0
        guard !samples.isEmpty, sampleRate > 0 else {
            let diagnostics = VoiceRecordingDiagnostics(
                sampleRate: sampleRate, channelCount: channelCount, duration: duration,
                peakAmplitude: 0, rmsAmplitude: 0, silencePercentage: 100,
                fileSizeBytes: fileSizeBytes, localFilePath: localFilePath
            )
            return (diagnostics, [.corruptFile])
        }

        var sumSquares = 0.0
        var peak: Float = 0
        var clippedCount = 0
        for sample in samples {
            let absolute = abs(sample)
            peak = max(peak, absolute)
            sumSquares += Double(sample * sample)
            if absolute >= configuration.clippingThreshold { clippedCount += 1 }
        }
        let rms = Float(sqrt(sumSquares / Double(samples.count)))

        let frameLength = max(1, Int(sampleRate * 0.02) * max(1, channelCount))
        var silentFrames = 0
        var totalFrames = 0
        var start = 0
        while start < samples.count {
            let end = min(samples.count, start + frameLength)
            let frame = samples[start..<end]
            let frameRMS = sqrt(frame.reduce(0.0) { $0 + Double($1 * $1) } / Double(max(1, frame.count)))
            if frameRMS < Double(configuration.silenceRMSThreshold) { silentFrames += 1 }
            totalFrames += 1
            start = end
        }
        let silence = Double(silentFrames) / Double(max(1, totalFrames)) * 100
        let clippedPercentage = Double(clippedCount) / Double(samples.count) * 100

        let diagnostics = VoiceRecordingDiagnostics(
            sampleRate: sampleRate, channelCount: channelCount, duration: duration,
            peakAmplitude: peak, rmsAmplitude: rms, silencePercentage: silence,
            fileSizeBytes: fileSizeBytes, localFilePath: localFilePath
        )
        var issues: [VoiceRecordingQualityIssue] = []
        if duration < configuration.minimumDuration { issues.append(.tooShort) }
        if rms < configuration.quietRMSThreshold { issues.append(.tooQuiet) }
        if clippedPercentage >= 0.10 { issues.append(.clipped) }
        if silence > configuration.maximumSilencePercentage { issues.append(.mostlySilence) }
        return (diagnostics, issues)
    }

    static func inspect(fileURL: URL, configuration: VoiceRecordingConfiguration) throws -> (VoiceRecordingDiagnostics, [VoiceRecordingQualityIssue]) {
        let file = try AVAudioFile(forReading: fileURL)
        let format = file.processingFormat
        let frameCount = AVAudioFrameCount(file.length)
        guard frameCount > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
            throw VoiceRecordingError.corruptFile
        }
        try file.read(into: buffer)
        guard let channelData = buffer.floatChannelData else { throw VoiceRecordingError.corruptFile }
        var samples: [Float] = []
        samples.reserveCapacity(Int(buffer.frameLength) * Int(format.channelCount))
        for frame in 0..<Int(buffer.frameLength) {
            for channel in 0..<Int(format.channelCount) { samples.append(channelData[channel][frame]) }
        }
        let attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
        return evaluate(
            samples: samples, sampleRate: format.sampleRate, channelCount: Int(format.channelCount),
            fileSizeBytes: size, localFilePath: fileURL.path, configuration: configuration
        )
    }
}

@MainActor
final class VoiceRecorderService: NSObject, ObservableObject, @preconcurrency AVAudioRecorderDelegate, @preconcurrency AVAudioPlayerDelegate {
    @Published private(set) var state: VoiceRecordingState = .idle
    @Published private(set) var duration: TimeInterval = 0
    @Published private(set) var currentLevel: Float = 0
    @Published private(set) var waveformSamples: [Float] = []
    @Published private(set) var errorMessage: String?
    @Published private(set) var recordedFile: RecordedVoiceFile?
    @Published private(set) var isPlaying = false

    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var meterTimer: Timer?
    private var activeConfiguration = VoiceRecordingConfiguration()
    private var activeType: VoiceRecordingType = .baseline
    private var currentURL: URL?
    private var observers: [NSObjectProtocol] = []
    private let maximumWaveformSamples = 54

    override init() {
        super.init()
        installAudioObservers()
        removeStaleTemporaryRecordings()
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    func requestPermission() async -> Bool {
        state = .requestingPermission
        let granted = await AVAudioApplication.requestRecordPermission()
        if granted {
            state = .ready
            errorMessage = nil
        } else {
            fail(with: .permissionDenied)
        }
        return granted
    }

    func startRecording(type: VoiceRecordingType, configuration: VoiceRecordingConfiguration? = nil) async throws {
        stopPlayback()
        discardCurrentFile()
        guard await requestPermission() else { throw VoiceRecordingError.permissionDenied }

        activeType = type
        activeConfiguration = configuration ?? .default(for: type)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .measurement,
            options: [.allowBluetoothHFP, .defaultToSpeaker]
        )
        try session.setPreferredSampleRate(activeConfiguration.sampleRate)
        try session.setPreferredInputNumberOfChannels(1)
        try session.setActive(true, options: .notifyOthersOnDeactivation)
        guard !session.currentRoute.inputs.isEmpty else {
            fail(with: .missingMicrophone)
            throw VoiceRecordingError.missingMicrophone
        }

        let url = try makeTemporaryURL()
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: activeConfiguration.sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVEncoderAudioQualityKey: AVAudioQuality.max.rawValue
        ]
        let recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder.delegate = self
        recorder.isMeteringEnabled = true
        recorder.prepareToRecord()
        guard recorder.record() else {
            fail(with: .recorderUnavailable)
            throw VoiceRecordingError.recorderUnavailable
        }

        self.recorder = recorder
        currentURL = url
        recordedFile = nil
        waveformSamples = []
        duration = 0
        currentLevel = 0
        state = .recording
        errorMessage = nil
        startMetering()
    }

    func pauseRecording() {
        guard state == .recording, let recorder else { return }
        recorder.pause()
        duration = recorder.currentTime
        state = .paused
        currentLevel = 0
    }

    func resumeRecording() throws {
        guard state == .paused, let recorder else { throw VoiceRecordingError.invalidState }
        guard recorder.record() else { throw VoiceRecordingError.recorderUnavailable }
        state = .recording
        errorMessage = nil
    }

    func stopRecording() async throws -> RecordedVoiceFile {
        guard state == .recording || state == .paused, let recorder, let url = currentURL else {
            throw VoiceRecordingError.invalidState
        }
        state = .processing
        duration = recorder.currentTime
        recorder.stop()
        stopMetering()
        self.recorder = nil

        do {
            let configuration = activeConfiguration
            let inspection = try await Task.detached(priority: .userInitiated) {
                try VoiceRecordingQualityEvaluator.inspect(fileURL: url, configuration: configuration)
            }.value
            let routeName = AVAudioSession.sharedInstance().currentRoute.inputs.map(\.portName).joined(separator: ", ")
            let result = RecordedVoiceFile(
                url: url, recordingType: activeType,
                diagnostics: inspection.0, qualityIssues: inspection.1,
                microphoneRoute: routeName.isEmpty ? nil : routeName
            )
            if inspection.1.contains(.tooShort) {
                let actual = inspection.0.duration
                discardCurrentFile()
                let error = VoiceRecordingError.tooShort(required: configuration.minimumDuration, actual: actual)
                fail(with: error)
                throw error
            }
            if inspection.1.contains(.corruptFile) {
                discardCurrentFile()
                fail(with: .corruptFile)
                throw VoiceRecordingError.corruptFile
            }
            recordedFile = result
            duration = inspection.0.duration
            state = .completed
            errorMessage = nil
            return result
        } catch let error as VoiceRecordingError {
            throw error
        } catch {
            discardCurrentFile()
            fail(with: .corruptFile)
            throw VoiceRecordingError.corruptFile
        }
    }

    func playPreview() throws {
        guard let file = recordedFile else { throw VoiceRecordingError.invalidState }
        stopPlayback()
        let player = try AVAudioPlayer(contentsOf: file.url)
        player.delegate = self
        player.prepareToPlay()
        guard player.play() else { throw VoiceRecordingError.corruptFile }
        self.player = player
        isPlaying = true
    }

    func stopPlayback() {
        player?.stop()
        player = nil
        isPlaying = false
    }

    func discardRecording() {
        recorder?.stop()
        recorder = nil
        stopMetering()
        stopPlayback()
        discardCurrentFile()
        recordedFile = nil
        duration = 0
        currentLevel = 0
        waveformSamples = []
        errorMessage = nil
        state = .ready
        deactivateAudioSession()
    }

    func releaseSubmittedRecording() {
        stopPlayback()
        currentURL = nil
        recordedFile = nil
        state = .idle
        deactivateAudioSession()
    }

    func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        discardCurrentFile()
        fail(with: .corruptFile)
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        self.player = nil
        isPlaying = false
        if !flag { errorMessage = VoiceRecordingError.corruptFile.localizedDescription }
    }

    private func startMetering() {
        stopMetering()
        meterTimer = Timer.scheduledTimer(withTimeInterval: 0.06, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let recorder = self.recorder else { return }
                self.duration = recorder.currentTime
                guard self.state == .recording else { return }
                recorder.updateMeters()
                let decibels = recorder.averagePower(forChannel: 0)
                let linear = max(0, min(1, pow(10, decibels / 20)))
                self.currentLevel = self.currentLevel * 0.35 + linear * 0.65
                self.waveformSamples.append(self.currentLevel)
                if self.waveformSamples.count > self.maximumWaveformSamples {
                    self.waveformSamples.removeFirst(self.waveformSamples.count - self.maximumWaveformSamples)
                }
            }
        }
    }

    private func stopMetering() {
        meterTimer?.invalidate()
        meterTimer = nil
        currentLevel = 0
    }

    private func installAudioObservers() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            Task { @MainActor in self?.handleInterruption(note) }
        })
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.handleRouteChange() }
        })
        observers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.state == .recording else { return }
                self.pauseRecording()
                self.errorMessage = "Recording paused when AIscend moved to the background."
            }
        })
    }

    private func handleInterruption(_ notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            if state == .recording { pauseRecording() }
            errorMessage = VoiceRecordingError.interrupted.localizedDescription
        case .ended:
            if state == .paused { errorMessage = "Audio is available again. Resume when you are ready." }
        @unknown default: break
        }
    }

    private func handleRouteChange() {
        guard state == .recording || state == .paused else { return }
        if AVAudioSession.sharedInstance().currentRoute.inputs.isEmpty {
            pauseRecording()
            errorMessage = VoiceRecordingError.missingMicrophone.localizedDescription
        } else if state == .recording {
            errorMessage = "Microphone route changed. Check the selected input before continuing."
        }
    }

    private func makeTemporaryURL() throws -> URL {
        let directory = Self.temporaryDirectory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("voice-\(UUID().uuidString).wav")
    }

    private static var temporaryDirectory: URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("AIscend", isDirectory: true)
            .appendingPathComponent("VoiceMaxxing", isDirectory: true)
            .appendingPathComponent("Recordings", isDirectory: true)
    }

    private func removeStaleTemporaryRecordings() {
        let directory = Self.temporaryDirectory
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]
        ) else { return }
        let cutoff = Date().addingTimeInterval(-24 * 60 * 60)
        for file in files {
            let date = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            if (date ?? .distantPast) < cutoff { try? FileManager.default.removeItem(at: file) }
        }
    }

    private func discardCurrentFile() {
        if let currentURL { try? FileManager.default.removeItem(at: currentURL) }
        currentURL = nil
    }

    private func fail(with error: VoiceRecordingError) {
        state = .failed
        errorMessage = error.localizedDescription
        stopMetering()
    }

    private func deactivateAudioSession() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

typealias VoiceRecordingService = VoiceRecorderService
