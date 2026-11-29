import Foundation

/// Prezzo della Benzina self-service della stazione di riferimento, come letto da MIMIT.
public struct FuelPrice: Codable, Equatable {
    public enum Source: String, Codable {
        /// API dell'Osservatorio prezzi carburanti MIMIT (carburanti.mise.gov.it) — fonte primaria.
        case mimitOsservaprezzi
        /// File open data MIMIT "prezzo_alle_8.csv" — fonte ufficiale secondaria.
        case mimitOpenData

        public var displayName: String {
            switch self {
            case .mimitOsservaprezzi: return "MIMIT · Osservatorio prezzi carburanti"
            case .mimitOpenData: return "MIMIT · open data (prezzi alle ore 8)"
            }
        }
    }

    /// Prezzo in €/L.
    public var pricePerLiter: Double
    /// ID impianto MIMIT.
    public var stationId: Int
    /// Indirizzo così come registrato da MIMIT (nil se la fonte non lo riporta).
    public var stationAddress: String?
    /// Data in cui il gestore ha comunicato il prezzo a MIMIT (nil se non disponibile).
    public var communicatedAt: Date?
    /// Momento in cui l'app ha letto il prezzo.
    public var fetchedAt: Date
    public var source: Source

    public init(pricePerLiter: Double, stationId: Int, stationAddress: String?, communicatedAt: Date?,
                fetchedAt: Date, source: Source) {
        self.pricePerLiter = pricePerLiter
        self.stationId = stationId
        self.stationAddress = stationAddress
        self.communicatedAt = communicatedAt
        self.fetchedAt = fetchedAt
        self.source = source
    }

    /// Intervallo plausibile per un prezzo della benzina in Italia; fuori da qui il dato viene scartato.
    public static let plausibleRange: ClosedRange<Double> = 0.80...3.50
}

/// Stato di affidabilità del prezzo mostrato.
public enum PriceFreshness: Equatable {
    /// Nessun prezzo disponibile (mai scaricato e nessun dato salvato).
    case unavailable
    /// Prezzo letto adesso da MIMIT e comunicato di recente.
    case current
    /// Prezzo letto adesso, ma il gestore lo ha comunicato da molto tempo.
    case oldCommunication(hours: Int)
    /// L'aggiornamento è fallito: si mostra l'ultimo prezzo salvato, NON aggiornato.
    case notUpdated

    public var isWarning: Bool {
        switch self {
        case .current: return false
        default: return true
        }
    }

    /// Valuta lo stato del prezzo.
    /// - Parameters:
    ///   - lastRefreshFailed: true se l'ultimo tentativo di aggiornamento in questa sessione è fallito
    ///     (o se nessun aggiornamento è ancora riuscito in questa sessione).
    public static func evaluate(price: FuelPrice?, lastRefreshFailed: Bool, now: Date, staleAfterHours: Int) -> PriceFreshness {
        guard let price = price else { return .unavailable }
        if lastRefreshFailed { return .notUpdated }
        if let communicated = price.communicatedAt {
            let hours = Int(now.timeIntervalSince(communicated) / 3600)
            if hours >= staleAfterHours { return .oldCommunication(hours: hours) }
        }
        return .current
    }
}
