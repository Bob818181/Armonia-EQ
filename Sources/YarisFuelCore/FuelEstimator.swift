import Foundation

/// Risultato di una stima di rifornimento.
public struct FuelEstimate: Equatable {
    /// Autonomia residua inserita dall'utente (km).
    public let remainingKm: Int
    /// Km di autonomia da "ricaricare": riferimento − residua.
    public let kmToFull: Int
    /// Litri stimati, valore non arrotondato.
    public let litersExact: Double
    /// Litri stimati, arrotondati a 2 decimali (valore mostrato).
    public let liters: Double
    /// Prezzo al litro usato (nil se nessun prezzo è disponibile).
    public let pricePerLiter: Double?
    /// Costo, arrotondato a 2 decimali (nil se nessun prezzo è disponibile).
    public let cost: Double?
    /// La stima supera la capacità nominale del serbatoio (36 L): calibrazione da verificare.
    public let exceedsNominalTank: Bool
}

/// Esito del calcolo per il valore attualmente inserito.
public enum EstimateOutcome: Equatable {
    /// Campo vuoto.
    case awaitingInput
    /// Testo non valido (non è un numero intero di km).
    case invalidInput(String)
    /// Autonomia superiore al riferimento: con la calibrazione corrente la stima non è applicabile.
    case notApplicable(remainingKm: Int, referenceKm: Int)
    case estimate(FuelEstimate)
}

/// Motore di calcolo. Funzioni pure, senza stato: facili da testare.
///
///     Litri = (Autonomia di riferimento − Autonomia attuale) × Consumo / 100
///     Costo = Litri × Prezzo ENI self
///
/// Il costo è calcolato dai litri NON arrotondati e poi arrotondato al centesimo,
/// per evitare un doppio arrotondamento.
public enum FuelEstimator {
    public static func outcome(forInput text: String, calibration: Calibration, pricePerLiter: Double?) -> EstimateOutcome {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .awaitingInput }
        guard let km = ItalianFormat.parseNonNegativeInteger(trimmed) else {
            return .invalidInput("Inserisci un numero intero di chilometri (es. 45).")
        }
        return outcome(remainingKm: km, calibration: calibration, pricePerLiter: pricePerLiter)
    }

    public static func outcome(remainingKm: Int, calibration: Calibration, pricePerLiter: Double?) -> EstimateOutcome {
        guard remainingKm >= 0 else {
            return .invalidInput("L'autonomia non può essere negativa.")
        }
        guard remainingKm <= calibration.referenceFullRangeKm else {
            return .notApplicable(remainingKm: remainingKm, referenceKm: calibration.referenceFullRangeKm)
        }
        let kmToFull = calibration.referenceFullRangeKm - remainingKm
        let litersExact = Double(kmToFull) * calibration.consumptionLitersPer100Km / 100
        var cost: Double? = nil
        var usedPrice: Double? = nil
        if let price = pricePerLiter, price.isFinite, price > 0 {
            usedPrice = price
            cost = ItalianFormat.rounded(litersExact * price, fractionDigits: 2)
        }
        return .estimate(FuelEstimate(remainingKm: remainingKm,
                                      kmToFull: kmToFull,
                                      litersExact: litersExact,
                                      liters: ItalianFormat.rounded(litersExact, fractionDigits: 2),
                                      pricePerLiter: usedPrice,
                                      cost: cost,
                                      exceedsNominalTank: litersExact > VehicleProfile.nominalTankLiters))
    }
}
