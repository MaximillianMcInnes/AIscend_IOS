//
//  OverviewResultsPage.swift
//  AIscend
//

import SwiftUI

struct OverviewResultsPage: View {
    let viewModel: ScanResultsViewModel
    let pageIndex: Int
    let isPaid: Bool
    let onSave: () -> Void
    let onShare: () -> Void
    let onContinue: () -> Void
    let onUpgrade: () -> Void

    var body: some View {
        RatingsResultsPage(
            pageIndex: pageIndex,
            totalPages: viewModel.pageCount,
            title: viewModel.title(for: .overview),
            subtitle: "",
            result: viewModel.result,
            scoreCards: viewModel.scoreCards,
            showsOnlyOverallScore: false,
            continueTitle: "Continue to Placement",
            isPaid: isPaid,
            onUpgrade: onUpgrade,
            onSave: onSave,
            onShare: onShare,
            onContinue: onContinue
        )
    }
}
