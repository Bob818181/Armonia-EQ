import Foundation

/// Formattazione e lettura dei numeri in stile italiano (virgola decimale).
public enum ItalianFormat {
    public static let locale = Locale(identifier: "it_IT")

    /// Arrotondamento "scolastico" (0,005 → 0,01), usato per tutti i valori mostrati.
    public static func rounded(_ value: Double, fractionDigits: Int) -> Double {
        let factor = pow(10.0, Double(fractionDigits))
        return (value * factor).rounded(.toNearestOrAwayFromZero) / factor
    }

    public static func number(_ value: Double, fractionDigits: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false   // importi sempre < 1000: formato identico su ogni versione di macOS
        formatter.minimumFractionDigits = fractionDigits
        formatter.maximumFractionDigits = fractionDigits
        formatter.roundingMode = .halfUp
        let value = rounded(value, fractionDigits: fractionDigits)
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.\(fractionDigits)f", value)
    }

    /// "1,925 €/L"
    public static func pricePerLiter(_ value: Double) -> String { number(value, fractionDigits: 3) + " €/L" }
    /// "27,75 L"
    public static func liters(_ value: Double) -> String { number(value, fractionDigits: 2) + " L" }
    /// "53,41 €"
    public static func euro(_ value: Double) -> String { number(value, fractionDigits: 2) + " €" }
    /// "4,885 L/100 km"
    public static func consumption(_ value: Double) -> String { number(value, fractionDigits: 3) + " L/100 km" }
    /// "613 km"
    public static func kilometers(_ value: Int) -> String { number(Double(value), fractionDigits: 0) + " km" }

    /// "27/11/2026 07:13" nel fuso orario del Mac.
    public static func dateTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = "dd/MM/yyyy HH:mm"
        return formatter.string(from: date)
    }

    /// "28/11/2026"
    public static func date(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = "dd/MM/yyyy"
        return formatter.string(from: date)
    }

    /// Legge un numero intero non negativo composto solo da cifre ("45"). Restituisce nil altrimenti.
    public static func parseNonNegativeInteger(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 6,
              trimmed.unicodeScalars.allSatisfy({ $0.value >= 48 && $0.value <= 57 }) else { return nil }
        return Int(trimmed)
    }

    /// Legge un decimale accettando sia la virgola sia il punto ("24,260" o "24.260" → 24,26).
    /// Un solo separatore è ammesso ed è sempre interpretato come separatore decimale.
    public static func parseDecimal(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard !trimmed.isEmpty,
              trimmed.filter({ $0 == "." }).count <= 1,
              trimmed.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
              let value = Double(trimmed), value.isFinite else { return nil }
        return value
    }
}
