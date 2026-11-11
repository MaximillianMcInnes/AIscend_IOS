//
//  CendiDailyCheckIn.swift
//  AIscend
//
//  Cendi asks one quick question a day on Home ("How'd you sleep?"). The answer
//  gets a reply and one small tweak for today the user can tick off. Answers are
//  kept per account so the weekly recap can reflect them back. Advice stays
//  cosmetic and everyday: no diagnosis, no guilt.
//

import Foundation
import SwiftUI

struct CendiTweak: Equatable {
    let title: String
    let detail: String
    let symbol: String
}

struct CendiCheckInAnswer: Identifiable, Equatable {
    let id: String
    let label: String
    let reply: String
    var mood: AIscendMascot.Mood = .happy
    let tweak: CendiTweak
    /// Counts as a "good day" for this question in the weekly recap.
    var isPositive = false
}

struct CendiCheckInQuestion: Identifiable, Equatable {
    let id: String
    let prompt: String
    /// How the weekly recap names the good answers, e.g. "slept well".
    let recapPhrase: String
    let answers: [CendiCheckInAnswer]

    func answer(id: String) -> CendiCheckInAnswer? {
        answers.first { $0.id == id }
    }
}

struct CendiCheckInRecord: Codable, Equatable {
    let dayKey: String
    let questionID: String
    let answerID: String
    var tweakDone: Bool
    let answeredAt: Date
}

