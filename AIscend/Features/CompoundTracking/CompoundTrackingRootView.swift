//
//  CompoundTrackingRootView.swift
//  AIscend
//

import SwiftUI

/// Compatibility wrapper for the production protocol tracker.
struct CompoundTrackingRootView: View {
    var body: some View {
        ProtocolTrackerRootView()
    }
}

#Preview {
    CompoundTrackingRootView()
}
