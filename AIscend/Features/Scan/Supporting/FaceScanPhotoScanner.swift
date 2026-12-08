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
    /// Left/right feature pairs (brows, eyes, nose wings, mouth corners), top to bottom,
    /// for the symmetry mask's measuring lines.
    var pairs: [(left: CGPoint, right: CGPoint)] = []

    static func == (lhs: FaceScanLandmarks, rhs: FaceScanLandmarks) -> Bool {
        lhs.points == rhs.points
    }

    /// Short lines between neighbouring landmark dots, so the face reads as a mesh.
    var mesh: [(CGPoint, CGPoint)] = []

    /// Runs off the main thread on a downscaled, upright copy of the photo.
    static func detect(in image: UIImage) async -> FaceScanLandmarks? {
        await Task.detached(priority: .userInitiated) { () -> FaceScanLandmarks? in
            #if targetEnvironment(simulator)
            // shortcut: Vision's face models fail in the simulator, so it draws a template face
            // in a centred box; devices use the real landmarks below.
            return build(box: CGRect(x: 0.2, y: 0.28, width: 0.6, height: 0.45)) {
                VisionFacePresentationProcessor.simulatorLandmarkTemplate[$0] ?? []
            }
            #else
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

            let regions: [FaceLandmarkKind: VNFaceLandmarkRegion2D?] = [
                .faceContour: landmarks.faceContour, .leftEyebrow: landmarks.leftEyebrow,
                .rightEyebrow: landmarks.rightEyebrow, .leftEye: landmarks.leftEye,
                .rightEye: landmarks.rightEye, .nose: landmarks.nose, .noseCrest: landmarks.noseCrest,
                .outerLips: landmarks.outerLips, .medianLine: landmarks.medianLine
            ]
            return build(box: face.boundingBox) { kind in
                guard let region = regions[kind] ?? nil else { return [] }
                return (0..<region.pointCount).map { region.normalizedPoints[$0] }
            }
            #endif
        }.value
    }

    /// `points(kind)` are Vision-style, normalized to the face `box` (origin bottom-left);
    /// the result is in normalized image space with the origin top-left.
    private static func build(box: CGRect, points: (FaceLandmarkKind) -> [CGPoint]) -> FaceScanLandmarks? {
        func normalized(_ kind: FaceLandmarkKind) -> [CGPoint] {
            points(kind).map { CGPoint(x: box.minX + $0.x * box.width, y: 1 - (box.minY + $0.y * box.height)) }
        }

        let kinds: [FaceLandmarkKind] = [.faceContour, .leftEyebrow, .rightEyebrow, .leftEye, .rightEye, .nose, .noseCrest, .outerLips]
        let contours = kinds.map(normalized).filter { $0.count > 1 }
        guard !contours.isEmpty else { return nil }

        // A sparse set of dots reads better than all ~76 Vision points.
        let all = contours.flatMap { $0 }
        let stride = max(1, all.count / 34)
        let dots = Swift.stride(from: 0, to: all.count, by: stride).map { all[$0] }

        // Each dot joins its two nearest neighbours; computed once here, never per frame.
        var edges = Set<[Int]>()
        for (index, dot) in dots.enumerated() {
            let nearest = dots.indices
                .filter { $0 != index }
                .sorted { hypot(dots[$0].x - dot.x, dots[$0].y - dot.y) < hypot(dots[$1].x - dot.x, dots[$1].y - dot.y) }
                .prefix(2)
            for other in nearest { edges.insert([min(index, other), max(index, other)]) }
        }
        let mesh = edges.sorted { ($0[0], $0[1]) < ($1[0], $1[1]) }.map { (dots[$0[0]], dots[$0[1]]) }

        let median = normalized(.medianLine)
        let midX = median.isEmpty ? box.midX : median.map(\.x).reduce(0, +) / CGFloat(median.count)
        let midline = (
            top: CGPoint(x: midX, y: 1 - box.maxY - box.height * 0.08),
            bottom: CGPoint(x: midX, y: 1 - box.minY + box.height * 0.04)
        )
        func centroid(_ points: [CGPoint]) -> CGPoint? {
            guard !points.isEmpty else { return nil }
            return CGPoint(x: points.map(\.x).reduce(0, +) / CGFloat(points.count), y: points.map(\.y).reduce(0, +) / CGFloat(points.count))
        }
        func extremes(_ points: [CGPoint]) -> (left: CGPoint, right: CGPoint)? {
            guard let l = points.min(by: { $0.x < $1.x }), let r = points.max(by: { $0.x < $1.x }) else { return nil }
            return (l, r)
        }
        var pairs: [(left: CGPoint, right: CGPoint)] = []
        for (a, b) in [(FaceLandmarkKind.leftEyebrow, FaceLandmarkKind.rightEyebrow), (.leftEye, .rightEye)] {
            if let l = centroid(normalized(a)), let r = centroid(normalized(b)) { pairs.append((l, r)) }
        }
        if let nose = extremes(normalized(.nose)) { pairs.append(nose) }
        if let lips = extremes(normalized(.outerLips)) { pairs.append(lips) }
        pairs = pairs.map { $0.left.x <= $0.right.x ? $0 : ($0.right, $0.left) }
        return FaceScanLandmarks(contours: contours, points: dots, midline: midline, pairs: pairs, mesh: mesh)
    }
}

