import SwiftUI

/// A holographic face-mask wireframe for loaders: a curved mesh that sways in 3D while a
/// scan beam sweeps down it, lighting the lines it has passed and the landmark nodes it hits.
/// Purely decorative (a generic face, not the user's): never present it as a measurement.
struct FaceMaskHologram: View {
    var scanned: Color = AIscendTheme.Colors.accentMint
    var idle: Color = AIscendTheme.Colors.accentGlow
    /// One full beam sweep, in seconds.
    var sweep: Double = 2.6

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let t = reduceMotion ? 0.6 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                draw(in: &context, size: size, time: t)
            }
        }
        .aspectRatio(0.82, contentMode: .fit)
        .accessibilityHidden(true)
    }

    // MARK: Drawing

    private func draw(in context: inout GraphicsContext, size: CGSize, time t: Double) {
        let yaw = reduceMotion ? 0.22 : sin(t * 0.55) * 0.42
        let phase = (t / sweep).truncatingRemainder(dividingBy: 1)
        let beamV = -1.15 + 2.3 * phase
        let projector = Projector(size: size, yaw: yaw, bob: reduceMotion ? 0 : sin(t * 1.1) * 0.012)

        var done = Path(), pending = Path(), hot = Path(), back = Path()
        func add(_ a: FacePoint, _ b: FacePoint) {
            let pa = projector.project(a), pb = projector.project(b)
            let midV = (a.v + b.v) / 2
            if pa.depth < -0.05 && pb.depth < -0.05 {
                back.move(to: pa.point); back.addLine(to: pb.point)
            } else if abs(midV - beamV) < 0.07 {
                hot.move(to: pa.point); hot.addLine(to: pb.point)
            } else if midV < beamV {
                done.move(to: pa.point); done.addLine(to: pb.point)
            } else {
                pending.move(to: pa.point); pending.addLine(to: pb.point)
            }
        }

        for (a, b) in FaceMaskGeometry.edges { add(a, b) }
        var features = Path()
        for (a, b) in FaceMaskGeometry.features {
            features.move(to: projector.project(a).point); features.addLine(to: projector.project(b).point)
        }

        context.blendMode = .plusLighter
        context.stroke(back, with: .color(idle.opacity(0.05)), lineWidth: 0.5)
        context.stroke(pending, with: .color(idle.opacity(0.2)), lineWidth: 0.6)
        // A wide faint pass under the thin one reads as glow without a blur filter.
        context.stroke(done, with: .color(scanned.opacity(0.12)), lineWidth: 2.5)
        context.stroke(done, with: .color(scanned.opacity(0.5)), lineWidth: 0.7)
        // Eyes, brows, nose and lips sit on top so the mesh reads as a face.
        context.stroke(features, with: .color(.white.opacity(0.18)), lineWidth: 3)
        context.stroke(features, with: .color(.white.opacity(0.65)), lineWidth: 1.1)
        context.stroke(hot, with: .color(.white.opacity(0.25)), lineWidth: 4)
        context.stroke(hot, with: .color(.white.opacity(0.95)), lineWidth: 1.2)

        // Landmark nodes: a ring pops when the beam reaches them, then they stay lit.
        for node in FaceMaskGeometry.nodes {
            let p = projector.project(node)
            guard p.depth > -0.05 else { continue }
            let lit = node.v < beamV
            let near = max(0, 1 - abs(node.v - beamV) / 0.12)
            let r = 2.2 + near * 2.4
            let dot = CGRect(x: p.point.x - r, y: p.point.y - r, width: r * 2, height: r * 2)
            context.fill(Path(ellipseIn: dot), with: .color((lit ? scanned : idle).opacity(lit ? 0.95 : 0.4)))
            if near > 0 {
                let ring = dot.insetBy(dx: -5 * near, dy: -5 * near)
                context.stroke(Path(ellipseIn: ring), with: .color(.white.opacity(0.6 * near)), lineWidth: 0.8)
            }
        }

        // The beam itself, clipped to the face width at that height.
        if beamV > -1, beamV < 1 {
            let halfWidth = FaceMaskGeometry.halfWidth(atV: beamV)
            let left = projector.project(FacePoint(u: -halfWidth, v: beamV)).point
            let right = projector.project(FacePoint(u: halfWidth, v: beamV)).point
            var beam = Path()
            beam.move(to: CGPoint(x: left.x - 14, y: left.y))
            beam.addLine(to: CGPoint(x: right.x + 14, y: right.y))
            let shading = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [.clear, scanned.opacity(0.9), .white, scanned.opacity(0.9), .clear]),
                startPoint: CGPoint(x: left.x - 14, y: left.y), endPoint: CGPoint(x: right.x + 14, y: right.y)
            )
            context.stroke(beam, with: .color(scanned.opacity(0.18)), lineWidth: 10)
            context.stroke(beam, with: shading, lineWidth: 1.6)
        }
    }
}

/// A point on the mask in face space: u across (-1 left … 1 right), v down (-1 brow-top … 1 chin).
struct FacePoint {
    var u: Double
    var v: Double

    /// How far the surface comes toward the viewer: a rounded shell plus a nose ridge.
    var depth: Double {
        let shell = (max(0, 1 - u * u - 0.55 * v * v)).squareRoot() * 0.85
        let nose = v > -0.35 && v < 0.32 ? 0.32 * exp(-(u * u) / 0.012 - pow(v - 0.08, 2) / 0.09) : 0
        let brow = 0.06 * exp(-pow(v + 0.3, 2) / 0.01) * max(0, 1 - abs(u) / 0.7)
        return shell + nose + brow
    }
}

