//
//  CendiOutfits.swift
//  AIscend
//
//  Costumes for the rigged Cendi (CendiRig). One character underneath: the
//  garment is painted onto the lower body sphere, headwear and glasses are
//  projected with the head (so they turn and tilt with it), and props ride in
//  the existing CendiArm mittens (CendiCharacter). Everything is vector, drawn
//  live, and sized from `size`, so outfits read at companion size too.
//
//  shortcut: hand-drawn vector costumes, not finished character art. A real
//  3D Cendi would need a rigged model with these as separate meshes.
//

import SwiftUI

enum CendiOutfit: String, CaseIterable, Identifiable {
    case none
    case water
    case nutrition
    case skin
    case sleep
    case chat
    case peptide
    case style
    case voice
    /// Fitness coach: sweatband, sport tank and a dumbbell. Pairs with Apple Health moments.
    case fitness
    /// Reviewer Cendi: a calm, attentive listener for in-app feedback and complaints.
    /// No prop or headwear, just a distinct garment and a slower, lower voice.
    case feedback
    /// Doctor Cendi: white coat over teal scrubs, a stethoscope and a clipboard. A costume
    /// for health check-ins; he never diagnoses and points to a real doctor when it matters.
    case doctor

    var id: String { rawValue }

    enum Glasses { case round, square }

    var glasses: Glasses? {
        switch self {
        case .skin: .round
        case .peptide: .square
        default: nil
        }
    }

    /// What each mitten holds.
    var leftProp: CendiProp? {
        switch self {
        case .nutrition: .bowl
        case .skin: .serum
        case .sleep: .pillow
        case .style: .swatchWarm
        default: nil
        }
    }

    var rightProp: CendiProp? {
        switch self {
        case .water: .bottle
        case .peptide, .doctor: .notebook
        case .style: .swatchCool
        case .voice: .mic
        case .fitness: .dumbbell
        default: nil
        }
    }

    fileprivate var garment: Color {
        switch self {
        case .none: .clear
        case .water: Color(hex: "35C7D9")
        case .nutrition: Color(hex: "93B88A")
        case .skin: Color(hex: "CDB6F7")
        case .sleep: Color(hex: "3B3FA6")
        case .chat: Color(hex: "1B1F4A")
        case .peptide: Color(hex: "221650")
        case .style: Color(hex: "7A4BE0")
        case .voice: Color(hex: "37343F")
        case .fitness: Color(hex: "FF5A6E")
        case .feedback: Color(hex: "C97B4A")
        case .doctor: Color(hex: "F4F6FB")
        }
    }

    fileprivate var trim: Color {
        switch self {
        case .water: .white
        case .nutrition: Color(hex: "F4ECD8")
        case .skin: .white
        case .sleep: Color(hex: "B9C1FF")
        case .chat: Color(hex: "E9C46A")
        case .peptide: Color(hex: "9C8CFF")
        case .style: Color(hex: "F2C766")
        case .voice: Color(hex: "8E8A9A")
        case .fitness: .white
        case .feedback: Color(hex: "FBF6EA")
        case .doctor: Color(hex: "2DD4BF")
        case .none: .clear
        }
    }
}

enum CendiProp {
    case bottle, bowl, pillow, notebook, swatchWarm, swatchCool, mic, dumbbell, serum

    /// Pillows sit behind the mitten and turn with the arm; the rest stay upright in the hand.
    var turnsWithArm: Bool { self == .pillow }
}

// MARK: - Painted on the body and head

extension CendiRigRenderer {
    static let frameInk = Color(hex: "2A1640")

    /// The garment covers the lower body below a neckline, and turns a little with the head.
    static func drawGarment(_ outfit: CendiOutfit, _ frame: CendiRigFrame, in context: inout GraphicsContext, center: CGPoint, radius r: CGFloat, size: CGFloat) {
        let p = frame.pose
        let head = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        let cx = center.x + r * CGFloat(sin(Double(p.headYaw) * 0.8)) * 0.5
        let vNeck: Bool = [.chat, .style, .peptide, .doctor].contains(outfit)
        let dip: CGFloat = vNeck ? 0.7 : (outfit == .voice ? 0.5 : 0.6)
        let neckL = CGPoint(x: cx - r * 0.36, y: center.y + r * 0.47)
        let neckR = CGPoint(x: cx + r * 0.36, y: center.y + r * 0.47)
        let bottom = CGPoint(x: cx, y: center.y + r * dip)

        var neckline = Path()
        neckline.move(to: CGPoint(x: center.x - r * 1.1, y: center.y + r * 0.36))
        neckline.addQuadCurve(to: neckL, control: CGPoint(x: center.x - r * 0.7, y: center.y + r * 0.4))
        if vNeck {
            neckline.addLine(to: bottom)
            neckline.addLine(to: neckR)
        } else {
            neckline.addQuadCurve(to: neckR, control: CGPoint(x: cx, y: bottom.y + r * 0.14))
        }
        neckline.addQuadCurve(to: CGPoint(x: center.x + r * 1.1, y: center.y + r * 0.36), control: CGPoint(x: center.x + r * 0.7, y: center.y + r * 0.4))

        var cloth = neckline
        cloth.addLine(to: CGPoint(x: center.x + r * 1.1, y: center.y + r * 1.1))
        cloth.addLine(to: CGPoint(x: center.x - r * 1.1, y: center.y + r * 1.1))
        cloth.closeSubpath()

        var layer = context
        layer.clip(to: head)
        if outfit == .nutrition {
            // An apron is a bib over the body, with straps up to the shoulders.
            drawApron(in: &layer, cx: cx, center: center, r: r, color: outfit.garment, trim: outfit.trim)
        } else {
            layer.fill(cloth, with: .color(outfit.garment))
            // Same key light as the body: lit upper left, falling off to the lower right.
            layer.fill(cloth, with: .linearGradient(
                Gradient(colors: [Color.white.opacity(0.16), .clear, Color.black.opacity(0.32)]),
                startPoint: CGPoint(x: center.x - r, y: center.y + r * 0.35),
                endPoint: CGPoint(x: center.x + r * 0.6, y: center.y + r)
            ))
            layer.stroke(neckline, with: .color(outfit.trim.opacity(0.9)), style: StrokeStyle(lineWidth: r * 0.05, lineCap: .round, lineJoin: .round))
            drawGarmentDetails(outfit, in: &layer, cx: cx, center: center, r: r, neckL: neckL, neckR: neckR, bottom: bottom)
        }

        // Neckwear sits over the edge of the body, so it is drawn unclipped.
        if outfit == .style { drawScarf(in: &context, cx: cx, center: center, r: r) }
        if outfit == .voice { drawNeckHeadphones(in: &context, cx: cx, center: center, r: r) }
    }

