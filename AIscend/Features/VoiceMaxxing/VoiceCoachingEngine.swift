import Foundation

enum VoiceCoachingCategory: String, Codable, CaseIterable, Hashable, Sendable {
    case pitchComfort = "pitch_comfort"
    case pitchStability = "pitch_stability"
    case resonance
    case intonation
    case breathSupport = "breath_support"
    case speakingPace = "speaking_pace"
    case sentenceEndings = "sentence_endings"
    case vocalFry = "vocal_fry"
    case projection
    case strainPrevention = "vocal_strain_prevention"

    var title: String {
        rawValue.replacingOccurrences(of: "_", with: " ").capitalized
    }
}

enum VoiceCoachingStatus: String, Codable, Hashable, Sendable {
    case improving
    case stable
    case focus
    case limitedData = "limited_data"
}

enum VoiceCoachingPriority: String, Codable, Hashable, Sendable {
    case high
    case medium
    case low
}

struct VoiceCoachingPoint: Codable, Equatable, Hashable, Identifiable, Sendable {
    let category: VoiceCoachingCategory
    let score: Int
    let status: VoiceCoachingStatus
    let observation: String
    let recommendation: String
    let exerciseIds: [String]
    let priority: VoiceCoachingPriority

    var id: String { category.rawValue }
}

struct VoiceCoachingResult: Codable, Equatable, Sendable {
    let summary: String
    let strengths: [VoiceCoachingPoint]
    let priorities: [VoiceCoachingPoint]
    let recommendedExercises: [String]
    let safetyWarnings: [String]
    let nextSessionGoal: String

    var focusAreas: [String] { priorities.map(\.recommendation) }
    var recommendedExerciseIds: [String] { recommendedExercises }
    var safetyNote: String { safetyWarnings.first ?? VoiceSafety.shortDisclaimer }

    init(summary: String, strengths: [VoiceCoachingPoint], priorities: [VoiceCoachingPoint], recommendedExercises: [String], safetyWarnings: [String], nextSessionGoal: String) {
        self.summary = summary
        self.strengths = strengths
        self.priorities = priorities
        self.recommendedExercises = recommendedExercises
        self.safetyWarnings = safetyWarnings
        self.nextSessionGoal = nextSessionGoal
    }

    private enum CodingKeys: String, CodingKey {
        case summary, strengths, priorities, recommendedExercises, safetyWarnings, nextSessionGoal
        case focusAreas, recommendedExerciseIds, safetyNote
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        summary = try container.decode(String.self, forKey: .summary)
        if let points = try? container.decode([VoiceCoachingPoint].self, forKey: .strengths) {
            strengths = points
        } else {
            let legacy = (try? container.decode([String].self, forKey: .strengths)) ?? []
            strengths = legacy.map { VoiceCoachingPoint(category: .pitchStability, score: 70, status: .stable, observation: $0, recommendation: "Continue comfortable practice.", exerciseIds: [], priority: .low) }
        }
        if let points = try? container.decode([VoiceCoachingPoint].self, forKey: .priorities) {
            priorities = points
        } else {
            let legacy = (try? container.decode([String].self, forKey: .focusAreas)) ?? []
            priorities = legacy.map { VoiceCoachingPoint(category: .strainPrevention, score: 50, status: .focus, observation: $0, recommendation: $0, exerciseIds: ["vocal_warm_up_01"], priority: .medium) }
        }
        recommendedExercises = (try? container.decode([String].self, forKey: .recommendedExercises))
            ?? (try? container.decode([String].self, forKey: .recommendedExerciseIds)) ?? []
        safetyWarnings = (try? container.decode([String].self, forKey: .safetyWarnings))
            ?? (try? container.decode(String.self, forKey: .safetyNote)).map { [$0] } ?? [VoiceSafety.shortDisclaimer]
        nextSessionGoal = (try? container.decode(String.self, forKey: .nextSessionGoal)) ?? "Repeat the same phrase with a relaxed, comfortable voice."
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(summary, forKey: .summary)
        try container.encode(strengths, forKey: .strengths)
        try container.encode(priorities, forKey: .priorities)
        try container.encode(recommendedExercises, forKey: .recommendedExercises)
        try container.encode(safetyWarnings, forKey: .safetyWarnings)
        try container.encode(nextSessionGoal, forKey: .nextSessionGoal)
    }
}

