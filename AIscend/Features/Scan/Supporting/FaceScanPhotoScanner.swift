//
//  FaceScanPhotoScanner.swift
//  AIscend
//
//  The loader visual for face analysis: the user's own photo with a scan beam,
//  their real Vision landmarks lighting up as progress moves, and a symmetry
//  axis once the face is mapped. Falls back to the mascot when there is no photo
//  or no face is found. Purely visual; scores come only from the API.
//

import SwiftUI
import UIKit
import Vision

/// Landmark groups in normalized image space (0...1, origin top-left).
struct FaceScanLandmarks: Equatable, Sendable {
    var contours: [[CGPoint]]
    var points: [CGPoint]
    var midline: (top: CGPoint, bottom: CGPoint)?

    static func == (lhs: FaceScanLandmarks, rhs: FaceScanLandmarks) -> Bool {
        lhs.points == rhs.points
    }

    /// Runs off the main thread on a downscaled, upright copy of the photo.
    static func detect(in image: UIImage) async -> FaceScanLandmarks? {
        await Task.detached(priority: .userInitiated) { () -> FaceScanLandmarks? in
            let maxSide: CGFloat = 720
            let scale = min(1, maxSide / max(image.size.width, image.size.height))
            let target = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let upright = UIGraphicsImageRenderer(size: target, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: target))
            }
            guard let cgImage = upright.cgImage else { return nil }

            let request = VNDetectFaceLandmarksRequest()
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up)
            do {
                try handler.perform([request])
            } catch {
                return nil
            }
            guard let face = (request.results ?? []).max(by: { $0.boundingBox.width < $1.boundingBox.width }),
                  let landmarks = face.landmarks else { return nil }

            let size = CGSize(width: cgImage.width, height: cgImage.height)
            func normalized(_ region: VNFaceLandmarkRegion2D?) -> [CGPoint] {
                guard let region else { return [] }
                return region.pointsInImage(imageSize: size).map {
                    CGPoint(x: $0.x / size.width, y: 1 - $0.y / size.height)
                }
            }

            let regions: [VNFaceLandmarkRegion2D?] = [
                landmarks.faceContour, landmarks.leftEyebrow, landmarks.rightEyebrow,
                landmarks.leftEye, landmarks.rightEye, landmarks.nose, landmarks.noseCrest,
                landmarks.outerLips
            ]
            let contours = regions.map(normalized).filter { $0.count > 1 }
            guard !contours.isEmpty else { return nil }

            // A sparse set of dots reads better than all ~76 Vision points.
            let all = contours.flatMap { $0 }
            let stride = max(1, all.count / 34)
            let dots = Swift.stride(from: 0, to: all.count, by: stride).map { all[$0] }

            let median = normalized(landmarks.medianLine)
            let box = face.boundingBox
            let midX = median.isEmpty ? box.midX : median.map(\.x).reduce(0, +) / CGFloat(median.count)
            let midline = (
                top: CGPoint(x: midX, y: 1 - box.maxY - box.height * 0.08),
                bottom: CGPoint(x: midX, y: 1 - box.minY + box.height * 0.04)
            )
            return FaceScanLandmarks(contours: contours, points: dots, midline: midline)
        }.value
    }
}

struct FaceScanPhotoScanner: View {
    let image: UIImage?
    /// 0...1, how far the mapping has got. Drives which landmarks are lit.
    let progress: CGFloat
    var cornerRadius: CGFloat = 30

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landmarks: FaceScanLandmarks?
    @State private var detectionFinished = false