enum CendiCheckInBank {
    static let questions: [CendiCheckInQuestion] = [
        CendiCheckInQuestion(
            id: "sleep",
            prompt: "How’d you sleep last night?",
            recapPhrase: "slept well",
            answers: [
                CendiCheckInAnswer(
                    id: "great", label: "Great",
                    reply: "Love that. Rested skin shows. Let’s use it.",
                    mood: .celebrating,
                    tweak: CendiTweak(title: "Same bedtime tonight", detail: "Aim for the same time as last night. Steady sleep beats one big lie-in.", symbol: "moon.stars.fill"),
                    isPositive: true
                ),
                CendiCheckInAnswer(
                    id: "okay", label: "Okay",
                    reply: "Fair. Let’s keep today steady.",
                    tweak: CendiTweak(title: "Get some morning light", detail: "5 to 10 minutes of daylight outside early helps you sleep better tonight.", symbol: "sun.max.fill")
                ),
                CendiCheckInAnswer(
                    id: "rough", label: "Rough",
                    reply: "Ah, sorry. Let’s go easy today and de-puff.",
                    mood: .waiting,
                    tweak: CendiTweak(title: "Cold rinse de-puff", detail: "Splash cold water on your face for 30 seconds, and keep coffee before 2pm.", symbol: "drop.fill")
                )
            ]
        ),
        CendiCheckInQuestion(
            id: "skin",
            prompt: "How’s your skin feeling today?",
            recapPhrase: "felt good about your skin",
            answers: [
                CendiCheckInAnswer(
                    id: "clear", label: "Clear",
                    reply: "Nice. Don’t change a winning routine.",
                    mood: .celebrating,
                    tweak: CendiTweak(title: "SPF before you go out", detail: "Finish your morning routine with SPF so today’s progress sticks.", symbol: "sun.max.fill"),
                    isPositive: true
                ),
                CendiCheckInAnswer(
                    id: "oily", label: "Oily",
                    reply: "Got it. We’ll keep things light today.",
                    tweak: CendiTweak(title: "Gentle double cleanse", detail: "Tonight, cleanse twice with a gentle cleanser and skip heavy creams.", symbol: "bubbles.and.sparkles.fill")
                ),
                CendiCheckInAnswer(
                    id: "dry", label: "Dry",
                    reply: "Thirsty skin. Let’s add moisture back.",
                    tweak: CendiTweak(title: "Moisturise on damp skin", detail: "Apply moisturiser within a minute of washing, and have an extra glass of water.", symbol: "humidity.fill")
                ),
                CendiCheckInAnswer(
                    id: "breakout", label: "Breaking out",
                    reply: "Happens to everyone. Hands off, we’ve got this.",
                    mood: .waiting,
                    tweak: CendiTweak(title: "Hands off, fresh pillowcase", detail: "Don’t pick, and swap your pillowcase tonight. Small things that really help.", symbol: "hand.raised.fill")
                )
            ]
        ),
        CendiCheckInQuestion(
            id: "energy",
            prompt: "How’s your energy right now?",
            recapPhrase: "had good energy",
            answers: [
                CendiCheckInAnswer(
                    id: "high", label: "High",
                    reply: "Let’s use it. Good day for the full routine.",
                    mood: .celebrating,
                    tweak: CendiTweak(title: "Do the full routine", detail: "You’ve got the energy, so tick off every step today.", symbol: "bolt.fill"),
                    isPositive: true
                ),
                CendiCheckInAnswer(
                    id: "normal", label: "Normal",
                    reply: "Steady works. One step at a time.",
                    tweak: CendiTweak(title: "Posture reset", detail: "Once this afternoon, roll your shoulders back and lift your chin for a minute.", symbol: "figure.stand")
                ),
                CendiCheckInAnswer(
                    id: "drained", label: "Drained",
                    reply: "Low battery, got it. Quick version today.",
                    mood: .waiting,
                    tweak: CendiTweak(title: "The 2-minute version", detail: "Just cleanse and moisturise tonight. Showing up small still counts.", symbol: "battery.25percent")
                )
            ]
        ),
        CendiCheckInQuestion(
            id: "day",
            prompt: "How packed is your day?",
            recapPhrase: "had room to breathe",
            answers: [
                CendiCheckInAnswer(
                    id: "chill", label: "Chill",
                    reply: "Perfect day to get ahead.",
                    mood: .celebrating,
                    tweak: CendiTweak(title: "Take a progress photo", detail: "Same light, same angle. Future you will love the comparison.", symbol: "camera.fill"),
                    isPositive: true
                ),
                CendiCheckInAnswer(
                    id: "normal", label: "Normal",
                    reply: "Normal’s good. Let’s keep the streak going.",
                    tweak: CendiTweak(title: "Water with every meal", detail: "Have a glass of water with each meal today.", symbol: "drop.fill")
                ),
                CendiCheckInAnswer(
                    id: "slammed", label: "Slammed",
                    reply: "Busy one. I’ll keep it tiny for you.",
                    mood: .thinking,
                    tweak: CendiTweak(title: "One step only", detail: "Pick the single easiest step in your routine and just do that one.", symbol: "checkmark.circle.fill")
                )
            ]
        ),
        CendiCheckInQuestion(
            id: "mood",
            prompt: "How are you feeling today?",
            recapPhrase: "felt good",
            answers: [
                CendiCheckInAnswer(
                    id: "good", label: "Good",
                    reply: "Love that. Let’s ride it.",
                    mood: .celebrating,
                    tweak: CendiTweak(title: "Note one win", detail: "Think of one thing you like about how you look today. Say it to yourself.", symbol: "heart.fill"),
                    isPositive: true
                ),
                CendiCheckInAnswer(
                    id: "meh", label: "Meh",
                    reply: "Meh days are allowed. Small wins help.",
                    tweak: CendiTweak(title: "10-minute walk", detail: "A short walk outside lifts your mood and gets the blood flowing to your skin.", symbol: "figure.walk")
                ),
                CendiCheckInAnswer(
                    id: "stressed", label: "Stressed",
                    reply: "Deep breath. We’ll keep today simple.",
                    mood: .waiting,
                    tweak: CendiTweak(title: "Box breathing", detail: "In for 4, hold 4, out for 4, hold 4. Four rounds. Calmer you, calmer skin.", symbol: "wind")
                )
            ]
        )
    ]

