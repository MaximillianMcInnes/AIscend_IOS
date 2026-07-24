//
//  PeptideCalculatorView.swift
//  AIscend
//

import Foundation
import SwiftUI

struct PeptideCalculatorView: View {
    @State private var mode: PeptideCalculatorMode = .dosage
    @State private var vialQuantity = "10"
    @State private var vialUnit: PeptideMassUnit = .milligrams
    @State private var diluentVolume = "2"
    @State private var targetDose = "250"
    @State private var targetDoseUnit: PeptideMassUnit = .micrograms
    @State private var syringeType: PeptideSyringeType = .u100
    @State private var sequence = "Ala-Gly-Cys-Tyr"
    @State private var phValue = 7.4

    private var dosageResult: PeptideDosageResult? {
        PeptideDosageResult(
            vialQuantity: Double(vialQuantity),
            vialUnit: vialUnit,
            diluentVolumeML: Double(diluentVolume),
            targetDose: Double(targetDose),
            targetDoseUnit: targetDoseUnit,
            syringeType: syringeType
        )
    }

    private var sequenceResult: PeptideSequenceResult {
        PeptideSequenceAnalyzer.analyze(sequence, at: phValue)
    }

    var body: some View {
        ZStack {
            ProtocolTrackerTheme.background.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    modePicker

                    switch mode {
                    case .dosage:
                        dosageCalculator
                    case .sequence:
                        sequenceCalculator
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 18)
                .padding(.bottom, ProtocolTrackerTheme.tabBarClearance)
            }
        }
        .navigationTitle("Peptide Calculator")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(ProtocolTrackerTheme.background.opacity(0.86), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("PEPTIDE TOOLKIT")
                .font(.system(size: 12, weight: .black))
                .tracking(1.2)
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)