    private var mint: Color { AIscendTheme.Colors.accentMint }
    private var glow: Color { AIscendTheme.Colors.accentGlow }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: size.width, height: size.height)
                        .clipped()
                        .saturation(0.85)
                        .overlay(
                            // Dims the photo; the dim lifts as the mapping progresses.
                            LinearGradient(
                                colors: [Color(hex: "100822").opacity(0.15), Color(hex: "100822").opacity(0.55)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .opacity(1 - Double(progress) * 0.5)
                        )
                } else {
                    AIscendTheme.Colors.tertiaryBackground
                }

                if let landmarks, let image {
                    landmarkLayer(landmarks, imageSize: image.size, viewSize: size)
                } else if image == nil || detectionFinished {
                    CendiView(mood: .scanning, size: min(size.width, size.height) * 0.56, isInteractive: false)
                }

                beam(size: size)
                hudCorners
                    .padding(14)
            }
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        LinearGradient(colors: [glow.opacity(0.7), mint.opacity(0.35), Color.white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1.2
                    )
            )
            .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.35), radius: 26, y: 12)
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .task(id: image.map { ObjectIdentifier($0) }) {
            guard let image else { return }
            landmarks = await FaceScanLandmarks.detect(in: image)
            detectionFinished = true
        }
        .accessibilityHidden(true)
    }

    /// Converts a normalized image point into the scaledToFill view space.
    private func project(_ point: CGPoint, imageSize: CGSize, viewSize: CGSize) -> CGPoint {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let scale = max(viewSize.width / imageSize.width, viewSize.height / imageSize.height)
        let drawn = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let origin = CGPoint(x: (viewSize.width - drawn.width) / 2, y: (viewSize.height - drawn.height) / 2)
        return CGPoint(x: origin.x + point.x * drawn.width, y: origin.y + point.y * drawn.height)
    }

    private func landmarkLayer(_ landmarks: FaceScanLandmarks, imageSize: CGSize, viewSize: CGSize) -> some View {
        let contourProgress = min(1, max(0, (progress - 0.15) / 0.55))
        let dotCount = landmarks.points.count

        return ZStack {
            // Mesh lines trace in after the first dots land.
            ForEach(Array(landmarks.contours.enumerated()), id: \.offset) { _, contour in
                Path { path in
                    let projected = contour.map { project($0, imageSize: imageSize, viewSize: viewSize) }
                    guard let first = projected.first else { return }
                    path.move(to: first)
                    projected.dropFirst().forEach { path.addLine(to: $0) }
                }
                .trim(from: 0, to: contourProgress)
                .stroke(mint.opacity(0.75), style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round))
                .shadow(color: mint.opacity(0.6), radius: 4)
            }

            ForEach(Array(landmarks.points.enumerated()), id: \.offset) { index, point in
                let threshold = CGFloat(index) / CGFloat(max(dotCount, 1)) * 0.6
                let lit = progress >= threshold
                Circle()
                    .fill(index % 5 == 0 ? glow : mint)
                    .frame(width: lit ? 5 : 3, height: lit ? 5 : 3)
                    .shadow(color: mint.opacity(lit ? 0.9 : 0), radius: 4)
                    .position(project(point, imageSize: imageSize, viewSize: viewSize))
                    .opacity(lit ? 1 : 0)
                    .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.6), value: lit)
            }

            if let midline = landmarks.midline, progress > 0.55 {
                Path { path in
                    path.move(to: project(midline.top, imageSize: imageSize, viewSize: viewSize))
                    path.addLine(to: project(midline.bottom, imageSize: imageSize, viewSize: viewSize))
                }
                .stroke(glow, style: StrokeStyle(lineWidth: 1.3, dash: [5, 5]))
                .shadow(color: glow, radius: 6)
                .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: progress > 0.55)
    }

    @ViewBuilder
    private func beam(size: CGSize) -> some View {
        if reduceMotion {
            EmptyView()
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                // Ease the beam down and back up the face.
                let phase = (sin(t * 1.5) + 1) / 2
                let y = size.height * (0.08 + 0.84 * phase)
                ZStack {
                    LinearGradient(colors: [mint.opacity(0), mint.opacity(0.22)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 70)
                        .offset(y: -35)
                    Rectangle()
                        .fill(LinearGradient(colors: [.clear, mint, Color.white, mint, .clear], startPoint: .leading, endPoint: .trailing))
                        .frame(height: 2)
                        .shadow(color: mint, radius: 8)
                }
                .frame(width: size.width)
                .position(x: size.width / 2, y: y)
            }
            .blendMode(.screen)
        }
    }

    private var hudCorners: some View {
        GeometryReader { geo in
            let len: CGFloat = 22
            Path { p in
                let w = geo.size.width, h = geo.size.height
                p.move(to: CGPoint(x: 0, y: len)); p.addLine(to: .zero); p.addLine(to: CGPoint(x: len, y: 0))
                p.move(to: CGPoint(x: w - len, y: 0)); p.addLine(to: CGPoint(x: w, y: 0)); p.addLine(to: CGPoint(x: w, y: len))
                p.move(to: CGPoint(x: w, y: h - len)); p.addLine(to: CGPoint(x: w, y: h)); p.addLine(to: CGPoint(x: w - len, y: h))
                p.move(to: CGPoint(x: len, y: h)); p.addLine(to: CGPoint(x: 0, y: h)); p.addLine(to: CGPoint(x: 0, y: h - len))
            }
            .stroke(Color.white.opacity(0.7), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }
    }
}

/// A checklist of loader stages: done ones tick, the active one pulses.
struct FaceScanStageList: View {
    let titles: [String]
    let activeIndex: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
                HStack(spacing: 12) {
                    ZStack {
                        if index < activeIndex {
                            Circle().fill(AIscendTheme.Colors.accentMint)
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .black))
                                .foregroundStyle(Color(hex: "100822"))
                        } else if index == activeIndex {
                            Circle()
                                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.35), lineWidth: 2)
                            Circle()
                                .trim(from: 0, to: 0.3)
                                .stroke(AIscendTheme.Colors.accentGlow, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                                .rotationEffect(.degrees(pulse ? 360 : 0))
                        } else {
                            Circle().stroke(Color.white.opacity(0.16), lineWidth: 1.5)
                        }
                    }
                    .frame(width: 20, height: 20)

                    Text(title)
                        .font(.system(size: 15, weight: index == activeIndex ? .heavy : .semibold, design: .rounded))
                        .foregroundStyle(index <= activeIndex ? Color.white : Color.white.opacity(0.4))
                        .contentTransition(.opacity)
                }
                .animation(.easeInOut(duration: 0.3), value: activeIndex)
            }
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { pulse = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(titles.indices.contains(activeIndex) ? titles[activeIndex] : "Analysing")
    }
}