struct VoiceCoachingSignals: Sendable {
    var recordingQualityIssues: [VoiceRecordingQualityIssue] = []
    var reportedPain = false
    var reportedStrain = false
    var reportedHoarseness = false
    var trainingDurationMinutes: Double = 0
    var repeatedLowPitchAttempts = false
}

enum VoiceCoachingEngine {
    static func makeCoaching(
        for metrics: VoiceMetrics,
        pitchAnalysis: PitchAnalysisResult? = nil,
        history: [VoiceSession] = [],
        signals: VoiceCoachingSignals = VoiceCoachingSignals(),
        now: Date = .now
    ) -> VoiceCoachingResult {
        let recent = history.filter {
            $0.createdAt >= Calendar.current.date(byAdding: .day, value: -30, to: now) ?? .distantPast
                && $0.metrics.confidenceScore >= PitchAnalysisResult.authoritativeConfidenceThreshold
        }
        let safety = safetyWarnings(metrics: metrics, pitch: pitchAnalysis, history: recent, signals: signals)
        guard metrics.confidenceScore >= 0.35 else {
            let capture = point(.projection, 20, .limitedData, "The recording was not clear enough for reliable personalised coaching.", "Retake the same phrase in a quieter room with the phone about 20–30 cm away.", ["vocal_warm_up_01"], .high)
            return VoiceCoachingResult(
                summary: "The recording was not clear enough for reliable coaching. Try again in a quieter room with the phone about 20–30 cm away.",
                strengths: [], priorities: [capture], recommendedExercises: ["vocal_warm_up_01"],
                safetyWarnings: safety.isEmpty ? [VoiceSafety.shortDisclaimer] : safety,
                nextSessionGoal: "Capture one comfortable standard-phrase recording at a natural volume."
            )
        }

        let historicalStability = average(recent.compactMap(\.metrics.vocalStabilityScore))
        let historicalResonance = average(recent.compactMap(\.metrics.estimatedResonanceScore))
        let historicalVariation = average(recent.compactMap(\.metrics.pitchVariation))
        let historicalVoiced = average(recent.compactMap(\.metrics.voicedPercentage))
        let historicalPace = average(recent.compactMap(\.metrics.speakingRateWordsPerMinute))
        let historicalPause = average(recent.compactMap(\.metrics.averagePauseDuration))
        let historicalMedian = average(recent.compactMap(\.metrics.medianPitchHz))

        let comfortScore = clamp(Int((metrics.confidenceScore * 75 + (metrics.vocalStabilityScore ?? 60) * 0.25).rounded()))
        var comfortObservation = "This sample stayed inside your own observed comfortable range; no population target is used."
        if let current = metrics.medianPitchHz, let baseline = historicalMedian {
            let delta = current - baseline
            comfortObservation = "Your median pitch was \(Int(abs(delta).rounded())) Hz \(delta < 0 ? "lower" : "higher") than your 30-day average. This is a comparison, not a target."
        }

        let stability = clamp(Int((metrics.vocalStabilityScore ?? 50).rounded()))
        let stabilityObservation = comparisonObservation(current: metrics.vocalStabilityScore, baseline: historicalStability, label: "Pitch stability", fallback: "Pitch stayed consistent through much of the voiced sample.")
        let resonance = clamp(Int((metrics.estimatedResonanceScore ?? 55).rounded()))
        let variation = metrics.pitchVariation
        let intonationScore = variation.map { clamp(Int((100 - abs($0 - 2.6) * 18).rounded())) } ?? 50
        let breathScore = breathSupportScore(voiced: metrics.voicedPercentage, pause: metrics.averagePauseDuration)
        let paceScore = speakingPaceScore(metrics.speakingRateWordsPerMinute)
        let ending = sentenceEndingEstimate(pitchAnalysis)
        let fry = vocalFryLikelihood(pitchAnalysis)
        let projectionScore = signals.recordingQualityIssues.contains(.clipped) ? 25 : signals.recordingQualityIssues.contains(.tooQuiet) ? 40 : clamp(Int((metrics.confidenceScore * 80).rounded()))
        let progressive = isProgressivelyUnstable(pitchAnalysis)
        let strainScore = progressive || !safety.isEmpty ? 35 : 82

        var points: [VoiceCoachingPoint] = [
            point(.pitchComfort, comfortScore, status(comfortScore, nil), comfortObservation, "Keep comparison recordings relaxed; never chase a particular low number.", ["comfortable_downward_glides_01"], priority(comfortScore)),
            point(.pitchStability, stability, status(stability, historicalStability), stabilityObservation, "Practise a two-minute reading with easy airflow and natural expression.", ["steady_reading_01"], priority(stability)),
            point(.resonance, resonance, status(resonance, historicalResonance), comparisonObservation(current: metrics.estimatedResonanceScore, baseline: historicalResonance, label: "The resonance estimate", fallback: "The spectral resonance estimate was reasonably consistent."), "Use gentle mmm-to-vowel transitions without pressing the throat.", ["resonant_humming_01"], priority(resonance)),
            point(.intonation, intonationScore, status(intonationScore, historicalVariation.map { Double(clamp(Int((100 - abs($0 - 2.6) * 18).rounded()))) }), variation.map { $0 < 1.3 ? "Pitch movement was limited in this sample." : $0 > 4.8 ? "Pitch movement was broad and occasionally uneven." : "Pitch movement sounded varied without becoming rigid or monotone." } ?? "There was not enough reliable contour data to assess intonation.", "Emphasise key words with small, comfortable pitch movements rather than holding pitch flat.", ["steady_reading_01"], priority(intonationScore)),
            point(.breathSupport, breathScore, status(breathScore, historicalVoiced.map { Double(breathSupportScore(voiced: $0, pause: historicalPause)) }), breathObservation(metrics, baselinePause: historicalPause), "Use complete, comfortable phrases and stop before you need to squeeze out the ending.", ["breath_supported_phrases_01"], priority(breathScore)),
            point(.speakingPace, paceScore, status(paceScore, historicalPace.map { Double(speakingPaceScore($0)) }), paceObservation(metrics, historicalPace: historicalPace, historicalPause: historicalPause), "Aim for a pace that leaves room for complete words and intentional pauses.", ["breath_supported_phrases_01"], priority(paceScore)),
            point(.sentenceEndings, ending.score, ending.status, ending.observation, "Practise a slight downward ending on some statements, not mechanically on every sentence.", ["downward_sentence_endings_01"], priority(ending.score)),
            point(.vocalFry, clamp(100 - fry), .stable, fry < 25 ? "Few fry-like low, irregular frames were detected." : "This sample contained more possible fry-like irregularity; this is an acoustic estimate, not a diagnosis.", "Use easy breath-supported phrases rather than pressing the ends of sentences.", ["yawn_sigh_01"], fry >= 45 ? .high : fry >= 25 ? .medium : .low),
            point(.projection, projectionScore, status(projectionScore, nil), projectionObservation(signals), "Increase audibility with breath energy and clear articulation, not throat pressure.", ["relaxed_projection_01"], priority(projectionScore)),
            point(.strainPrevention, strainScore, progressive ? .focus : .stable, progressive ? "Pitch became progressively less stable during the sample." : "No progressive instability was detected in this sample.", "Warm up gently, keep sessions short, and stop immediately if discomfort appears.", ["vocal_warm_up_01", "yawn_sigh_01"], priority(strainScore))
        ]

        points = points.map { item in
            guard item.category == .vocalFry, let historical = average(recent.map { Double(vocalFryLikelihood($0.pitchAnalysis)) }) else { return item }
            let delta = fry - Int(historical.rounded())
            let observation = abs(delta) >= 5 ? "This recording contained \(abs(delta))% \(delta > 0 ? "more" : "less") possible fry-like activity than your recent sessions." : item.observation
            return point(item.category, item.score, delta <= -5 ? .improving : delta >= 5 ? .focus : .stable, observation, item.recommendation, item.exerciseIds, item.priority)
        }

        let strengths = points.filter { $0.priority == .low && $0.status != .limitedData }
        let priorities = points.filter { $0.priority != .low || $0.status == .limitedData }.sorted { priorityRank($0.priority) > priorityRank($1.priority) }
        let exercises = orderedUnique((priorities.prefix(3).flatMap(\.exerciseIds)) + (strengths.isEmpty ? ["vocal_warm_up_01"] : []))
        let firstPriority = priorities.first
        let summary = firstPriority.map { "Your best next step is \($0.category.title.lowercased()), using comfortable technique rather than chasing a pitch number." }
            ?? "This sample was consistent overall. Keep building sustainable control with the same test phrase."
        return VoiceCoachingResult(
            summary: summary, strengths: strengths, priorities: priorities,
            recommendedExercises: exercises, safetyWarnings: safety,
            nextSessionGoal: firstPriority?.recommendation ?? "Repeat the standard phrase with the same relaxed setup."
        )
    }