    private static func drawApron(in layer: inout GraphicsContext, cx: CGFloat, center: CGPoint, r: CGFloat, color: Color, trim: Color) {
        let bib = Path(roundedRect: CGRect(x: cx - r * 0.44, y: center.y + r * 0.5, width: r * 0.88, height: r * 0.7), cornerRadius: r * 0.1)
        for side in [-1.0, 1.0] as [CGFloat] {
            var strap = Path()
            strap.move(to: CGPoint(x: cx + side * r * 0.36, y: center.y + r * 0.54))
            strap.addQuadCurve(to: CGPoint(x: center.x + side * r * 1.0, y: center.y + r * 0.2), control: CGPoint(x: cx + side * r * 0.6, y: center.y + r * 0.32))
            layer.stroke(strap, with: .color(color), style: StrokeStyle(lineWidth: r * 0.09, lineCap: .round))
        }
        layer.fill(bib, with: .color(color))
        layer.fill(bib, with: .linearGradient(Gradient(colors: [Color.white.opacity(0.14), Color.black.opacity(0.25)]), startPoint: CGPoint(x: cx, y: center.y + r * 0.5), endPoint: CGPoint(x: cx, y: center.y + r)))
        layer.stroke(bib, with: .color(trim.opacity(0.85)), lineWidth: r * 0.035)
        // Pocket with a little embroidered carrot.
        let pocket = CGRect(x: cx - r * 0.2, y: center.y + r * 0.66, width: r * 0.4, height: r * 0.24)
        layer.fill(Path(roundedRect: pocket, cornerRadius: r * 0.05), with: .color(Color.black.opacity(0.14)))
        layer.stroke(Path(roundedRect: pocket, cornerRadius: r * 0.05), with: .color(trim.opacity(0.9)), style: StrokeStyle(lineWidth: r * 0.018, dash: [r * 0.035, r * 0.025]))
        var carrot = Path()
        carrot.move(to: CGPoint(x: pocket.midX - r * 0.06, y: pocket.minY + r * 0.07))
        carrot.addLine(to: CGPoint(x: pocket.midX + r * 0.06, y: pocket.minY + r * 0.07))
        carrot.addLine(to: CGPoint(x: pocket.midX + r * 0.01, y: pocket.maxY - r * 0.03))
        carrot.closeSubpath()
        layer.fill(carrot, with: .color(Color(hex: "F28C38")))
        var leaf = Path()
        leaf.move(to: CGPoint(x: pocket.midX, y: pocket.minY + r * 0.07))
        leaf.addLine(to: CGPoint(x: pocket.midX - r * 0.03, y: pocket.minY + r * 0.01))
        leaf.move(to: CGPoint(x: pocket.midX, y: pocket.minY + r * 0.07))
        leaf.addLine(to: CGPoint(x: pocket.midX + r * 0.035, y: pocket.minY + r * 0.015))
        layer.stroke(leaf, with: .color(Color(hex: "5DBB63")), style: StrokeStyle(lineWidth: r * 0.022, lineCap: .round))
    }

