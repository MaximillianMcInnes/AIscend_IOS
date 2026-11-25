//
//  ReportPDFExport.swift
//  AIscend
//

import SwiftUI

/// One-page PDF of an unlocked scan report, so a report can be kept outside the app after cancelling.
/// shortcut: scores and date only; add the findings and the plan when those have a printable view.
enum ReportPDFExport {
    static func rows(for scores: ScanScoreSummary) -> [(label: String, score: Int)] {
        [
            ("Overall", scores.overall),
            ("Potential", scores.potential),
            ("Eyes", scores.eyes),
            ("Jaw", scores.jaw),
            ("Side profile", scores.sideProfile),
            ("Skin", scores.skin)
        ].compactMap { label, value in
            guard let value, value.isFinite else { return nil }
            return (label, Int(min(max(value, 0), 100).rounded()))
        }
    }

    @MainActor
    static func makePDF(for result: PersistedScanRecord) -> URL? {
        let page = ReportPDFPage(
            date: (result.savedAt ?? .now).formatted(date: .long, time: .omitted),
            rows: rows(for: result.payload.result.scores)
        )
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("AIscend-report.pdf")
        var wrote = false
        ImageRenderer(content: page).render { size, draw in
            var box = CGRect(origin: .zero, size: size)
            guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
            context.beginPDFPage(nil)
            draw(context)
            context.endPDFPage()
            context.closePDF()
            wrote = true
        }
        return wrote ? url : nil
    }
}

private struct ReportPDFPage: View {
    let date: String
    let rows: [(label: String, score: Int)]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("AIscend report").font(.system(size: 28, weight: .bold))
            Text(date).font(.system(size: 14)).foregroundStyle(.secondary)
            Divider()
            ForEach(rows, id: \.label) { row in
                HStack {
                    Text(row.label).font(.system(size: 17, weight: .semibold))
                    Spacer()
                    Text("\(row.score)").font(.system(size: 17, weight: .bold)).monospacedDigit()
                }
            }
            Spacer(minLength: 0)
            Text("Scores are estimates from your photos, not a medical assessment.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .padding(48)
        .frame(width: 612, height: 792, alignment: .topLeading)
        .background(Color.white)
        .foregroundStyle(Color.black)
    }
}