    private static func point(_ category: VoiceCoachingCategory, _ score: Int, _ status: VoiceCoachingStatus, _ observation: String, _ recommendation: String, _ exercises: [String], _ priority: VoiceCoachingPriority) -> VoiceCoachingPoint {
        VoiceCoachingPoint(category: category, score: clamp(score), status: status, observation: observation, recommendation: recommendation, exerciseIds: exercises, priority: priority)
    }

    private static func priority(_ score: Int) -> VoiceCoachingPriority { score < 50 ? .high : score < 72 ? .medium : .low }
    private static func priorityRank(_ value: VoiceCoachingPriority) -> Int { value == .high ? 3 : value == .medium ? 2 : 1 }
    private static func status(_ score: Int, _ baseline: Double?) -> VoiceCoachingStatus {
        guard let baseline else { return score >= 72 ? .stable : .focus }
        if Double(score) >= baseline + 5 { return .improving }
        return Double(score) < baseline - 5 ? .focus : .stable
    }
    private static func clamp(_ value: Int) -> Int { min(100, max(0, value)) }
    private static func average(_ values: [Double]) -> Double? { values.isEmpty ? nil : values.reduce(0, +) / Double(values.count) }
    private static func orderedUnique(_ values: [String]) -> [String] { values.reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }

    private static func comparisonObservation(current: Double?, baseline: Double?, label: String, fallback: String) -> String {
        guard let current, let baseline else { return fallback }
        let delta = current - baseline
        guard abs(delta) >= 1 else { return "\(label) was consistent with your 30-day average." }
        return "\(label) \(delta > 0 ? "improved" : "decreased") by \(Int(abs(delta).rounded()))% compared with your 30-day average."
    }

