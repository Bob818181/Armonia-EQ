import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - Trasporto HTTP (astratto per poterlo simulare nei test)

public struct HTTPResponse {
    public let statusCode: Int
    public let data: Data
    public init(statusCode: Int, data: Data) {
        self.statusCode = statusCode
        self.data = data
    }
}

public protocol HTTPClient {
    func send(_ request: URLRequest) async throws -> HTTPResponse
}

/// Client reale basato su URLSession (compatibile macOS 12: API a completion avvolta in async).
public final class URLSessionHTTPClient: HTTPClient {
    private let session: URLSession

    public init(requestTimeout: TimeInterval = 15, resourceTimeout: TimeInterval = 90) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = requestTimeout
        config.timeoutIntervalForResource = resourceTimeout
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        session = URLSession(configuration: config)
    }

    public func send(_ request: URLRequest) async throws -> HTTPResponse {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<HTTPResponse, Error>) in
            let task = session.dataTask(with: request) { data, response, error in
                if let error = error {
                    continuation.resume(throwing: YarisFuelError.from(error))
                    return
                }
                guard let http = response as? HTTPURLResponse else {
                    continuation.resume(throwing: YarisFuelError.invalidResponse)
                    return
                }
                continuation.resume(returning: HTTPResponse(statusCode: http.statusCode, data: data ?? Data()))
            }
            task.resume()
        }
    }
}

// MARK: - Servizio prezzi MIMIT

/// Recupera il prezzo della Benzina self-service della stazione ENI di Via Vittorio Veneto 35/A (Bolzano)
/// esclusivamente da fonti ufficiali del Ministero delle Imprese e del Made in Italy.
///
/// 1. Fonte primaria: Osservatorio prezzi carburanti (carburanti.mise.gov.it), scheda dell'impianto
///    `GET /ospzApi/registry/servicearea/{id}`. Restituisce indirizzo, bandiera e, per ogni carburante,
///    prezzo, flag `isSelf` e data di comunicazione. Si usa solo la voce "Benzina" con `isSelf == true`.
/// 2. Se l'ID non esiste più o non corrisponde all'indirizzo, la stazione viene cercata attorno alle sue
///    coordinate (`POST /ospzApi/search/zone`) e riconosciuta per indirizzo + bandiera.
/// 3. Solo se il server primario non risponde (errore di rete/server), si prova il file open data
///    ufficiale `prezzo_alle_8.csv` (prezzi in vigore alle 8:00 del giorno di pubblicazione).
///
/// Nessun prezzo medio, nessuna fonte non ufficiale, nessun valore inventato: se tutto fallisce
/// viene lanciato un errore e l'interfaccia mostra l'ultimo prezzo salvato come NON aggiornato.
public final class MimitPriceService {
    public static let apiBaseURL = URL(string: "https://carburanti.mise.gov.it/ospzApi/")!
    public static let openDataPricesURL = URL(string: "https://www.mimit.gov.it/images/exportCSV/prezzo_alle_8.csv")!

    private let http: HTTPClient
    private let now: () -> Date

    public init(http: HTTPClient = URLSessionHTTPClient(), now: @escaping () -> Date = Date.init) {
        self.http = http
        self.now = now
    }

    public func fetchSelfPetrolPrice(stationId: Int) async throws -> FuelPrice {
        do {
            return try await fetchFromOsservaprezzi(stationId: stationId)
        } catch {
            let primary = YarisFuelError.from(error)
            guard primary.allowsSecondarySource else { throw primary }
            do {
                return try await fetchFromOpenData(stationId: stationId)
            } catch {
                // Si riporta l'errore della fonte primaria, più significativo per l'utente.
                throw primary
            }
        }
    }

    // MARK: Fonte primaria

    func fetchFromOsservaprezzi(stationId: Int) async throws -> FuelPrice {
        var detail: ServiceAreaDetail
        do {
            detail = try await fetchServiceArea(id: stationId)
        } catch YarisFuelError.stationNotFound {
            detail = try await discoverStation()
        }
        if !StationIdentity.matches(address: detail.address, brand: detail.brand) {
            // L'ID potrebbe essere stato riassegnato: si cerca la stazione giusta per indirizzo.
            let found = try? await discoverStation()
            guard let confirmed = found else {
                throw YarisFuelError.stationMismatch(detail.address ?? "indirizzo sconosciuto")
            }
            detail = confirmed
        }
        return try MimitPriceService.extractSelfPetrolPrice(from: detail, fetchedAt: now())
    }

