import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Tutti gli errori gestiti dall'applicazione, con messaggi in italiano per l'utente.
public enum YarisFuelError: Error, Equatable, LocalizedError {
    /// Nessuna connessione Internet.
    case offline
    /// Il server non ha risposto in tempo.
    case timeout
    /// Altro errore di rete.
    case network(String)
    /// Risposta HTTP non riuscita dal server MIMIT.
    case server(statusCode: Int)
    /// Risposta MIMIT illeggibile o in un formato inatteso.
    case invalidResponse
    /// La stazione non è stata trovata nei dati MIMIT.
    case stationNotFound
    /// I dati ricevuti appartengono a un'altra stazione: il prezzo NON viene usato.
    case stationMismatch(String)
    /// La stazione non ha comunicato un prezzo Benzina self-service.
    case selfPetrolPriceMissing
    /// Prezzo fuori dall'intervallo plausibile: scartato.
    case implausiblePrice(Double)
    /// Calibrazione non valida.
    case invalidCalibration(String)
    /// Errore di lettura/scrittura dei dati locali.
    case persistence(String)

    public var errorDescription: String? {
        switch self {
        case .offline:
            return "Nessuna connessione a Internet."
        case .timeout:
            return "Il server MIMIT non ha risposto in tempo."
        case .network(let detail):
            return "Errore di rete: \(detail)"
        case .server(let code):
            return "Il server MIMIT ha risposto con un errore (HTTP \(code))."
        case .invalidResponse:
            return "I dati MIMIT ricevuti non sono leggibili."
        case .stationNotFound:
            return "La stazione ENI di Via Vittorio Veneto 35/A non è stata trovata nei dati MIMIT."
        case .stationMismatch(let address):
            return "I dati MIMIT ricevuti si riferiscono a un'altra stazione (\(address)). Prezzo scartato."
        case .selfPetrolPriceMissing:
            return "La stazione non ha comunicato un prezzo per la Benzina self-service."
        case .implausiblePrice(let value):
            return "Prezzo ricevuto non plausibile (\(value) €/L). Scartato."
        case .invalidCalibration(let detail):
            return detail
        case .persistence(let detail):
            return "Impossibile salvare i dati: \(detail)"
        }
    }

    /// Errori di trasporto/server per cui ha senso provare la fonte ufficiale secondaria (open data CSV).
    /// Per gli errori "di contenuto" (stazione diversa, prezzo self mancante) NON si cerca un'altra fonte.
    public var allowsSecondarySource: Bool {
        switch self {
        case .timeout, .network, .server, .invalidResponse: return true
        default: return false
        }
    }

    /// Converte un errore di sistema in un errore dell'app.
    public static func from(_ error: Error) -> YarisFuelError {
        if let own = error as? YarisFuelError { return own }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
                return .offline
            case .timedOut:
                return .timeout
            case .cannotFindHost, .dnsLookupFailed, .cannotConnectToHost:
                return .network("server MIMIT non raggiungibile")
            default:
                return .network(urlError.localizedDescription)
            }
        }
        return .network(error.localizedDescription)
    }
}