struct FaceScanPhotoScanner: View {
    let image: UIImage?
    /// 0...1, how far the mapping has got. Drives which landmarks are lit.
    let progress: CGFloat
    var cornerRadius: CGFloat = 30
    /// Symmetry loader: the left half mirrored over the right along the real midline,
    /// split tints, and left/right measuring lines.
    var showsSymmetryMirror = false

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
                            // Rectangle().fill keeps this a View: on the iOS 27.2 SDK
                            // `.opacity` on a bare gradient is ambiguous (View vs ShapeStyle).
                            Rectangle().fill(LinearGradient(
                                colors: [Color(hex: "100822").opacity(0.15), Color(hex: "100822").opacity(0.55)],
                                startPoint: .top,
                                endPoint: .bottom
                            ))
                            .opacity(1 - Double(progress) * 0.5)
                        )
                } else {
                    AIscendTheme.Colors.tertiaryBackground
                }

                if showsSymmetryMirror, let landmarks, let image, let midline = landmarks.midline {
                    mirrorLayer(image, landmarks: landmarks, midline: midline, viewSize: size)
                }

                if let landmarks, let image {
                    landmarkLayer(landmarks, imageSize: image.size, viewSize: size)
                } else if image == nil || detectionFinished {
                    // No landmarks to draw: a mask map scans instead, so the loader still reads as a face map.
                    FaceMaskHologram()
                        .frame(width: size.width * 0.78)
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
            // The neighbour mesh spreads across the face as one path, behind the contours.
            Path { path in
                for (a, b) in landmarks.mesh {
                    path.move(to: project(a, imageSize: imageSize, viewSize: viewSize))
                    path.addLine(to: project(b, imageSize: imageSize, viewSize: viewSize))
                }
            }
            .trim(from: 0, to: min(1, max(0, (progress - 0.2) / 0.6)))
            .stroke(glow.opacity(0.45), style: StrokeStyle(lineWidth: 0.7, lineCap: .round))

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

    /// Folds the face along its midline: a mirrored ghost of the left half sweeps over the
    /// right, the halves take mint/violet tints, then feature pairs get measured across.
    private func mirrorLayer(_ image: UIImage, landmarks: FaceScanLandmarks, midline: (top: CGPoint, bottom: CGPoint), viewSize: CGSize) -> some View {
        let midX = project(midline.top, imageSize: image.size, viewSize: viewSize).x
        let fold = min(1, max(0, (progress - 0.3) / 0.3))
        let measure = min(1, max(0, (progress - 0.55) / 0.4))
        let violet = AIscendTheme.Colors.accentPrimary
        return ZStack {
            // Split tints, each fading out toward the midline.
            HStack(spacing: 0) {
                LinearGradient(colors: [mint.opacity(0.28), mint.opacity(0.04)], startPoint: .leading, endPoint: .trailing)
                    .frame(width: max(midX, 0))
                LinearGradient(colors: [violet.opacity(0.04), violet.opacity(0.32)], startPoint: .leading, endPoint: .trailing)
            }
            .blendMode(.screen)
            .opacity(fold)

            // The mirrored left half, revealed outward from the midline as it folds over.
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: viewSize.width, height: viewSize.height)
                .scaleEffect(x: -1, y: 1, anchor: UnitPoint(x: viewSize.width > 0 ? midX / viewSize.width : 0.5, y: 0.5))
                .clipped()
                .colorMultiply(mint)
                .opacity(0.42)
                .blendMode(.screen)
                .mask(
                    HStack(spacing: 0) {
                        Color.clear.frame(width: max(midX, 0))
                        Rectangle()
                            .frame(width: max(viewSize.width - midX, 0) * fold)
                        Spacer(minLength: 0)
                    }
                )

            // Measuring lines across each feature pair, top to bottom.
            ForEach(Array(landmarks.pairs.enumerated()), id: \.offset) { index, pair in
                let start = CGFloat(index) / CGFloat(max(landmarks.pairs.count, 1))
                let local = min(1, max(0, (measure - start * 0.7) / 0.3))
                let l = project(pair.left, imageSize: image.size, viewSize: viewSize)
                let r = project(pair.right, imageSize: image.size, viewSize: viewSize)
                let y = (l.y + r.y) / 2
                ZStack {
                    Path { path in
                        path.move(to: CGPoint(x: midX, y: y))
                        path.addLine(to: CGPoint(x: l.x, y: y))
                        path.move(to: CGPoint(x: midX, y: y))
                        path.addLine(to: CGPoint(x: r.x, y: y))
                    }
                    .trim(from: 0, to: local)
                    .stroke(Color.white.opacity(0.85), style: StrokeStyle(lineWidth: 1, lineCap: .round))
                    .shadow(color: glow, radius: 4)
                    ForEach([l.x, r.x], id: \.self) { x in
                        Capsule()
                            .fill(x < midX ? mint : glow)
                            .frame(width: 2, height: 10)
                            .position(x: x, y: y)
                            .opacity(local >= 1 ? 1 : 0)
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: local >= 1)
            }
        }
        .frame(width: viewSize.width, height: viewSize.height)
        .allowsHitTesting(false)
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