    func fetchServiceArea(id: Int) async throws -> ServiceAreaDetail {
        var request = URLRequest(url: MimitPriceService.apiBaseURL.appendingPathComponent("registry/servicearea/\(id)"))
        request.httpMethod = "GET"
        MimitPriceService.addCommonHeaders(&request)
        let response = try await http.send(request)
        if response.statusCode == 404 { throw YarisFuelError.stationNotFound }
        guard response.statusCode == 200 else { throw YarisFuelError.server(statusCode: response.statusCode) }
        let detail = try MimitPriceService.decodeServiceArea(response.data)
        guard detail.address != nil else { throw YarisFuelError.stationNotFound }
        return detail
    }

    /// Cerca gli impianti ENI entro 1 km dalle coordinate note e li riconosce per indirizzo.
    func discoverStation() async throws -> ServiceAreaDetail {
        var request = URLRequest(url: MimitPriceService.apiBaseURL.appendingPathComponent("search/zone"))
        request.httpMethod = "POST"
        MimitPriceService.addCommonHeaders(&request)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "points": [["lat": StationIdentity.latitude, "lng": StationIdentity.longitude]],
            "radius": 1,
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let response = try await http.send(request)
        guard response.statusCode == 200 else { throw YarisFuelError.server(statusCode: response.statusCode) }
        let zone: ZoneSearchResponse
        do {
            zone = try JSONDecoder().decode(ZoneSearchResponse.self, from: response.data)
        } catch {
            throw YarisFuelError.invalidResponse
        }
        let candidates = (zone.results ?? []).filter { result in
            let brand = TextNormalizer.normalize(result.brand ?? "").replacingOccurrences(of: " ", with: "")
            return StationIdentity.brandKeywords.contains { brand.contains($0) }
        }
        for candidate in candidates.prefix(8) {
            if let detail = try? await fetchServiceArea(id: candidate.id),
               StationIdentity.matches(address: detail.address, brand: detail.brand) {
                return detail
            }
        }
        throw YarisFuelError.stationNotFound
    }

    // MARK: Fonte secondaria (open data CSV)

    func fetchFromOpenData(stationId: Int) async throws -> FuelPrice {
        var request = URLRequest(url: MimitPriceService.openDataPricesURL)
        request.httpMethod = "GET"
        request.setValue("YarisFuel/1.0 (macOS)", forHTTPHeaderField: "User-Agent")
        let response = try await http.send(request)
        guard response.statusCode == 200 else { throw YarisFuelError.server(statusCode: response.statusCode) }
        let text = String(data: response.data, encoding: .utf8) ?? String(data: response.data, encoding: .isoLatin1) ?? ""
        let row = try MimitOpenDataParser.selfPetrolPrice(csv: text, stationId: stationId)
        guard FuelPrice.plausibleRange.contains(row.price) else { throw YarisFuelError.implausiblePrice(row.price) }
        return FuelPrice(pricePerLiter: row.price, stationId: stationId, stationAddress: nil,
                         communicatedAt: row.communicatedAt, fetchedAt: now(), source: .mimitOpenData)
    }

    // MARK: Parsing (statico, testabile)

    static func addCommonHeaders(_ request: inout URLRequest) {
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("YarisFuel/1.0 (macOS)", forHTTPHeaderField: "User-Agent")
    }

    public static func decodeServiceArea(_ data: Data) throws -> ServiceAreaDetail {
        do {
            return try JSONDecoder().decode(ServiceAreaDetail.self, from: data)
        } catch {
            throw YarisFuelError.invalidResponse
        }
    }

    /// Sceglie SOLO la voce "Benzina" self-service (esclusi servito, premium, diesel, ecc.).
    public static func extractSelfPetrolPrice(from detail: ServiceAreaDetail, fetchedAt: Date) throws -> FuelPrice {
        guard StationIdentity.matches(address: detail.address, brand: detail.brand) else {
            throw YarisFuelError.stationMismatch(detail.address ?? "indirizzo sconosciuto")
        }
        let selfPetrol = (detail.fuels ?? []).filter { fuel in
            fuel.isSelf == true && TextNormalizer.normalize(fuel.name ?? "") == "BENZINA" && fuel.price != nil
        }
        // Se per errore ci fossero più voci, si usa quella comunicata più di recente.
        let best = selfPetrol.max { a, b in
            (MimitDate.parse(a.insertDate ?? a.validityDate) ?? .distantPast) < (MimitDate.parse(b.insertDate ?? b.validityDate) ?? .distantPast)
        }
        guard let fuel = best, let price = fuel.price else { throw YarisFuelError.selfPetrolPriceMissing }
        guard FuelPrice.plausibleRange.contains(price) else { throw YarisFuelError.implausiblePrice(price) }
        return FuelPrice(pricePerLiter: price,
                         stationId: detail.id,
                         stationAddress: detail.address,
                         communicatedAt: MimitDate.parse(fuel.insertDate ?? fuel.validityDate),
                         fetchedAt: fetchedAt,
                         source: .mimitOsservaprezzi)
    }
}

