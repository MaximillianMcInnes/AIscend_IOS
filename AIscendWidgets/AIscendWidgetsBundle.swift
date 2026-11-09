//
//  AIscendWidgetsBundle.swift
//  AIscendWidgets
//

import WidgetKit
import SwiftUI

@main
struct AIscendWidgetsBundle: WidgetBundle {
    var body: some Widget {
        // Free
        RoutineProgressWidget()
        HydrationWidget()
        StreakCheckInWidget()
        CendiWidget()
        // Premium
        CendiDayWidget()
        ScanProgressWidget()
        ScanTrendWidget()
        StepsStreakWidget()
        HealthStatWidget()
        DailyStackWidget()
        ConsistencyGridWidget()
        // Live Activities
        ScanLiveActivityWidget()
        SkinLabsLiveActivityWidget()
        MogBattleLiveActivityWidget()
    }
}
