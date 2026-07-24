import Foundation

enum VoiceExerciseDifficulty: String, Codable, Hashable, Sendable {
    case beginner
    case intermediate
}

struct VoiceExercise: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let goal: String
    let instructions: [String]
    let durationSeconds: Int
    let repetitions: Int
    let audioPromptText: String
    let contraindications: [String]
    let stopConditions: [String]
    let difficulty: VoiceExerciseDifficulty
    let metricTrained: VoiceCoachingCategory
    let symbol: String
    let recordingType: VoiceRecordingType

    var subtitle: String { goal }

    static func exercise(for id: String) -> VoiceExercise? {
        let aliases = ["easy-hum": "resonant_humming_01", "breath-phrasing": "breath_supported_phrases_01", "gentle-glide": "comfortable_downward_glides_01"]
        return library.first { $0.id == (aliases[id] ?? id) }
    }

    static let library: [VoiceExercise] = [
        VoiceExercise(id: "resonant_humming_01", title: "Resonant humming", goal: "Explore an easy, forward-feeling resonance without changing your natural pitch.", instructions: ["Hum gently on “mmm.”", "Transition into “mmm-ah,” “mmm-oh,” and “mmm-uh.”", "Keep your jaw and throat relaxed.", "Notice vibration as a perception cue; do not force it into your chest."], durationSeconds: 90, repetitions: 4, audioPromptText: "Mmm. Mmm-ah. Mmm-oh. Mmm-uh.", contraindications: ["Active throat pain", "Recent voice loss"], stopConditions: ["Pain", "Scratchiness", "Increasing throat pressure"], difficulty: .beginner, metricTrained: .resonance, symbol: "waveform", recordingType: .sustainedVowel),
        VoiceExercise(id: "comfortable_downward_glides_01", title: "Comfortable downward glides", goal: "Practise smooth control slightly below your starting pitch without chasing a lowest note.", instructions: ["Begin at a comfortable speaking pitch.", "Glide slightly downward on a gentle hum.", "Stop before the voice becomes unstable or strained.", "Return to your starting pitch and rest."], durationSeconds: 60, repetitions: 5, audioPromptText: "Mmm—glide gently down, then release.", contraindications: ["Pain or persistent hoarseness", "Recent repeated low-pitch attempts"], stopConditions: ["Instability", "Strain", "Pressure", "Need to push lower"], difficulty: .beginner, metricTrained: .pitchComfort, symbol: "chart.line.downtrend.xyaxis", recordingType: .pitchGlide),
        VoiceExercise(id: "steady_reading_01", title: "Steady reading", goal: "Build consistent airflow and pitch while keeping natural expression.", instructions: ["Read the standard passage slowly.", "Keep pitch movement controlled but natural.", "Avoid holding one rigid note.", "Pause comfortably at punctuation."], durationSeconds: 120, repetitions: 1, audioPromptText: VoicePrompt.standard.text, contraindications: ["Pain while speaking"], stopConditions: ["Voice becomes progressively unstable", "Running out of comfortable breath"], difficulty: .beginner, metricTrained: .pitchStability, symbol: "text.book.closed", recordingType: .standardPhrase),
        VoiceExercise(id: "downward_sentence_endings_01", title: "Downward sentence endings", goal: "Explore a slight downward inflection on statements without making every ending mechanical.", instructions: ["Read one short statement naturally.", "Let the final stressed word settle slightly downward.", "Repeat with a neutral ending for contrast.", "Do not push the final word below your comfortable range."], durationSeconds: 90, repetitions: 6, audioPromptText: "I finished the task today. The next step is clear.", contraindications: ["Voice fatigue"], stopConditions: ["Pressed endings", "Pitch drop becomes unstable"], difficulty: .intermediate, metricTrained: .sentenceEndings, symbol: "text.line.last.and.arrowtriangle.forward", recordingType: .exercise),
        VoiceExercise(id: "breath_supported_phrases_01", title: "Breath-supported phrases", goal: "Coordinate comfortable breath with complete phrases without squeezing the throat.", instructions: ["Inhale comfortably without lifting your shoulders.", "Speak one phrase on an easy exhale.", "Stop before running out of breath.", "Rest, then repeat at a natural volume."], durationSeconds: 90, repetitions: 6, audioPromptText: "I can finish this phrase with an easy, steady breath.", contraindications: ["Shortness of breath unrelated to the exercise"], stopConditions: ["Dizziness", "Throat squeezing", "Air hunger"], difficulty: .beginner, metricTrained: .breathSupport, symbol: "wind", recordingType: .exercise),
        VoiceExercise(id: "relaxed_projection_01", title: "Relaxed projection", goal: "Increase audibility through breath energy rather than throat pressure.", instructions: ["Imagine addressing someone several metres away.", "Keep the neck, jaw, and shoulders easy.", "Increase breath energy, not throat pressure.", "Return to conversational volume between repetitions."], durationSeconds: 75, repetitions: 5, audioPromptText: "Good morning. I have something clear to share.", contraindications: ["Clipping or shouting detected", "Current hoarseness"], stopConditions: ["Shouting", "Throat pressure", "Harshness", "Pain"], difficulty: .intermediate, metricTrained: .projection, symbol: "speaker.wave.2", recordingType: .exercise),
        VoiceExercise(id: "yawn_sigh_01", title: "Yawn-sigh", goal: "Release excess effort and transition into relaxed short phrases.", instructions: ["Begin with a gentle yawn-like openness.", "Exhale into a relaxed sigh.", "Add a short spoken phrase at the end.", "Keep the movement small and comfortable."], durationSeconds: 60, repetitions: 5, audioPromptText: "Hah… today feels easy.", contraindications: ["Jaw pain or dizziness"], stopConditions: ["Light-headedness", "Jaw discomfort", "Throat irritation"], difficulty: .beginner, metricTrained: .strainPrevention, symbol: "figure.mind.and.body", recordingType: .exercise),
        VoiceExercise(id: "vocal_warm_up_01", title: "Vocal warm-up", goal: "Prepare the voice gently before longer training.", instructions: ["Begin with light lip trills.", "Add gentle humming.", "Use two or three small pitch glides.", "Finish with a short, easy reading."], durationSeconds: 180, repetitions: 1, audioPromptText: "Brrr. Mmm. A small easy glide. Then a comfortable phrase.", contraindications: ["Pain", "Persistent hoarseness", "Loss of voice"], stopConditions: ["Any symptom worsens", "Voice becomes less stable"], difficulty: .beginner, metricTrained: .strainPrevention, symbol: "sunrise", recordingType: .exercise)
    ]
}
