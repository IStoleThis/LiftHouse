import Foundation

/// Display units. Everything is stored in kilograms / centimeters internally.
enum UnitSystem: String, Codable, CaseIterable, Identifiable {
    case imperial
    case metric

    var id: String { rawValue }
    var title: String { self == .imperial ? "lb / ft-in" : "kg / cm" }
    var weightUnit: String { self == .imperial ? "lb" : "kg" }
}

enum Units {
    static let kgPerLb = 0.45359237
    static let cmPerInch = 2.54

    // MARK: Weight

    static func displayWeight(_ kg: Double, _ system: UnitSystem) -> Double {
        system == .imperial ? kg / kgPerLb : kg
    }

    static func kilograms(fromDisplay value: Double, _ system: UnitSystem) -> Double {
        system == .imperial ? value * kgPerLb : value
    }

    /// Smallest total change standard plates allow (a pair of the smallest plates).
    static func plateIncrement(_ system: UnitSystem) -> Double {
        system == .imperial ? 5 : 2.5
    }

    /// Rounds a barbell load to what plates allow, never below the empty bar.
    static func roundBarbell(_ kg: Double, barKg: Double, system: UnitSystem) -> Double {
        let increment = plateIncrement(system)
        let bar = displayWeight(barKg, system)
        var value = (displayWeight(kg, system) / increment).rounded() * increment
        if value < bar { value = bar }
        return kilograms(fromDisplay: value, system)
    }

    /// Rounds a display value (lb or kg) to a whole plate increment.
    static func roundDisplay(_ kg: Double, system: UnitSystem) -> Double {
        let increment = plateIncrement(system)
        return (displayWeight(kg, system) / increment).rounded() * increment
    }

    static func formatWeight(_ kg: Double, _ system: UnitSystem) -> String {
        let value = displayWeight(kg, system)
        return "\(formatNumber(value, maxFractionDigits: system == .imperial ? 0 : 1)) \(system.weightUnit)"
    }

    /// Weight for a body-weight display, one decimal place.
    static func formatBodyWeight(_ kg: Double, _ system: UnitSystem) -> String {
        "\(formatNumber(displayWeight(kg, system), maxFractionDigits: 1)) \(system.weightUnit)"
    }

    /// Plates for ONE side of the bar, heaviest first, in display units.
    static func platesPerSide(totalKg: Double, barKg: Double, system: UnitSystem) -> [Double] {
        let available: [Double] = system == .imperial
            ? [45, 35, 25, 10, 5, 2.5]
            : [25, 20, 15, 10, 5, 2.5, 1.25]
        var perSide = (displayWeight(totalKg, system) - displayWeight(barKg, system)) / 2
        var result: [Double] = []
        for plate in available {
            while perSide >= plate - 0.01 {
                result.append(plate)
                perSide -= plate
            }
        }
        return result
    }

    static func plateDescription(totalKg: Double, barKg: Double, system: UnitSystem) -> String {
        let plates = platesPerSide(totalKg: totalKg, barKg: barKg, system: system)
        if plates.isEmpty { return "Empty bar" }
        let list = plates.map { formatNumber($0, maxFractionDigits: 2) }.joined(separator: " + ")
        return "\(list) per side"
    }

    // MARK: Height

    static func formatHeight(_ cm: Double, _ system: UnitSystem) -> String {
        if system == .metric { return "\(Int(cm.rounded())) cm" }
        let totalInches = Int((cm / cmPerInch).rounded())
        return "\(totalInches / 12)′ \(totalInches % 12)″"
    }

    static func feetAndInches(_ cm: Double) -> (feet: Int, inches: Int) {
        let totalInches = Int((cm / cmPerInch).rounded())
        return (totalInches / 12, totalInches % 12)
    }

    static func centimeters(feet: Int, inches: Int) -> Double {
        Double(feet * 12 + inches) * cmPerInch
    }

    // MARK: Numbers & money

    static func formatNumber(_ value: Double, maxFractionDigits: Int) -> String {
        guard value.isFinite, abs(value) < 1_000_000_000 else { return "–" }
        let factor = pow(10.0, Double(maxFractionDigits))
        let rounded = (value * factor).rounded() / factor
        if rounded == rounded.rounded() {
            return String(Int(rounded))
        }
        var text = String(format: "%.\(maxFractionDigits)f", rounded)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    static func money(_ value: Double) -> String {
        String(format: "$%.2f", value)
    }

    static func moneyRounded(_ value: Double) -> String {
        "$" + String(Int(value.rounded()))
    }

    static func grouped(_ value: Int) -> String {
        let digits = String(abs(value))
        var out = ""
        for (index, char) in digits.reversed().enumerated() {
            if index > 0 && index % 3 == 0 { out.append(",") }
            out.append(char)
        }
        return (value < 0 ? "-" : "") + String(out.reversed())
    }
}