    static func question(id: String) -> CendiCheckInQuestion? {
        questions.first { $0.id == id }
    }

    /// One question per day, never the same as yesterday's.
    static func question(for date: Date, calendar: Calendar = .current) -> CendiCheckInQuestion {
        let day = calendar.ordinality(of: .day, in: .era, for: date) ?? 0
        return questions[((day % questions.count) + questions.count) % questions.count]
    }
}

@MainActor
final class CendiCheckInStore: ObservableObject {
    static let shared = CendiCheckInStore()

    /// Old answers past this many days are dropped; the recap only looks back a week.
    private static let retentionDays = 60

    @Published private(set) var records: [String: CendiCheckInRecord] = [:]
    private var userID: String?
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func configure(userID: String?) {
        guard userID != self.userID else { return }
        self.userID = userID
        records = load()
    }

    func question(now: Date = .now) -> CendiCheckInQuestion {
        if let record = todayRecord(now: now), let question = CendiCheckInBank.question(id: record.questionID) {
            return question
        }
        return CendiCheckInBank.question(for: now)
    }

    func todayRecord(now: Date = .now) -> CendiCheckInRecord? {
        records[AIscendDayKey.string(for: now)]
    }

    func answer(_ answer: CendiCheckInAnswer, to question: CendiCheckInQuestion, now: Date = .now) {
        let key = AIscendDayKey.string(for: now)
        records[key] = CendiCheckInRecord(
            dayKey: key,
            questionID: question.id,
            answerID: answer.id,
            tweakDone: false,
            answeredAt: now
        )
        save()
        AnalyticsManager.logEvent("cendi_checkin_answered", parameters: ["question": question.id, "answer": answer.id])
    }

    /// Lets the user change today's answer. A tweak already ticked stays counted.
    func clearToday(now: Date = .now) {
        let key = AIscendDayKey.string(for: now)
        guard records[key]?.tweakDone != true else { return }
        records[key] = nil
        save()
    }

    func setTweakDone(_ done: Bool, now: Date = .now) {
        let key = AIscendDayKey.string(for: now)
        guard var record = records[key], record.tweakDone != done else { return }
        record.tweakDone = done
        records[key] = record
        save()
        if done {
            // A real thing the user did today, so it counts toward the streak like any action.
            NotificationCenter.default.post(name: .aiscendActionCompleted, object: nil)
            AnalyticsManager.logEvent("cendi_tweak_done", parameters: ["question": record.questionID])
        }
    }

    /// Answers from the `days` days ending today, newest first.
    func records(inLast days: Int, now: Date = .now, calendar: Calendar = .current) -> [CendiCheckInRecord] {
        let today = calendar.startOfDay(for: now)
        return (0..<max(days, 0)).compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: today).flatMap { records[AIscendDayKey.string(for: $0)] }
        }
    }

    // MARK: - Persistence

    private var storageKey: String? {
        userID.map { "aiscend.cendi.checkins.\($0)" }
    }

    private func load() -> [String: CendiCheckInRecord] {
        guard let storageKey,
              let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: CendiCheckInRecord].self, from: data)
        else { return [:] }
        return decoded
    }

    private func save() {
        guard let storageKey else { return }
        let cutoff = Calendar.current.date(byAdding: .day, value: -Self.retentionDays, to: .now) ?? .distantPast
        let cutoffKey = AIscendDayKey.string(for: cutoff)
        let kept = records.filter { $0.key >= cutoffKey }
        if kept.count != records.count { records = kept }
        if let data = try? JSONEncoder().encode(kept) {
            defaults.set(data, forKey: storageKey)
        }
    }
}

// MARK: - Home card

/// Sits under Cendi's coach bubble on Home: today's question with quick replies, then
/// Cendi's reply and the day's tweak to tick off.
struct CendiCheckInCard: View {
    @ObservedObject var store: CendiCheckInStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cendiEvent: CendiEvent?