    private static func speakingPaceScore(_ rate: Double?) -> Int {
        guard let rate else { return 50 }
        if rate < 75 { return clamp(Int(55 - (75 - rate) * 0.5)) }
        if rate > 190 { return clamp(Int(60 - (rate - 190) * 0.6)) }
        return clamp(Int(92 - abs(rate - 132) * 0.35))
    }

    private static func breathSupportScore(voiced: Double?, pause: Double?) -> Int {
        let voicedScore = voiced.map { min(90, max(35, $0)) } ?? 55
        let pauseScore = pause.map { $0 >= 0.2 && $0 <= 1.2 ? 85.0 : 55.0 } ?? 60
        return clamp(Int((voicedScore * 0.6 + pauseScore * 0.4).rounded()))
    }

    private static func breathObservation(_ metrics: VoiceMetrics, baselinePause: Double?) -> String {
        guard let pause = metrics.averagePauseDuration else { return "The sample did not contain enough clear internal pauses to estimate breath phrasing." }
        if let baselinePause {
            let change = pause - baselinePause
            return abs(change) < 0.08 ? "Pause control was consistent with your recent sessions." : "Average pauses were \(String(format: "%.2f", abs(change))) seconds \(change > 0 ? "longer" : "shorter") than your recent sessions."
        }
        return "Average detected pauses lasted about \(String(format: "%.2f", pause)) seconds."
    }

    private static func paceObservation(_ metrics: VoiceMetrics, historicalPace: Double?, historicalPause: Double?) -> String {
        guard let pace = metrics.speakingRateWordsPerMinute else { return "Speaking pace could not be estimated reliably from this sample." }
        guard let baseline = historicalPace else { return "Estimated speaking pace was \(Int(pace.rounded())) words per minute; use this as a personal comparison point." }
        let delta = pace - baseline
        var text = "Your speaking pace \(delta >= 0 ? "increased" : "decreased") by \(Int(abs(delta).rounded())) words per minute."
        if let pause = metrics.averagePauseDuration, let historicalPause, delta > 5, pause < historicalPause - 0.08 { text += " Pause control also decreased." }
        return text
    }

    private static func sentenceEndingEstimate(_ pitch: PitchAnalysisResult?) -> (score: Int, status: VoiceCoachingStatus, observation: String) {
        guard let pitch else { return (50, .limitedData, "Sentence-ending movement needs a longer phrase recording.") }
        var segments: [[Double]] = [], current: [Double] = []
        for frame in pitch.contour {
            if frame.isVoiced, let frequency = frame.frequencyHz { current.append(frequency) }
            else if current.count >= 8 { segments.append(current); current = [] }
            else { current = [] }
        }
        if current.count >= 8 { segments.append(current) }
        guard !segments.isEmpty else { return (50, .limitedData, "Sentence-ending movement could not be measured reliably.") }
        let changes = segments.map { segment -> Double in
            let width = min(4, segment.count / 2)
            let start = average(Array(segment.prefix(width))) ?? segment[0]
            let end = average(Array(segment.suffix(width))) ?? segment[segment.count - 1]
            return 12 * log2(end / start)
        }
        let gentleDown = changes.filter { $0 <= -0.4 && $0 >= -4.0 }.count
        let proportion = Double(gentleDown) / Double(changes.count)
        let score = clamp(Int((60 + min(proportion, 0.7) * 35).rounded()))
        return (score, score >= 72 ? .stable : .focus, gentleDown > 0 ? "Some voiced phrases ended with a gentle downward movement." : "Most detected phrase endings stayed level or moved upward.")
    }