            Text(mode.title)
                .font(.system(size: 29, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)

            Text(mode.subtitle)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var modePicker: some View {
        HStack(spacing: 8) {
            ForEach(PeptideCalculatorMode.allCases) { option in
                Button {
                    mode = option
                } label: {
                    Label(option.shortTitle, systemImage: option.symbol)
                        .font(.system(size: 13, weight: .black))
                        .foregroundStyle(mode == option ? ProtocolTrackerTheme.textPrimary : ProtocolTrackerTheme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(
                            Capsule(style: .continuous)
                                .fill(mode == option ? ProtocolTrackerTheme.accentBlue.opacity(0.22) : Color.white.opacity(0.055))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(mode == option ? ProtocolTrackerTheme.accentBlue.opacity(0.42) : ProtocolTrackerTheme.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .accessibilityLabel("Calculator mode")
    }

    private var dosageCalculator: some View {
        VStack(spacing: 14) {
            ProtocolTrackerGlassCard {
                VStack(alignment: .leading, spacing: 15) {
                    calculatorSectionHeader("Reconstitution", symbol: "drop.fill")

                    pairedNumberField(
                        title: "Vial quantity",
                        text: $vialQuantity,
                        unit: $vialUnit
                    )

                    calculatorNumberField(
                        title: "Diluent volume",
                        text: $diluentVolume,
                        suffix: "mL"
                    )

                    pairedNumberField(
                        title: "Target dose",
                        text: $targetDose,
                        unit: $targetDoseUnit
                    )

                    Picker("Syringe", selection: $syringeType) {
                        ForEach(PeptideSyringeType.allCases) { type in
                            Text(type.title).tag(type)
                        }
                    }
                    .pickerStyle(.segmented)
                    .tint(ProtocolTrackerTheme.accentBlue)
                }
            }

            if let dosageResult {
                dosageOutput(dosageResult)
            } else {
                emptyOutput("Enter vial quantity, diluent, and target dose to calculate draw volume.")
            }
        }
    }

    private func dosageOutput(_ result: PeptideDosageResult) -> some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 15) {
                calculatorSectionHeader("Dose output", symbol: "syringe.fill")

                resultGrid([
                    PeptideCalculatorMetric(title: "Concentration", value: result.concentrationMGPerML.formattedPeptide(maxFractionDigits: 3), unit: "mg/mL"),
                    PeptideCalculatorMetric(title: "Concentration", value: result.concentrationMCGPerML.formattedPeptide(maxFractionDigits: 0), unit: "mcg/mL"),
                    PeptideCalculatorMetric(title: "Draw volume", value: result.drawVolumeML.formattedPeptide(maxFractionDigits: 3), unit: "mL"),
                    PeptideCalculatorMetric(title: "Draw volume", value: result.drawVolumeUL.formattedPeptide(maxFractionDigits: 0), unit: "mcL"),
                    PeptideCalculatorMetric(title: result.syringeType.title, value: result.syringeMarks.formattedPeptide(maxFractionDigits: 1), unit: result.syringeType.markUnit)
                ])
            }
        }
    }

    private var sequenceCalculator: some View {
        VStack(spacing: 14) {
            ProtocolTrackerGlassCard {
                VStack(alignment: .leading, spacing: 15) {
                    calculatorSectionHeader("Sequence", symbol: "textformat.abc")

                    TextField("Ala-Gly-Cys-Tyr or AGCY", text: $sequence, axis: .vertical)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .lineLimit(2...4)
                        .font(.system(size: 15, weight: .semibold, design: .monospaced))
                        .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Color.white.opacity(0.055)))
                        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(ProtocolTrackerTheme.border, lineWidth: 1))

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("pH")
                                .font(.system(size: 12, weight: .black))
                                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                            Spacer()
                            Text(phValue.formatted(.number.precision(.fractionLength(1))))
                                .font(.system(size: 13, weight: .black, design: .monospaced))
                                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        }

                        Slider(value: $phValue, in: 0...14, step: 0.1)
                            .tint(ProtocolTrackerTheme.accentGlow)
                    }
                }
            }

            sequenceOutput(sequenceResult)
        }
    }

    private func sequenceOutput(_ result: PeptideSequenceResult) -> some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 15) {
                calculatorSectionHeader("Properties", symbol: "atom")

                if let message = result.message {
                    Text(message)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    resultGrid([
                        PeptideCalculatorMetric(title: "Molecular weight", value: result.molecularWeight.formattedPeptide(maxFractionDigits: 2), unit: "Da"),
                        PeptideCalculatorMetric(title: "Isoelectric point", value: result.isoelectricPoint.formattedPeptide(maxFractionDigits: 2), unit: "pI"),
                        PeptideCalculatorMetric(title: "Net charge", value: result.netCharge.formattedPeptide(maxFractionDigits: 2), unit: "at pH"),
                        PeptideCalculatorMetric(title: "GRAVY", value: result.gravyScore.formattedPeptide(maxFractionDigits: 2), unit: result.hydropathyLabel),
                        PeptideCalculatorMetric(title: "Length", value: "\(result.residues.count)", unit: "residues")
                    ])
                }
            }
        }
    }

    private func resultGrid(_ metrics: [PeptideCalculatorMetric]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 10)], spacing: 10) {
            ForEach(metrics) { metric in
                VStack(alignment: .leading, spacing: 8) {
                    Text(metric.title)
                        .font(.system(size: 11, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.textMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    Text(metric.value)
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.62)

                    Text(metric.unit)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.045)))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(ProtocolTrackerTheme.border, lineWidth: 1))
            }
        }
    }

    private func pairedNumberField(title: String, text: Binding<String>, unit: Binding<PeptideMassUnit>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)

            HStack(spacing: 10) {
                TextField("0", text: text)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    .padding(13)
                    .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Color.white.opacity(0.055)))
                    .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(ProtocolTrackerTheme.border, lineWidth: 1))

                Picker(title, selection: unit) {
                    ForEach(PeptideMassUnit.allCases) { massUnit in
                        Text(massUnit.title).tag(massUnit)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 124)
            }
        }
    }

    private func calculatorNumberField(title: String, text: Binding<String>, suffix: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)

            HStack {
                TextField("0", text: text)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)

                Text(suffix)
                    .font(.system(size: 12, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
            }
            .padding(13)
            .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Color.white.opacity(0.055)))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(ProtocolTrackerTheme.border, lineWidth: 1))
        }
    }

    private func calculatorSectionHeader(_ title: String, symbol: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                .frame(width: 30, height: 30)
                .background(Circle().fill(ProtocolTrackerTheme.accentBlue.opacity(0.14)))

            Text(title)
                .font(.system(size: 17, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)

            Spacer(minLength: 0)
        }
    }

    private func emptyOutput(_ message: String) -> some View {
        ProtocolTrackerGlassCard {
            Text(message)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private enum PeptideCalculatorMode: String, CaseIterable, Identifiable {
    case dosage
    case sequence

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dosage: "Dosage and reconstitution"
        case .sequence: "Sequence analysis"
        }
    }

    var shortTitle: String {
        switch self {
        case .dosage: "Dose"
        case .sequence: "Sequence"
        }
    }

    var subtitle: String {
        switch self {
        case .dosage: "Convert vial strength into concentration, draw volume, and syringe markings."
        case .sequence: "Calculate molecular weight, pI, charge, and hydropathy from an amino acid string."
        }
    }

    var symbol: String {
        switch self {
        case .dosage: "syringe.fill"
        case .sequence: "atom"
        }
    }
}

private enum PeptideMassUnit: String, CaseIterable, Identifiable {
    case milligrams
    case micrograms