    private static func drawGarmentDetails(_ outfit: CendiOutfit, in layer: inout GraphicsContext, cx: CGFloat, center: CGPoint, r: CGFloat, neckL: CGPoint, neckR: CGPoint, bottom: CGPoint) {
        let trim = outfit.trim
        switch outfit {
        case .water:
            // Sporty side stripes running down from the neck.
            for side in [-1.0, 1.0] as [CGFloat] {
                var stripe = Path()
                stripe.move(to: CGPoint(x: cx + side * r * 0.5, y: center.y + r * 0.46))
                stripe.addQuadCurve(to: CGPoint(x: cx + side * r * 0.62, y: center.y + r * 1.0), control: CGPoint(x: cx + side * r * 0.62, y: center.y + r * 0.7))
                layer.stroke(stripe, with: .color(trim.opacity(0.85)), style: StrokeStyle(lineWidth: r * 0.045, lineCap: .round))
            }
        case .skin:
            // A soft wrap line across the tunic.
            var wrap = Path()
            wrap.move(to: neckL)
            wrap.addQuadCurve(to: CGPoint(x: cx + r * 0.45, y: center.y + r * 1.0), control: CGPoint(x: cx + r * 0.05, y: center.y + r * 0.7))
            layer.stroke(wrap, with: .color(Color.white.opacity(0.7)), style: StrokeStyle(lineWidth: r * 0.03, lineCap: .round))
        case .sleep:
            // Rounded pyjama collar with piping, a button placket and a crescent moon.
            for side in [-1.0, 1.0] as [CGFloat] {
                var flap = Path()
                let neck = side < 0 ? neckL : neckR
                flap.move(to: neck)
                flap.addQuadCurve(to: CGPoint(x: cx + side * r * 0.08, y: center.y + r * 0.66), control: CGPoint(x: cx + side * r * 0.46, y: center.y + r * 0.68))
                flap.addQuadCurve(to: neck, control: CGPoint(x: cx + side * r * 0.12, y: center.y + r * 0.5))
                layer.fill(flap, with: .color(Color(hex: "5157C4")))
                layer.stroke(flap, with: .color(trim), lineWidth: r * 0.025)
            }
            for index in 0..<2 {
                let y = center.y + r * (0.74 + 0.14 * CGFloat(index))
                layer.fill(Path(ellipseIn: CGRect(x: cx - r * 0.03, y: y, width: r * 0.06, height: r * 0.06)), with: .color(trim))
            }
            let moon = CGPoint(x: cx - r * 0.42, y: center.y + r * 0.76)
            var crescent = Path(ellipseIn: CGRect(x: moon.x - r * 0.09, y: moon.y - r * 0.09, width: r * 0.18, height: r * 0.18))
            crescent.addEllipse(in: CGRect(x: moon.x - r * 0.04, y: moon.y - r * 0.12, width: r * 0.17, height: r * 0.17))
            layer.fill(crescent, with: .color(Color(hex: "F6D96B")), style: FillStyle(eoFill: true))
        case .chat:
            // The mentor: midnight blazer with gold-piped lapels over a white shirt, a gold
            // bow tie, a lilac pocket square and a small gold spark pin (the AI, teaching).
            var shirt = Path()
            shirt.move(to: neckL)
            shirt.addLine(to: neckR)
            shirt.addLine(to: bottom)
            shirt.closeSubpath()
            layer.fill(shirt, with: .color(Color(hex: "F4F1FA")))
            for side in [-1.0, 1.0] as [CGFloat] {
                var lapel = Path()
                let neck = side < 0 ? neckL : neckR
                lapel.move(to: neck)
                lapel.addLine(to: bottom)
                lapel.addLine(to: CGPoint(x: cx + side * r * 0.52, y: center.y + r * 0.6))
                lapel.closeSubpath()
                layer.fill(lapel, with: .color(Color(hex: "2A3070")))
                layer.stroke(lapel, with: .color(trim.opacity(0.9)), lineWidth: r * 0.02)
            }
            let knot = CGPoint(x: cx, y: center.y + r * 0.53)
            for side in [-1.0, 1.0] as [CGFloat] {
                var wing = Path()
                wing.move(to: knot)
                wing.addQuadCurve(to: CGPoint(x: knot.x + side * r * 0.17, y: knot.y - r * 0.08), control: CGPoint(x: knot.x + side * r * 0.08, y: knot.y - r * 0.07))
                wing.addLine(to: CGPoint(x: knot.x + side * r * 0.17, y: knot.y + r * 0.08))
                wing.addQuadCurve(to: knot, control: CGPoint(x: knot.x + side * r * 0.08, y: knot.y + r * 0.07))
                layer.fill(wing, with: .linearGradient(Gradient(colors: [Color(hex: "F6D98A"), Color(hex: "C99A2E")]), startPoint: CGPoint(x: knot.x, y: knot.y - r * 0.08), endPoint: CGPoint(x: knot.x, y: knot.y + r * 0.08)))
            }
            layer.fill(Path(roundedRect: CGRect(x: knot.x - r * 0.04, y: knot.y - r * 0.045, width: r * 0.08, height: r * 0.09), cornerRadius: r * 0.02), with: .color(Color(hex: "B8862A")))
            // Pocket square peeking out of the left breast pocket.
            let pocket = CGRect(x: cx - r * 0.66, y: center.y + r * 0.78, width: r * 0.24, height: r * 0.035)
            var square = Path()
            square.move(to: CGPoint(x: pocket.minX + r * 0.02, y: pocket.minY))
            square.addLine(to: CGPoint(x: pocket.minX + r * 0.07, y: pocket.minY - r * 0.08))
            square.addLine(to: CGPoint(x: pocket.midX, y: pocket.minY - r * 0.03))
            square.addLine(to: CGPoint(x: pocket.maxX - r * 0.06, y: pocket.minY - r * 0.09))
            square.addLine(to: CGPoint(x: pocket.maxX - r * 0.02, y: pocket.minY))
            square.closeSubpath()
            layer.fill(square, with: .color(Color(hex: "CDB6F7")))
            layer.fill(Path(roundedRect: pocket, cornerRadius: r * 0.01), with: .color(trim.opacity(0.85)))
            // Four-point spark pin on the right lapel.
            let spark = CGPoint(x: cx + r * 0.36, y: center.y + r * 0.7)
            var star = Path()
            for index in 0..<8 {
                let angle = Double(index) * .pi / 4 - .pi / 2
                let reach = r * (index.isMultiple(of: 2) ? 0.085 : 0.025)
                let point = CGPoint(x: spark.x + reach * CGFloat(cos(angle)), y: spark.y + reach * CGFloat(sin(angle)))
                if index == 0 { star.move(to: point) } else { star.addLine(to: point) }
            }
            star.closeSubpath()
            layer.fill(star, with: .color(Color(hex: "F6D98A")))
            for index in 0..<2 {
                let y = center.y + r * (0.86 + 0.13 * CGFloat(index))
                layer.fill(Path(ellipseIn: CGRect(x: cx - r * 0.03, y: y, width: r * 0.06, height: r * 0.06)), with: .color(trim))
            }
        case .peptide, .style:
            // Lapels; the style jacket gets contrast stitching along them.
            for side in [-1.0, 1.0] as [CGFloat] {
                var lapel = Path()
                let neck = side < 0 ? neckL : neckR
                lapel.move(to: neck)
                lapel.addLine(to: bottom)
                lapel.addLine(to: CGPoint(x: cx + side * r * 0.5, y: center.y + r * 0.62))
                lapel.closeSubpath()
                layer.fill(lapel, with: .color(outfit == .peptide ? Color(hex: "3A2B86") : Color(hex: "5A30B8")))
                let stitch = outfit == .style ? StrokeStyle(lineWidth: r * 0.02, dash: [r * 0.04, r * 0.03]) : StrokeStyle(lineWidth: r * 0.022)
                layer.stroke(lapel, with: .color(trim.opacity(0.9)), style: stitch)
            }
            // Breast pocket; the science jacket's has a pen in it.
            let pocket = CGRect(x: cx - r * 0.6, y: center.y + r * 0.74, width: r * 0.24, height: r * 0.16)
            layer.stroke(Path(roundedRect: pocket, cornerRadius: r * 0.03), with: .color(trim.opacity(0.8)), style: StrokeStyle(lineWidth: r * 0.02, dash: outfit == .style ? [r * 0.035, r * 0.025] : []))
            if outfit == .peptide {
                layer.stroke(Path(CGRect(x: pocket.minX + r * 0.06, y: pocket.minY - r * 0.07, width: 0.01, height: r * 0.1)), with: .color(.white), style: StrokeStyle(lineWidth: r * 0.03, lineCap: .round))
            }
        case .voice:
            // High collar band and a zip.
            var zip = Path()
            zip.move(to: CGPoint(x: cx, y: bottom.y + r * 0.08))
            zip.addLine(to: CGPoint(x: cx, y: center.y + r * 1.05))
            layer.stroke(zip, with: .color(trim), style: StrokeStyle(lineWidth: r * 0.025, dash: [r * 0.03, r * 0.02]))
        case .fitness:
            // Sport tank: white racer trims from the neck out to the armholes and a gold bolt.
            for side in [-1.0, 1.0] as [CGFloat] {
                var trim = Path()
                let neck = side < 0 ? neckL : neckR
                trim.move(to: neck)
                trim.addQuadCurve(to: CGPoint(x: cx + side * r * 0.98, y: center.y + r * 0.78), control: CGPoint(x: cx + side * r * 0.62, y: center.y + r * 0.5))
                layer.stroke(trim, with: .color(outfit.trim.opacity(0.9)), style: StrokeStyle(lineWidth: r * 0.05, lineCap: .round))
            }
            let b = CGPoint(x: cx + r * 0.02, y: center.y + r * 0.66)
            var bolt = Path()
            bolt.move(to: CGPoint(x: b.x + r * 0.05, y: b.y))
            bolt.addLine(to: CGPoint(x: b.x - r * 0.06, y: b.y + r * 0.15))
            bolt.addLine(to: CGPoint(x: b.x + r * 0.01, y: b.y + r * 0.15))
            bolt.addLine(to: CGPoint(x: b.x - r * 0.04, y: b.y + r * 0.29))
            bolt.addLine(to: CGPoint(x: b.x + r * 0.09, y: b.y + r * 0.11))
            bolt.addLine(to: CGPoint(x: b.x + r * 0.02, y: b.y + r * 0.11))
            bolt.closeSubpath()
            layer.fill(bolt, with: .color(Color(hex: "F6D96B")))
        case .doctor:
            // Teal scrubs in the V, white coat lapels, a stethoscope round the neck and a
            // pen in the breast pocket. No red cross: that emblem is protected.
            var scrubs = Path()
            scrubs.move(to: neckL)
            scrubs.addLine(to: neckR)
            scrubs.addLine(to: bottom)
            scrubs.closeSubpath()
            layer.fill(scrubs, with: .color(trim))
            for side in [-1.0, 1.0] as [CGFloat] {
                var lapel = Path()
                let neck = side < 0 ? neckL : neckR
                lapel.move(to: neck)
                lapel.addLine(to: bottom)
                lapel.addLine(to: CGPoint(x: cx + side * r * 0.5, y: center.y + r * 0.64))
                lapel.closeSubpath()
                layer.fill(lapel, with: .color(Color(hex: "E3E7F2")))
                layer.stroke(lapel, with: .color(Color(hex: "B8BFD3")), lineWidth: r * 0.018)
            }
            let tube = Color(hex: "3A3F55")
            var stethoscope = Path()
            stethoscope.move(to: CGPoint(x: neckL.x + r * 0.04, y: neckL.y + r * 0.02))
            stethoscope.addQuadCurve(to: CGPoint(x: cx + r * 0.2, y: center.y + r * 0.86), control: CGPoint(x: cx - r * 0.42, y: center.y + r * 0.92))
            stethoscope.move(to: CGPoint(x: neckR.x - r * 0.04, y: neckR.y + r * 0.02))
            stethoscope.addQuadCurve(to: CGPoint(x: cx + r * 0.2, y: center.y + r * 0.86), control: CGPoint(x: cx + r * 0.36, y: center.y + r * 0.66))
            layer.stroke(stethoscope, with: .color(tube), style: StrokeStyle(lineWidth: r * 0.04, lineCap: .round))
            let chest = CGRect(x: cx + r * 0.12, y: center.y + r * 0.82, width: r * 0.17, height: r * 0.17)
            layer.fill(Path(ellipseIn: chest), with: .linearGradient(Gradient(colors: [Color(hex: "F2F4F8"), Color(hex: "9AA3B8")]), startPoint: CGPoint(x: chest.minX, y: chest.minY), endPoint: CGPoint(x: chest.maxX, y: chest.maxY)))
            layer.stroke(Path(ellipseIn: chest), with: .color(tube), lineWidth: r * 0.018)
            let pocket = CGRect(x: cx - r * 0.62, y: center.y + r * 0.76, width: r * 0.24, height: r * 0.15)
            layer.stroke(Path(roundedRect: pocket, cornerRadius: r * 0.03), with: .color(Color(hex: "B8BFD3")), lineWidth: r * 0.02)
            layer.stroke(Path(CGRect(x: pocket.minX + r * 0.07, y: pocket.minY - r * 0.07, width: 0.01, height: r * 0.1)), with: .color(trim), style: StrokeStyle(lineWidth: r * 0.03, lineCap: .round))
        case .nutrition, .none, .feedback:
            break
        }
    }

