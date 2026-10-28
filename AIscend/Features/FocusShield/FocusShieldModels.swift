//
//  FocusShieldModels.swift
//  AIscend
//

import Foundation

struct FocusShieldConfig: Identifiable, Equatable {
    let id: String
    let taskTitle: String
    let durationMinutes: Int
    let restSeconds: Int
    let accent: RoutineAccent
    let routineTaskID: String?

    init(
        id: String = UUID().uuidString,
        taskTitle: String,
        durationMinutes: Int,
        restSeconds: Int = 0,
        accent: RoutineAccent = .sky,
        routineTaskID: String? = nil
    ) {
        self.id = id
        self.taskTitle = taskTitle
        self.durationMinutes = durationMinutes
        self.restSeconds = restSeconds
        self.accent = accent
        self.routineTaskID = routineTaskID
    }
}