    var body: some View {
        let question = store.question()
        let record = store.todayRecord()
        let answer = record.flatMap { question.answer(id: $0.answerID) }

        VStack(alignment: .leading, spacing: 12) {
            if let record, let answer {
                answeredContent(question: question, answer: answer, record: record)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else {
                questionContent(question)
                    .transition(.opacity)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.75))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.28), lineWidth: 1)
        )
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.42, dampingFraction: 0.82), value: record)
        .accessibilityIdentifier("cendi-checkin-card")
    }

    private func questionContent(_ question: CendiCheckInQuestion) -> some View {
        // Even rows: 4 answers sit 2×2, 3 sit in one row, so no chip is ever left alone.
        let columnCount = question.answers.count == 4 ? 2 : min(question.answers.count, 3)

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                CendiView(mood: .curious, size: 44, showsHalo: false, isInteractive: false)
                VStack(alignment: .leading, spacing: 4) {
                    eyebrow("CENDI ASKS")
                    Text(question.prompt)
                        .font(.system(size: 19, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: max(columnCount, 1)), spacing: 8) {
                ForEach(question.answers) { answer in
                    Button {
                        AIscendHaptics.selection()
                        store.answer(answer, to: question)
                    } label: {
                        Text(answer.label)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                            .background(Capsule(style: .continuous).fill(AIscendTheme.Colors.accentPrimary.opacity(0.22)))
                            .overlay(Capsule(style: .continuous).stroke(AIscendTheme.Colors.accentGlow.opacity(0.45), lineWidth: 1))
                    }
                    .buttonStyle(PressableScaleButtonStyle())
                    .accessibilityIdentifier("cendi-checkin-answer-\(answer.id)")
                }
            }
        }
    }

    private func answeredContent(question: CendiCheckInQuestion, answer: CendiCheckInAnswer, record: CendiCheckInRecord) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                CendiView(
                    mood: record.tweakDone ? .proud : answer.mood,
                    size: 34,
                    showsHalo: false,
                    event: cendiEvent,
                    isInteractive: false
                )
                Text(record.tweakDone ? "Done. That’s you looking after yourself." : answer.reply)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                Spacer(minLength: 0)
            }

            Button {
                let done = !record.tweakDone
                if done { AIscendHaptics.success() } else { AIscendHaptics.selection() }
                store.setTweakDone(done)
                // Only a confirmed tick earns a reaction; unticking just settles the face back.
                if done, store.todayRecord()?.tweakDone == true {
                    cendiEvent = CendiEvent(.smallSuccess)
                }
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: answer.tweak.symbol)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(AIscendTheme.Colors.accentPrimary.opacity(0.2)))

                    VStack(alignment: .leading, spacing: 3) {
                        Text("TODAY’S TWEAK")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .tracking(1.1)
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                        Text(answer.tweak.title)
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .strikethrough(record.tweakDone, color: AIscendTheme.Colors.textMuted)
                        Text(answer.tweak.detail)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)

                    Image(systemName: record.tweakDone ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(record.tweakDone ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.textMuted)
                        .contentTransition(.symbolEffect(.replace))
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.05)))
            }
            .buttonStyle(PressableScaleButtonStyle())
            .accessibilityLabel("Today’s tweak: \(answer.tweak.title). \(answer.tweak.detail)")
            .accessibilityValue(record.tweakDone ? "Done" : "Not done")
            .accessibilityHint(record.tweakDone ? "Marks it as not done" : "Marks it as done")
            .accessibilityIdentifier("cendi-checkin-tweak")

            if !record.tweakDone {
                Button("Change my answer") {
                    AIscendHaptics.lightTap()
                    store.clearToday()
                }
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .buttonStyle(.plain)
            }
        }
    }

    private func eyebrow(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .heavy, design: .rounded))
            .tracking(1.3)
            .foregroundStyle(AIscendTheme.Colors.accentGlow)
    }
}