private struct Projector {
    let size: CGSize
    let yaw: Double
    let bob: Double

    func project(_ p: FacePoint) -> (point: CGPoint, depth: Double) {
        let z = p.depth
        let x = p.u * cos(yaw) + z * sin(yaw)
        let zRot = -p.u * sin(yaw) + z * cos(yaw)
        let perspective = 1 / (1 - zRot * 0.12)
        let scaleX = size.width * 0.42, scaleY = size.height * 0.45
        return (CGPoint(x: size.width / 2 + x * scaleX * perspective,
                        y: size.height * (0.5 + bob) + p.v * scaleY * perspective), zRot)
    }
}

enum FaceMaskGeometry {
    /// Face outline: narrower toward the chin and a little at the temples.
    static func halfWidth(atV v: Double) -> Double {
        let oval = (max(0, 1 - v * v)).squareRoot()
        let chinTaper = v > 0 ? 1 - 0.38 * v * v : 1 - 0.12 * v * v
        return oval * chinTaper
    }

    static let edges: [(FacePoint, FacePoint)] = {
        var result: [(FacePoint, FacePoint)] = []
        // Rows across the face and columns down it, so the mesh curves with the shell.
        let rows = stride(from: -0.9, through: 0.95, by: 0.185).map { $0 }
        let columns = 9
        var grid: [[FacePoint]] = []
        for v in rows {
            let w = halfWidth(atV: v)
            grid.append((0...columns).map { c in
                FacePoint(u: -w + 2 * w * Double(c) / Double(columns), v: v)
            })
        }
        for (r, row) in grid.enumerated() {
            for c in 0..<columns {
                result.append((row[c], row[c + 1]))
                if r + 1 < grid.count {
                    result.append((row[c], grid[r + 1][c]))
                    // Alternating diagonals give the triangulated "mask" look.
                    result.append(c.isMultiple(of: 2) == r.isMultiple(of: 2)
                                  ? (row[c], grid[r + 1][c + 1])
                                  : (row[c + 1], grid[r + 1][c]))
                }
            }
            if r + 1 < grid.count { result.append((row[columns], grid[r + 1][columns])) }
        }
        return result
    }()

    /// Features traced over the mesh: eyes, brows, nose and lips.
    static let features: [(FacePoint, FacePoint)] = {
        var result: [(FacePoint, FacePoint)] = []
        result += loop(center: FacePoint(u: -0.38, v: -0.12), rx: 0.19, ry: 0.075)
        result += loop(center: FacePoint(u: 0.38, v: -0.12), rx: 0.19, ry: 0.075)
        result += arc(from: -0.62, to: -0.16, v: -0.32, lift: 0.06)
        result += arc(from: 0.16, to: 0.62, v: -0.32, lift: 0.06)
        result += polyline([FacePoint(u: -0.05, v: -0.18), FacePoint(u: -0.07, v: 0.12),
                            FacePoint(u: -0.16, v: 0.24), FacePoint(u: 0, v: 0.28),
                            FacePoint(u: 0.16, v: 0.24), FacePoint(u: 0.07, v: 0.12),
                            FacePoint(u: 0.05, v: -0.18)])
        result += loop(center: FacePoint(u: 0, v: 0.5), rx: 0.27, ry: 0.07)
        result += polyline([FacePoint(u: -0.27, v: 0.5), FacePoint(u: 0.27, v: 0.5)])
        return result
    }()

    static let nodes: [FacePoint] = [
        FacePoint(u: 0, v: -0.62), // forehead
        FacePoint(u: -0.57, v: -0.12), FacePoint(u: -0.19, v: -0.12), // left eye corners
        FacePoint(u: 0.19, v: -0.12), FacePoint(u: 0.57, v: -0.12), // right eye corners
        FacePoint(u: -0.74, v: 0.08), FacePoint(u: 0.74, v: 0.08), // cheekbones
        FacePoint(u: 0, v: 0.26), // nose tip
        FacePoint(u: -0.27, v: 0.5), FacePoint(u: 0.27, v: 0.5), // mouth corners
        FacePoint(u: -0.55, v: 0.66), FacePoint(u: 0.55, v: 0.66), // jaw angles
        FacePoint(u: 0, v: 0.95) // chin
    ]

    private static func loop(center: FacePoint, rx: Double, ry: Double, steps: Int = 14) -> [(FacePoint, FacePoint)] {
        let points = (0...steps).map { i -> FacePoint in
            let a = Double(i) / Double(steps) * 2 * .pi
            return FacePoint(u: center.u + rx * cos(a), v: center.v + ry * sin(a))
        }
        return zip(points, points.dropFirst()).map { ($0, $1) }
    }

    private static func arc(from u0: Double, to u1: Double, v: Double, lift: Double, steps: Int = 6) -> [(FacePoint, FacePoint)] {
        let points = (0...steps).map { i -> FacePoint in
            let f = Double(i) / Double(steps)
            return FacePoint(u: u0 + (u1 - u0) * f, v: v - lift * sin(f * .pi))
        }
        return zip(points, points.dropFirst()).map { ($0, $1) }
    }

    private static func polyline(_ points: [FacePoint]) -> [(FacePoint, FacePoint)] {
        zip(points, points.dropFirst()).map { ($0, $1) }
    }
}