    /// The fitness sweatband: same red and white stripes as the flat mascot's training band.
    private static func drawSweatband(in context: inout GraphicsContext, center: CGPoint, r: CGFloat, size: CGFloat, project: Projector) {
        var clipped = context
        clipped.clip(to: Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)))
        drawBand(lat: -0.84, width: size * 0.1, color: Color(hex: "E0314B"), in: &clipped, project: project)
        drawBand(lat: -0.865, width: size * 0.07, color: Color(hex: "FF5A6E"), in: &clipped, project: project)
        drawBand(lat: -0.89, width: size * 0.012, color: Color.white.opacity(0.95), in: &clipped, project: project)
        drawBand(lat: -0.79, width: size * 0.012, color: Color.white.opacity(0.95), in: &clipped, project: project)
    }

    private static func drawScarf(in context: inout GraphicsContext, cx: CGFloat, center: CGPoint, r: CGFloat) {
        var band = Path()
        band.move(to: CGPoint(x: center.x - r * 0.86, y: center.y + r * 0.4))
        band.addQuadCurve(to: CGPoint(x: center.x + r * 0.86, y: center.y + r * 0.4), control: CGPoint(x: cx, y: center.y + r * 0.74))
        var tail = Path()
        tail.move(to: CGPoint(x: cx + r * 0.28, y: center.y + r * 0.56))
        tail.addQuadCurve(to: CGPoint(x: cx + r * 0.5, y: center.y + r * 1.18), control: CGPoint(x: cx + r * 0.46, y: center.y + r * 0.82))
        let cream = Color(hex: "F6E7C9")
        let rose = Color(hex: "E2577F")
        for path in [tail, band] {
            context.stroke(path, with: .color(cream), style: StrokeStyle(lineWidth: r * 0.17, lineCap: .round))
            context.stroke(path, with: .color(rose), style: StrokeStyle(lineWidth: r * 0.17, lineCap: .butt, dash: [r * 0.07, r * 0.07]))
        }
        // Fringe at the end of the tail.
        for index in 0..<4 {
            var fringe = Path()
            let x = cx + r * (0.43 + 0.04 * CGFloat(index))
            fringe.move(to: CGPoint(x: x, y: center.y + r * 1.22))
            fringe.addLine(to: CGPoint(x: x + r * 0.01, y: center.y + r * 1.32))
            context.stroke(fringe, with: .color(cream), style: StrokeStyle(lineWidth: r * 0.025, lineCap: .round))
        }
    }

    private static func drawNeckHeadphones(in context: inout GraphicsContext, cx: CGFloat, center: CGPoint, r: CGFloat) {
        var band = Path()
        band.move(to: CGPoint(x: cx - r * 0.78, y: center.y + r * 0.5))
        band.addQuadCurve(to: CGPoint(x: cx + r * 0.78, y: center.y + r * 0.5), control: CGPoint(x: cx, y: center.y + r * 0.86))
        context.stroke(band, with: .color(Color(hex: "1F1C26")), style: StrokeStyle(lineWidth: r * 0.08, lineCap: .round))
        for side in [-1.0, 1.0] as [CGFloat] {
            let cup = CGRect(x: cx + side * r * 0.8 - r * 0.14, y: center.y + r * 0.36, width: r * 0.28, height: r * 0.36)
            context.fill(Path(roundedRect: cup, cornerRadius: r * 0.12), with: .color(Color(hex: "26232E")))
            context.stroke(Path(roundedRect: cup.insetBy(dx: r * 0.04, dy: r * 0.05), cornerRadius: r * 0.09), with: .color(Color(hex: "8E8A9A")), lineWidth: r * 0.03)
        }
    }

    /// Glasses, headband, hats and headsets ride the head: same roll and projection as the face.
    static func drawHeadwear(_ outfit: CendiOutfit, _ frame: CendiRigFrame, in context: inout GraphicsContext, center: CGPoint, radius r: CGFloat, size: CGFloat, time: Double) {
        let p = frame.pose
        var head = context
        head.translateBy(x: center.x, y: center.y)
        head.rotate(by: .degrees(Double(p.headRoll)))
        head.translateBy(x: -center.x, y: -center.y)
        let project = Projector(center: center, radius: r, yaw: Double(p.headYaw) * 0.8, pitch: Double(p.headPitch) * 0.42)

        if outfit == .skin {
            var clipped = head
            clipped.clip(to: Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)))
            drawBand(lat: -0.92, width: size * 0.075, color: Color.white.opacity(0.95), in: &clipped, project: project)
            drawBand(lat: -0.92, width: size * 0.02, color: Color(hex: "CDB6F7"), in: &clipped, project: project)
        }
        if outfit == .fitness {
            drawSweatband(in: &head, center: center, r: r, size: size, project: project)
        }
        if let glasses = outfit.glasses, p.glassesOff < 0.5 {
            drawGlasses(glasses, in: &head, project: project, size: size, slip: p.glassesSlip)
        }
        switch outfit {
        case .sleep: drawSleepHat(frame, in: &head, center: center, r: r, project: project)
        case .chat: drawMortarboard(in: &head, center: center, r: r, project: project)
        default: break
        }
        if p.zzz > 0.01 {
            drawZzz(amount: p.zzz, in: &context, center: center, r: r, time: time)
        }
    }

    /// A strip that hugs the sphere at one latitude, visible only on the near side.
    private static func drawBand(lat: Double, width: CGFloat, color: Color, in context: inout GraphicsContext, project: Projector) {
        var band = Path()
        var started = false
        for step in -16...16 {
            let lon = Double(step) * 0.1
            guard cos(lon + project.yaw) > 0.05 else { started = false; continue }
            let point = project(lon, lat).point
            if started { band.addLine(to: point) } else { band.move(to: point); started = true }
        }
        context.stroke(band, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    /// `slip` slides the frames down the nose (0 = in place, 1 = slipped low).
    static func drawGlasses(_ style: CendiOutfit.Glasses, in context: inout GraphicsContext, project: Projector, size: CGFloat, slip: CGFloat = 0) {
        var lenses = Path()
        var inner: [CGPoint] = []
        let lat = -0.16 + 0.18 * Double(min(max(slip, 0), 1))
        for side in [-1.0, 1.0] {
            let spot = project(side * 0.37, lat)
            let w = size * 0.25 * spot.fx
            let h = size * 0.25 * spot.fy
            let rect = CGRect(x: spot.point.x - w / 2, y: spot.point.y - h / 2, width: w, height: h)
            switch style {
            case .round: lenses.addEllipse(in: rect)
            case .square: lenses.addRoundedRect(in: rect.insetBy(dx: 0, dy: h * 0.06), cornerSize: CGSize(width: w * 0.2, height: w * 0.2))
            }
            inner.append(CGPoint(x: spot.point.x - CGFloat(side) * w / 2, y: spot.point.y - h * 0.08))
            // Temple arm heading back toward the ear, only on the near side.
            if cos(side * 1.1 + project.yaw) > 0.1 {
                var arm = Path()
                arm.move(to: CGPoint(x: spot.point.x + CGFloat(side) * w / 2, y: spot.point.y - h * 0.1))
                arm.addLine(to: project(side * 1.12, -0.2 + (lat + 0.16) * 0.5).point)
                context.stroke(arm, with: .color(frameInk.opacity(0.85)), style: StrokeStyle(lineWidth: size * 0.016, lineCap: .round))
            }
        }
        let clear = style == .square
        context.fill(lenses, with: .color(Color.white.opacity(clear ? 0.16 : 0.1)))
        var bridge = Path()
        if inner.count == 2 {
            bridge.move(to: inner[0])
            bridge.addQuadCurve(to: inner[1], control: CGPoint(x: (inner[0].x + inner[1].x) / 2, y: inner[0].y - size * 0.03))
        }
        let ink = clear ? Color.white.opacity(0.9) : frameInk
        context.stroke(lenses, with: .color(ink), lineWidth: size * (clear ? 0.016 : 0.022))
        context.stroke(bridge, with: .color(ink), style: StrokeStyle(lineWidth: size * 0.018, lineCap: .round))
        // A glint across each lens so they read as glass, not just rings.
        var glint = context
        glint.clip(to: lenses)
        glint.stroke(lenses, with: .color(Color.white.opacity(0.35)), lineWidth: size * 0.008)
    }

    private static func drawSleepHat(_ frame: CendiRigFrame, in context: inout GraphicsContext, center: CGPoint, r: CGFloat, project: Projector) {
        let lat = -0.86
        let left = project(-1.05, lat).point
        let right = project(1.05, lat).point
        let mid = project(0.15, lat - 0.15).point
        let apex = CGPoint(x: mid.x + r * 0.08, y: center.y - r * 1.55)
        // The floppy tip trails the head tilt and lands a beat later.
        let swing = Angle.degrees(Double(frame.hatSwing) * 1.8)
        func swung(_ point: CGPoint) -> CGPoint {
            let dx = point.x - apex.x, dy = point.y - apex.y
            let c = CGFloat(cos(swing.radians)), s = CGFloat(sin(swing.radians))
            return CGPoint(x: apex.x + dx * c - dy * s, y: apex.y + dx * s + dy * c)
        }
        let tipEnd = swung(CGPoint(x: apex.x + r * 0.78, y: apex.y + r * 0.52))
        let fill = Color(hex: "3B3FA6")

        var cone = Path()
        cone.move(to: left)
        cone.addQuadCurve(to: CGPoint(x: apex.x - r * 0.08, y: apex.y + r * 0.08), control: CGPoint(x: left.x + r * 0.2, y: apex.y + r * 0.4))
        cone.addQuadCurve(to: tipEnd, control: swung(CGPoint(x: apex.x + r * 0.5, y: apex.y - r * 0.12)))
        cone.addQuadCurve(to: right, control: swung(CGPoint(x: apex.x + r * 0.34, y: apex.y + r * 0.42)))
        cone.closeSubpath()
        context.fill(cone, with: .color(fill))
        context.fill(cone, with: .linearGradient(
            Gradient(colors: [Color.white.opacity(0.18), .clear, Color.black.opacity(0.3)]),
            startPoint: CGPoint(x: left.x, y: apex.y), endPoint: CGPoint(x: right.x, y: left.y)
        ))
        // Little stars on the cap.
        for (dx, dy) in [(-0.3, 0.45), (0.15, 0.2), (0.25, 0.62)] as [(CGFloat, CGFloat)] {
            let star = CGPoint(x: apex.x + r * dx, y: apex.y + r * dy + r * 0.25)
            context.fill(Path(ellipseIn: CGRect(x: star.x - r * 0.03, y: star.y - r * 0.03, width: r * 0.06, height: r * 0.06)), with: .color(Color(hex: "F6D96B").opacity(0.9)))
        }
        context.stroke(cone, with: .color(Color(hex: "B9C1FF").opacity(0.5)), lineWidth: r * 0.02)
        // Cuff hugging the head, then the pom-pom.
        drawBand(lat: lat, width: r * 0.17, color: Color(hex: "E8E6FF"), in: &context, project: project)
        let pom = r * 0.15
        context.fill(Path(ellipseIn: CGRect(x: tipEnd.x - pom, y: tipEnd.y - pom, width: pom * 2, height: pom * 2)), with: .color(Color(hex: "F2F0FF")))
        context.fill(Path(ellipseIn: CGRect(x: tipEnd.x - pom * 0.55, y: tipEnd.y - pom * 0.7, width: pom * 0.7, height: pom * 0.6)), with: .color(Color.white))
    }

    /// The mentor's cap: a skull cap on the crown, a midnight board with a lilac rim
    /// light and a gold button, cord and tassel falling to his right.
    private static func drawMortarboard(in context: inout GraphicsContext, center: CGPoint, r: CGFloat, project: Projector) {
        let ink = Color(hex: "14173A")
        let lat = -0.8
        let left = project(-1.0, lat).point
        let right = project(1.0, lat).point
        let crown = project(0, lat).point
        let top = CGPoint(x: crown.x, y: center.y - r * 1.04)

        var cap = Path()
        cap.move(to: left)
        cap.addQuadCurve(to: right, control: CGPoint(x: crown.x, y: top.y - r * 0.1))
        cap.addQuadCurve(to: left, control: CGPoint(x: crown.x, y: crown.y + r * 0.1))
        context.fill(cap, with: .color(ink))

        func board(_ dy: CGFloat) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: top.x - r * 0.98, y: top.y + dy))
            path.addLine(to: CGPoint(x: top.x + r * 0.12, y: top.y - r * 0.24 + dy))
            path.addLine(to: CGPoint(x: top.x + r * 0.98, y: top.y + dy))
            path.addLine(to: CGPoint(x: top.x - r * 0.12, y: top.y + r * 0.24 + dy))
            path.closeSubpath()
            return path
        }
        context.fill(board(r * 0.07), with: .color(Color(hex: "0B0D24")))
        context.fill(board(0), with: .linearGradient(
            Gradient(colors: [Color(hex: "343B86"), ink]),
            startPoint: CGPoint(x: top.x - r, y: top.y - r * 0.2), endPoint: CGPoint(x: top.x + r, y: top.y + r * 0.2)
        ))
        context.stroke(board(0), with: .color(rim.opacity(0.4)), lineWidth: r * 0.02)

        let gold = Color(hex: "E9C46A")
        var cord = Path()
        cord.move(to: top)
        cord.addQuadCurve(to: CGPoint(x: top.x + r * 0.86, y: top.y + r * 0.06), control: CGPoint(x: top.x + r * 0.5, y: top.y - r * 0.02))
        cord.addLine(to: CGPoint(x: top.x + r * 0.88, y: top.y + r * 0.44))
        context.stroke(cord, with: .color(gold), style: StrokeStyle(lineWidth: r * 0.035, lineCap: .round, lineJoin: .round))
        context.fill(Path(roundedRect: CGRect(x: top.x + r * 0.82, y: top.y + r * 0.4, width: r * 0.12, height: r * 0.2), cornerRadius: r * 0.04), with: .color(gold))
        context.fill(Path(ellipseIn: CGRect(x: top.x - r * 0.06, y: top.y - r * 0.06, width: r * 0.12, height: r * 0.12)), with: .color(gold))
    }

    private static func drawZzz(amount: CGFloat, in context: inout GraphicsContext, center: CGPoint, r: CGFloat, time: Double) {
        for index in 0..<3 {
            let u = (time * 0.42 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
            let point = CGPoint(x: center.x + r * (0.55 + 0.5 * CGFloat(u)), y: center.y - r * (0.75 + 0.8 * CGFloat(u)))
            let fontSize = r * (0.22 + 0.2 * CGFloat(u))
            context.opacity = Double(amount) * sin(u * .pi)
            context.draw(
                Text("z").font(.system(size: fontSize, weight: .heavy, design: .rounded)).foregroundColor(.white),
                at: point
            )
        }
        context.opacity = 1
    }
}