    private static func vocalFryLikelihood(_ pitch: PitchAnalysisResult?) -> Int {
        guard let pitch, let median = pitch.medianHz else { return 0 }
        let voiced = pitch.contour.filter(\.isVoiced)
        guard !voiced.isEmpty else { return 0 }
        let lowIrregular = voiced.filter { frame in
            guard let frequency = frame.frequencyHz else { return false }
            return frequency < median * pow(2, -4.0 / 12.0) && frame.confidence < 0.86
        }.count
        return clamp(Int((Double(lowIrregular) / Double(voiced.count) * 100).rounded()))
    }

    private static func isProgressivelyUnstable(_ pitch: PitchAnalysisResult?) -> Bool {
        guard let values = pitch?.contour.compactMap({ $0.isVoiced ? $0.frequencyHz : nil }), values.count >= 18 else { return false }
        let third = values.count / 3
        func deviation(_ slice: ArraySlice<Double>) -> Double {
            let semitones = slice.map { 12 * log2($0 / 440) }
            guard let mean = average(semitones) else { return 0 }
            return sqrt(semitones.reduce(0) { $0 + pow($1 - mean, 2) } / Double(semitones.count))
        }
        return deviation(values.suffix(third)) > deviation(values.prefix(third)) * 1.5 + 0.4
    }

    private static func safetyWarnings(metrics: VoiceMetrics, pitch: PitchAnalysisResult?, history: [VoiceSession], signals: VoiceCoachingSignals) -> [String] {
        var warnings: [String] = []
        if signals.recordingQualityIssues.contains(.clipped) { warnings.append("Clipping or possible shouting was detected. Reduce volume or move farther from the microphone; do not add throat pressure.") }
        if isProgressivelyUnstable(pitch) { warnings.append("The voice became progressively less stable. End the session and rest rather than pushing through fatigue.") }
        if signals.reportedPain { warnings.append("You reported pain. Stop voice training now. Seek advice from a qualified clinician if it persists.") }
        if signals.reportedStrain { warnings.append("You reported vocal strain. Stop training today and return only when speaking feels comfortable.") }
        if signals.reportedHoarseness { warnings.append("You reported hoarseness. Stop training; persistent hoarseness should be assessed by a qualified speech-language pathologist or clinician.") }
        if signals.trainingDurationMinutes > 30 { warnings.append("This training session is longer than the recommended 30-minute limit. Stop and allow recovery time.") }
        if signals.repeatedLowPitchAttempts || repeatedLowerBoundaryAttempts(metrics: metrics, history: history) { warnings.append("Repeated attempts below your recent comfortable boundary were detected. Stop chasing lower notes and return to an easy speaking range.") }
        return warnings
    }

    private static func repeatedLowerBoundaryAttempts(metrics: VoiceMetrics, history: [VoiceSession]) -> Bool {
        guard let current = metrics.minimumPitchHz else { return false }
        let prior = history.prefix(3).compactMap(\.metrics.minimumPitchHz)
        guard prior.count == 3 else { return false }
        let chronological = Array(prior.reversed()) + [current]
        let consistentlyLower = zip(chronological, chronological.dropFirst()).allSatisfy { $1 < $0 }
        guard let first = chronological.first, consistentlyLower else { return false }
        return 12 * log2(first / current) >= 4
    }

    private static func projectionObservation(_ signals: VoiceCoachingSignals) -> String {
        if signals.recordingQualityIssues.contains(.clipped) { return "The recording clipped, which can indicate excessive level or microphone proximity; it does not prove vocal loudness." }
        if signals.recordingQualityIssues.contains(.tooQuiet) { return "The recording level was low. Check microphone distance before increasing vocal effort." }
        return "Recording level supported a usable projection estimate without obvious clipping."
    }
}
