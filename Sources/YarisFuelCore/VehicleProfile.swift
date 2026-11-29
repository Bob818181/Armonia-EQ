import Foundation

/// Dati fissi dell'unica automobile gestita dall'applicazione.
///
/// Yaris Fuel è dedicata esclusivamente a una Toyota Yaris Hybrid 2017 Active
/// (benzina, serbatoio nominale ~36 L). Questi valori non sono modificabili
/// dall'utente: ciò che varia nel tempo (consumo, autonomia a pieno) vive in
/// `Calibration`.
public enum VehicleProfile {
    public static let displayName = "Toyota Yaris Hybrid 2017 · Active"

    /// Capacità nominale del serbatoio, in litri (valore indicativo del costruttore).
    public static let nominalTankLiters: Double = 36.0

    /// Carburante: benzina normale (non diesel, non premium).
    public static let fuelDisplayName = "Benzina"
}

/// Identità della stazione di servizio di riferimento.
///
/// L'ID MIMIT (53409) è stato verificato il 29/11/2026 sull'Osservatorio
/// prezzi carburanti: "FUEL STATION di De Curtis Mauro & C. S.A.S.",
/// bandiera AgipEni, "VIA VITTORIO VENETO 35/A - 39100 BOLZANO (BZ)".
///
/// L'ID da solo non basta: a ogni lettura l'app controlla anche indirizzo,
/// località e bandiera. Se non corrispondono, il prezzo NON viene usato e
/// l'app prova a ritrovare la stazione nei dintorni delle coordinate note.
public enum StationIdentity {
    public static let defaultStationId = 53409

    public static let displayName = "ENI / Enilive"
    public static let displayAddress = "Via Vittorio Veneto 35/A, Bolzano"

    /// Frammenti che devono comparire nell'indirizzo normalizzato (maiuscolo, senza punteggiatura).
    public static let requiredAddressFragments = ["VITTORIO VENETO 35", "BOLZANO"]

    /// Almeno una di queste parole deve comparire nella bandiera ("AgipEni", "Eni", "Enilive"...).
    public static let brandKeywords = ["ENI", "AGIP"]

    /// Coordinate dell'impianto secondo MIMIT, usate solo per ritrovarlo se l'ID cambia.
    public static let latitude = 46.50296514419775
    public static let longitude = 11.327220797538757

    /// Verifica che i dati anagrafici restituiti da MIMIT corrispondano alla stazione voluta.
    public static func matches(address: String?, brand: String?) -> Bool {
        guard let address = address, let brand = brand else { return false }
        // Spazi ai bordi: "35" non deve corrispondere a "350".
        let normalizedAddress = " " + TextNormalizer.normalize(address) + " "
        let normalizedBrand = TextNormalizer.normalize(brand).replacingOccurrences(of: " ", with: "")
        let addressOK = requiredAddressFragments.allSatisfy { normalizedAddress.contains(" " + $0 + " ") }
        let brandOK = brandKeywords.contains { normalizedBrand.contains($0) }
        return addressOK && brandOK
    }
}

/// Normalizzazione del testo per confronti robusti (maiuscolo, senza accenti e punteggiatura).
public enum TextNormalizer {
    public static func normalize(_ text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "it_IT"))
            .uppercased()
        var result = ""
        var lastWasSpace = true
        for scalar in folded.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                result.unicodeScalars.append(scalar)
                lastWasSpace = false
            } else if !lastWasSpace {
                result.append(" ")
                lastWasSpace = true
            }
        }
        return result.trimmingCharacters(in: .whitespaces)
    }
}