    var id: String { rawValue }
    var title: String { self == .milligrams ? "mg" : "mcg" }

    func milligrams(from value: Double) -> Double {
        switch self {
        case .milligrams:
            value
        case .micrograms:
            value / 1_000
        }
    }
}

private enum PeptideSyringeType: String, CaseIterable, Identifiable {
    case u100
    case u40
    case oneML

    var id: String { rawValue }

    var title: String {
        switch self {
        case .u100: "U-100"
        case .u40: "U-40"
        case .oneML: "1 mL"
        }
    }

    var unitsPerML: Double {
        switch self {
        case .u100: 100
        case .u40: 40
        case .oneML: 100
        }
    }

    var markUnit: String {
        switch self {
        case .u100, .u40: "units"
        case .oneML: "0.01 mL marks"
        }
    }
}

private struct PeptideDosageResult {
    let concentrationMGPerML: Double
    let concentrationMCGPerML: Double
    let drawVolumeML: Double
    let drawVolumeUL: Double
    let syringeMarks: Double
    let syringeType: PeptideSyringeType

    init?(
        vialQuantity: Double?,
        vialUnit: PeptideMassUnit,
        diluentVolumeML: Double?,
        targetDose: Double?,
        targetDoseUnit: PeptideMassUnit,
        syringeType: PeptideSyringeType
    ) {
        guard
            let vialQuantity,
            let diluentVolumeML,
            let targetDose,
            vialQuantity > 0,
            diluentVolumeML > 0,
            targetDose > 0
        else {
            return nil
        }

        let vialMG = vialUnit.milligrams(from: vialQuantity)
        let doseMG = targetDoseUnit.milligrams(from: targetDose)
        let concentration = vialMG / diluentVolumeML

        guard concentration > 0 else {
            return nil
        }

        let drawML = doseMG / concentration

        self.concentrationMGPerML = concentration
        self.concentrationMCGPerML = concentration * 1_000
        self.drawVolumeML = drawML
        self.drawVolumeUL = drawML * 1_000
        self.syringeMarks = drawML * syringeType.unitsPerML
        self.syringeType = syringeType
    }
}

private struct PeptideCalculatorMetric: Identifiable {
    let id = UUID()
    let title: String
    let value: String
    let unit: String
}

private struct PeptideSequenceResult {
    var residues: [PeptideResidue] = []
    var molecularWeight: Double = 0
    var isoelectricPoint: Double = 0
    var netCharge: Double = 0
    var gravyScore: Double = 0
    var message: String?

    var hydropathyLabel: String {
        gravyScore >= 0 ? "hydrophobic" : "hydrophilic"
    }
}

private enum PeptideSequenceAnalyzer {
    static func analyze(_ input: String, at phValue: Double) -> PeptideSequenceResult {
        let parseResult = parse(input)

        switch parseResult {
        case .failure(let message):
            return PeptideSequenceResult(message: message)
        case .success(let residues):
            guard !residues.isEmpty else {
                return PeptideSequenceResult(message: "Enter a one-letter or three-letter amino acid sequence.")
            }

            let molecularWeight = residues.reduce(18.01528) { $0 + $1.residueMass }
            let gravy = residues.reduce(0) { $0 + $1.hydropathy } / Double(residues.count)
            let netCharge = charge(for: residues, at: phValue)
            let pI = isoelectricPoint(for: residues)

            return PeptideSequenceResult(
                residues: residues,
                molecularWeight: molecularWeight,
                isoelectricPoint: pI,
                netCharge: netCharge,
                gravyScore: gravy,
                message: nil
            )
        }
    }

    private static func parse(_ input: String) -> PeptideSequenceParseResult {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .success([])
        }

        let tokens = trimmed
            .uppercased()
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { !$0.isEmpty }

        if tokens.count > 1 {
            var residues: [PeptideResidue] = []

            for token in tokens {
                if let residue = PeptideResidue.oneLetterMap[token] ?? PeptideResidue.threeLetterMap[token] {
                    residues.append(residue)
                } else {
                    return .failure("Unknown amino acid token: \(token).")
                }
            }

            return .success(residues)
        }

        let letters = trimmed
            .uppercased()
            .filter { $0.isLetter }

        var residues: [PeptideResidue] = []
        for letter in letters {
            let key = String(letter)
            guard let residue = PeptideResidue.oneLetterMap[key] else {
                return .failure("Unknown amino acid code: \(key).")
            }
            residues.append(residue)
        }