// MARK: - Modelli JSON MIMIT (campi opzionali: si tollera l'aggiunta/rimozione di campi)

public struct ServiceAreaDetail: Decodable {
    public let id: Int
    public let name: String?
    public let address: String?
    public let brand: String?
    public let company: String?
    public let fuels: [ServiceAreaFuel]?
}

public struct ServiceAreaFuel: Decodable {
    public let price: Double?
    public let name: String?
    public let fuelId: Int?
    public let isSelf: Bool?
    public let insertDate: String?
    public let validityDate: String?
}

struct ZoneSearchResponse: Decodable {
    struct Result: Decodable {
        let id: Int
        let brand: String?
    }
    let success: Bool?
    let results: [Result]?
}

/// Date MIMIT: "2026-11-27T06:13:16Z" oppure "2026-11-28T07:52:54+01:00".
public enum MimitDate {
    public static func parse(_ text: String?) -> Date? {
        guard let text = text, !text.isEmpty else { return nil }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let date = plain.date(from: text) { return date }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text)
    }
}

// MARK: - Parser del file open data "prezzo_alle_8.csv"

/// Formato documentato da MIMIT: una riga di intestazione "Estrazione del …", poi l'header
/// `idImpianto|descCarburante|prezzo|isSelf|dtComu` (il separatore storico era ";", oggi "|":
/// entrambi sono accettati). `isSelf` vale 1 per self-service, 0 per servito.
public enum MimitOpenDataParser {
    public struct Row: Equatable {
        public let price: Double
        public let communicatedAt: Date?
    }

    public static func selfPetrolPrice(csv: String, stationId: Int) throws -> Row {
        var separator: Character = "|"
        var columns: [String: Int] = [:]
        var best: Row? = nil

        for rawLine in csv.split(whereSeparator: { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }) {
            let line = String(rawLine)
            if columns.isEmpty {
                // Cerca la riga di intestazione.
                guard line.range(of: "idImpianto", options: .caseInsensitive) != nil else { continue }
                separator = line.contains("|") ? "|" : ";"
                let names = line.split(separator: separator, omittingEmptySubsequences: false)
                    .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
                for (index, name) in names.enumerated() { columns[name] = index }
                guard columns["idimpianto"] != nil, columns["desccarburante"] != nil,
                      columns["prezzo"] != nil, columns["isself"] != nil else { throw YarisFuelError.invalidResponse }
                continue
            }
            guard line.hasPrefix("\(stationId)\(separator)") else { continue }
            let fields = line.split(separator: separator, omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            func field(_ key: String) -> String? {
                guard let index = columns[key], index < fields.count else { return nil }
                return fields[index]
            }
            guard Int(field("idimpianto") ?? "") == stationId,
                  TextNormalizer.normalize(field("desccarburante") ?? "") == "BENZINA",
                  let selfFlag = field("isself"), selfFlag == "1" || selfFlag.lowercased() == "true",
                  let price = ItalianFormat.parseDecimal(field("prezzo") ?? "") else { continue }
            let row = Row(price: price, communicatedAt: parseDate(field("dtcomu")))
            if best == nil || (row.communicatedAt ?? .distantPast) > (best?.communicatedAt ?? .distantPast) {
                best = row
            }
        }
        if columns.isEmpty { throw YarisFuelError.invalidResponse }
        guard let row = best else { throw YarisFuelError.selfPetrolPriceMissing }
        return row
    }

    /// "27/11/2026 07:13:16" (ora italiana).
    static func parseDate(_ text: String?) -> Date? {
        guard let text = text, !text.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Europe/Rome")
        for format in ["dd/MM/yyyy HH:mm:ss", "dd/MM/yyyy HH:mm", "yyyy-MM-dd HH:mm:ss"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return MimitDate.parse(text)
    }
}