// MARK: - Props in the mittens

/// A prop drawn at the mitten of a CendiArm. `turn` is the pose's `propTurn`.
struct CendiPropView: View {
    let prop: CendiProp
    let size: CGFloat
    var turn: CGFloat = 0

    var body: some View {
        switch prop {
        case .bottle: bottle
        case .bowl: bowl
        case .pillow: pillow
        case .notebook: notebook
        case .swatchWarm: swatch(Color(hex: "D9825B"))
        case .swatchCool: swatch(Color(hex: "3BA7A0"))
        case .mic: mic
        case .dumbbell: dumbbell
        case .serum: serum
        }
    }

    /// Skincare Cendi's dropper bottle: rose glass, half full, black bulb. `turn` tips it toward you.
    private var serum: some View {
        let w = size * 0.1, h = size * 0.15
        return VStack(spacing: 0) {
            Capsule().fill(Color(hex: "2B2238"))
                .frame(width: w * 0.42, height: h * 0.34)
            RoundedRectangle(cornerRadius: w * 0.12).fill(Color(hex: "E9E3F5"))
                .frame(width: w * 0.62, height: h * 0.1)
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: w * 0.26, style: .continuous).fill(Color(hex: "F59BD0").opacity(0.35))
                RoundedRectangle(cornerRadius: w * 0.26, style: .continuous).fill(Color(hex: "F59BD0").opacity(0.85)).frame(height: h * 0.4)
                RoundedRectangle(cornerRadius: w * 0.26, style: .continuous).stroke(Color.white.opacity(0.8), lineWidth: max(1, size * 0.01))
                Capsule().fill(Color.white.opacity(0.6)).frame(width: w * 0.14, height: h * 0.4).offset(x: -w * 0.24, y: -h * 0.18)
            }
            .frame(width: w, height: h)
        }
        .rotationEffect(.degrees(Double(turn) * 14))
        .offset(y: -size * 0.1)
    }

    /// Held by the bar; `turn` tips it as it curls.
    private var dumbbell: some View {
        let plate = RoundedRectangle(cornerRadius: size * 0.015, style: .continuous)
        return HStack(spacing: 0) {
            plate.fill(Color(hex: "3B3550")).frame(width: size * 0.04, height: size * 0.13)
            plate.fill(Color(hex: "FF5A6E")).frame(width: size * 0.03, height: size * 0.1)
            Capsule().fill(Color(hex: "C9C4D4")).frame(width: size * 0.1, height: size * 0.03)
            plate.fill(Color(hex: "FF5A6E")).frame(width: size * 0.03, height: size * 0.1)
            plate.fill(Color(hex: "3B3550")).frame(width: size * 0.04, height: size * 0.13)
        }
        .rotationEffect(.degrees(Double(turn) * -18))
        .offset(y: -size * 0.07)
    }

    private var bottle: some View {
        let w = size * 0.13, h = size * 0.3
        return ZStack(alignment: .bottom) {
            Capsule().fill(Color.white.opacity(0.2))
            Capsule().fill(Color(hex: "35C7D9").opacity(0.8)).frame(height: h * 0.58)
            Capsule().stroke(Color.white.opacity(0.75), lineWidth: max(1, size * 0.012))
            RoundedRectangle(cornerRadius: w * 0.2).fill(Color(hex: "1C8FA0"))
                .frame(width: w * 0.62, height: h * 0.14)
                .offset(y: -h * 0.94)
            Capsule().fill(Color.white.opacity(0.55)).frame(width: w * 0.16, height: h * 0.5).offset(x: -w * 0.24, y: -h * 0.28)
        }
        .frame(width: w, height: h)
        .rotationEffect(.degrees(Double(turn) * 16))
        .offset(y: -size * 0.08)
    }

    private var bowl: some View {
        let w = size * 0.3
        let rim = w * (0.16 + 0.3 * turn)
        return ZStack(alignment: .top) {
            // Inside of the bowl shows more as it tips toward you.
            Ellipse().fill(Color(hex: "6F8F62")).frame(width: w, height: rim)
            HStack(spacing: w * 0.06) {
                Circle().fill(Color(hex: "8BD06E"))
                Circle().fill(Color(hex: "F28C38"))
                Circle().fill(Color(hex: "E85D5D"))
            }
            .frame(width: w * 0.6, height: w * 0.16)
            .offset(y: rim * 0.5 - w * 0.08)
            .opacity(Double(min(turn * 2.5, 1)))
            HalfBowl().fill(Color(hex: "F4ECD8"))
                .overlay(HalfBowl().stroke(Color(hex: "93B88A"), lineWidth: max(1, size * 0.014)))
                .frame(width: w, height: w * 0.42)
                .offset(y: rim * 0.5)
        }
        .frame(width: w, height: w * 0.42 + rim)
        .offset(y: -size * 0.1)
    }

    private var pillow: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.1, style: .continuous)
        return shape
            .fill(LinearGradient(colors: [Color(hex: "F4F0FF"), Color(hex: "C9BEF0")], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(shape.inset(by: size * 0.03).stroke(Color(hex: "9C8FD8"), style: StrokeStyle(lineWidth: max(1, size * 0.008), dash: [size * 0.02, size * 0.015])))
            .frame(width: size * 0.46, height: size * 0.3)
            .offset(y: -size * 0.04)
    }

    private var notebook: some View {
        let h = size * 0.2
        let open = min(max(turn, 0), 1)
        return ZStack {
            if open > 0.3 {
                HStack(spacing: 1) {
                    RoundedRectangle(cornerRadius: 3).fill(Color(hex: "FBF6EA"))
                        .overlay(lines.padding(h * 0.12))
                    RoundedRectangle(cornerRadius: 3).fill(Color(hex: "FBF6EA"))
                        .overlay(MoleculeSketch().stroke(Color(hex: "3A2B86"), lineWidth: max(1, size * 0.01)).padding(h * 0.14))
                }
                .padding(2)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: "221650")))
                .opacity(Double((open - 0.3) / 0.4))
            }
            RoundedRectangle(cornerRadius: 4).fill(Color(hex: "221650"))
                .overlay(Rectangle().fill(Color(hex: "9C8CFF")).frame(width: size * 0.012).offset(x: h * 0.25))
                .frame(width: h * 0.75)
                .opacity(open > 0.5 ? 0 : 1)
        }
        .frame(width: h * (0.75 + 0.9 * open), height: h)
        .offset(y: -size * 0.06)
    }

    private var lines: some View {
        VStack(spacing: size * 0.02) {
            ForEach(0..<4, id: \.self) { _ in Capsule().fill(Color(hex: "B6AEDB")).frame(height: max(1, size * 0.008)) }
        }
    }

    private func swatch(_ color: Color) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(color)
            Rectangle().fill(Color.white).frame(height: size * 0.035)
        }
        .clipShape(RoundedRectangle(cornerRadius: size * 0.02))
        .frame(width: size * 0.11, height: size * 0.15)
        .rotationEffect(.degrees(-8))
        .offset(y: -size * 0.09)
    }

    private var mic: some View {
        let head = size * 0.11 * (1 + 0.25 * turn)
        return VStack(spacing: -size * 0.01) {
            Circle()
                .fill(Color(hex: "B9B4C4"))
                .overlay(Circle().stroke(Color(hex: "6F6A7C"), lineWidth: max(1, size * 0.01)))
                .overlay(MicMesh().stroke(Color(hex: "6F6A7C").opacity(0.7), lineWidth: max(0.5, size * 0.005)).clipShape(Circle()))
                .frame(width: head, height: head)
            Capsule().fill(Color(hex: "2B2833"))
                .frame(width: size * 0.05, height: size * 0.2 * (1 - 0.35 * turn))
        }
        .rotationEffect(.degrees(Double(turn) * -32))
        .offset(y: -size * 0.1)
    }

    private struct HalfBowl: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.midX, y: rect.maxY * 1.9))
            path.closeSubpath()
            return path
        }
    }

    private struct MoleculeSketch: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            let c = CGPoint(x: rect.midX - rect.width * 0.1, y: rect.midY)
            let r = min(rect.width, rect.height) * 0.32
            for i in 0...6 {
                let a = Double(i) * .pi / 3 + .pi / 6
                let point = CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a)))
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.move(to: CGPoint(x: c.x + r * 0.87, y: c.y - r * 0.5))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            return path
        }
    }

    private struct MicMesh: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            for i in 1..<4 {
                let x = rect.minX + rect.width * CGFloat(i) / 4
                let y = rect.minY + rect.height * CGFloat(i) / 4
                path.move(to: CGPoint(x: x, y: rect.minY)); path.addLine(to: CGPoint(x: x, y: rect.maxY))
                path.move(to: CGPoint(x: rect.minX, y: y)); path.addLine(to: CGPoint(x: rect.maxX, y: y))
            }
            return path
        }
    }
}

/// The glasses while they are still in Cendi's hand: same lens size and spacing as on the face.
struct CendiHeldGlasses: View {
    let style: CendiOutfit.Glasses
    let size: CGFloat

    var body: some View {
        Canvas { context, canvas in
            let project = CendiRigRenderer.Projector(center: CGPoint(x: canvas.width / 2, y: canvas.height / 2 + size * 0.44 * 0.16), radius: size * 0.44, yaw: 0, pitch: 0)
            CendiRigRenderer.drawGlasses(style, in: &context, project: project, size: size)
        }
        .frame(width: size, height: size * 0.4)
    }
}