        return .success(residues)
    }

    private static func isoelectricPoint(for residues: [PeptideResidue]) -> Double {
        var low = 0.0
        var high = 14.0

        for _ in 0..<60 {
            let mid = (low + high) / 2
            if charge(for: residues, at: mid) > 0 {
                low = mid
            } else {
                high = mid
            }
        }

        return (low + high) / 2
    }

    private static func charge(for residues: [PeptideResidue], at phValue: Double) -> Double {
        guard !residues.isEmpty else {
            return 0
        }

        var total = positiveCharge(pKa: 9.69, ph: phValue)
        total -= negativeCharge(pKa: 2.34, ph: phValue)

        for residue in residues {
            switch residue.code {
            case "D":
                total -= negativeCharge(pKa: 3.65, ph: phValue)
            case "E":
                total -= negativeCharge(pKa: 4.25, ph: phValue)
            case "C":
                total -= negativeCharge(pKa: 8.18, ph: phValue)
            case "Y":
                total -= negativeCharge(pKa: 10.07, ph: phValue)
            case "H":
                total += positiveCharge(pKa: 6.00, ph: phValue)
            case "K":
                total += positiveCharge(pKa: 10.53, ph: phValue)
            case "R":
                total += positiveCharge(pKa: 12.48, ph: phValue)
            default:
                break
            }
        }

        return total
    }

    private static func positiveCharge(pKa: Double, ph: Double) -> Double {
        1 / (1 + pow(10, ph - pKa))
    }

    private static func negativeCharge(pKa: Double, ph: Double) -> Double {
        1 / (1 + pow(10, pKa - ph))
    }
}

private enum PeptideSequenceParseResult {
    case success([PeptideResidue])
    case failure(String)
}

private struct PeptideResidue {
    let code: String
    let threeLetterCode: String
    let residueMass: Double
    let hydropathy: Double

    static let all: [PeptideResidue] = [
        PeptideResidue(code: "A", threeLetterCode: "ALA", residueMass: 71.0788, hydropathy: 1.8),
        PeptideResidue(code: "R", threeLetterCode: "ARG", residueMass: 156.1875, hydropathy: -4.5),
        PeptideResidue(code: "N", threeLetterCode: "ASN", residueMass: 114.1038, hydropathy: -3.5),
        PeptideResidue(code: "D", threeLetterCode: "ASP", residueMass: 115.0886, hydropathy: -3.5),
        PeptideResidue(code: "C", threeLetterCode: "CYS", residueMass: 103.1388, hydropathy: 2.5),
        PeptideResidue(code: "E", threeLetterCode: "GLU", residueMass: 129.1155, hydropathy: -3.5),
        PeptideResidue(code: "Q", threeLetterCode: "GLN", residueMass: 128.1307, hydropathy: -3.5),
        PeptideResidue(code: "G", threeLetterCode: "GLY", residueMass: 57.0519, hydropathy: -0.4),
        PeptideResidue(code: "H", threeLetterCode: "HIS", residueMass: 137.1411, hydropathy: -3.2),
        PeptideResidue(code: "I", threeLetterCode: "ILE", residueMass: 113.1594, hydropathy: 4.5),
        PeptideResidue(code: "L", threeLetterCode: "LEU", residueMass: 113.1594, hydropathy: 3.8),
        PeptideResidue(code: "K", threeLetterCode: "LYS", residueMass: 128.1741, hydropathy: -3.9),
        PeptideResidue(code: "M", threeLetterCode: "MET", residueMass: 131.1926, hydropathy: 1.9),
        PeptideResidue(code: "F", threeLetterCode: "PHE", residueMass: 147.1766, hydropathy: 2.8),
        PeptideResidue(code: "P", threeLetterCode: "PRO", residueMass: 97.1167, hydropathy: -1.6),
        PeptideResidue(code: "S", threeLetterCode: "SER", residueMass: 87.0782, hydropathy: -0.8),
        PeptideResidue(code: "T", threeLetterCode: "THR", residueMass: 101.1051, hydropathy: -0.7),
        PeptideResidue(code: "W", threeLetterCode: "TRP", residueMass: 186.2132, hydropathy: -0.9),
        PeptideResidue(code: "Y", threeLetterCode: "TYR", residueMass: 163.1760, hydropathy: -1.3),
        PeptideResidue(code: "V", threeLetterCode: "VAL", residueMass: 99.1326, hydropathy: 4.2)
    ]

    static let oneLetterMap = Dictionary(uniqueKeysWithValues: all.map { ($0.code, $0) })
    static let threeLetterMap = Dictionary(uniqueKeysWithValues: all.map { ($0.threeLetterCode, $0) })
}

private extension Double {
    func formattedPeptide(maxFractionDigits: Int) -> String {
        formatted(
            .number
                .precision(.fractionLength(0...maxFractionDigits))
                .rounded(rule: .toNearestOrAwayFromZero)
        )
    }
}

#Preview {
    NavigationStack {
        PeptideCalculatorView()
    }
}
