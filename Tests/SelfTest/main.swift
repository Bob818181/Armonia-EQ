// Test automatici di Yaris Fuel.
// Non richiedono XCTest (assente con i soli Command Line Tools): vengono compilati insieme
// ai sorgenti di YarisFuelCore ed eseguiti da build.sh prima di creare l'app.
// Se un test fallisce, il programma termina con codice 1 e la build si interrompe.

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(YarisFuelCore)
import YarisFuelCore
#endif

var passed = 0
var failed = 0

func check(_ condition: Bool, _ name: String, file: String = #file, line: Int = #line) {
    if condition {
        passed += 1
        print("  ✓ \(name)")
    } else {
        failed += 1
        print("  ✗ FALLITO: \(name)  (\((file as NSString).lastPathComponent):\(line))")
    }
}

func near(_ a: Double?, _ b: Double, _ tolerance: Double = 1e-9) -> Bool {
    guard let a = a else { return false }
    return abs(a - b) <= tolerance
}

func estimate(_ outcome: EstimateOutcome) -> FuelEstimate? {
    if case .estimate(let e) = outcome { return e }
    return nil
}

let calibration = Calibration.initial
let eniPrice = 1.925

// MARK: - 1. Calibrazione iniziale

print("Calibrazione iniziale")
check(near(Calibration.initialFillUps[0].consumptionLitersPer100Km, 4.852, 1e-9), "Rifornimento 1: 24,260 / 500 × 100 = 4,852 L/100 km")
check(near(Calibration.initialFillUps[1].consumptionLitersPer100Km, 25.370 / 516 * 100), "Rifornimento 2: 25,370 / 516 × 100 ≈ 4,917 L/100 km")
check(ItalianFormat.number(Calibration.initialFillUps[1].consumptionLitersPer100Km, fractionDigits: 3) == "4,917", "Rifornimento 2 mostrato come 4,917")
check(near(calibration.consumptionLitersPer100Km, 49.63 / 1016 * 100, 1e-12), "Media ponderata (24,260 + 25,370) / (500 + 516) × 100")
check(ItalianFormat.consumption(calibration.consumptionLitersPer100Km) == "4,885 L/100 km", "Consumo mostrato: 4,885 L/100 km")
check(calibration.referenceFullRangeKm == 613, "Autonomia di riferimento iniziale: 613 km")
check((try? calibration.validate()) != nil, "Calibrazione iniziale valida")

// MARK: - 2. Casi obbligatori (prezzo 1,925 €/L)

print("Calcolo litri e costo (prezzo 1,925 €/L)")
// Valori attesi calcolati indipendentemente: litri = (613 − km) × 4,88484… / 100; costo = litri esatti × prezzo.
let expected: [(km: Int, liters: Double, cost: Double, litersText: String, costText: String)] = [
    (45, 27.75, 53.41, "27,75 L", "53,41 €"),
    (97, 25.21, 48.52, "25,21 L", "48,52 €"),
    (130, 23.59, 45.42, "23,59 L", "45,42 €"),
    (200, 20.17, 38.84, "20,17 L", "38,84 €"),
]
for item in expected {
    let e = estimate(FuelEstimator.outcome(forInput: String(item.km), calibration: calibration, pricePerLiter: eniPrice))
    check(e != nil, "\(item.km) km: stima disponibile")
    check(e?.kmToFull == 613 - item.km, "\(item.km) km: km da recuperare = \(613 - item.km)")
    check(near(e?.litersExact, Double(613 - item.km) * 49.63 / 1016, 1e-12), "\(item.km) km: litri esatti corretti")
    check(near(e?.liters, item.liters), "\(item.km) km: \(item.litersText)")
    check(near(e?.cost, item.cost), "\(item.km) km: \(item.costText)")
    check(e.map { ItalianFormat.liters($0.liters) } == item.litersText, "\(item.km) km: testo litri '\(item.litersText)'")
    check(e?.cost.map { ItalianFormat.euro($0) } == item.costText, "\(item.km) km: testo costo '\(item.costText)'")
    check(e?.exceedsNominalTank == false, "\(item.km) km: entro i 36 L del serbatoio")
}

// MARK: - 3. Prezzo modificato

print("Prezzo benzina modificato")
let changed = estimate(FuelEstimator.outcome(remainingKm: 45, calibration: calibration, pricePerLiter: 1.999))
check(near(changed?.liters, 27.75), "45 km a 1,999 €/L: litri invariati (27,75 L)")
check(near(changed?.cost, 55.46), "45 km a 1,999 €/L: 55,46 €")
check(near(changed?.pricePerLiter, 1.999), "Prezzo usato nel calcolo = 1,999")
let noPrice = estimate(FuelEstimator.outcome(remainingKm: 45, calibration: calibration, pricePerLiter: nil))
check(noPrice?.cost == nil && near(noPrice?.liters, 27.75), "Senza prezzo: litri mostrati, costo assente (mai inventato)")

// MARK: - 4. Input non validi / non applicabili

print("Validazione autonomia")
check(FuelEstimator.outcome(forInput: "", calibration: calibration, pricePerLiter: eniPrice) == .awaitingInput, "Campo vuoto → in attesa")
check(FuelEstimator.outcome(forInput: "  ", calibration: calibration, pricePerLiter: eniPrice) == .awaitingInput, "Solo spazi → in attesa")
for bad in ["abc", "-5", "45,5", "45.5", "4 5", "1e3", "١٢"] {
    if case .invalidInput = FuelEstimator.outcome(forInput: bad, calibration: calibration, pricePerLiter: eniPrice) {
        check(true, "'\(bad)' rifiutato")
    } else {
        check(false, "'\(bad)' rifiutato")
    }
}
check(FuelEstimator.outcome(forInput: "650", calibration: calibration, pricePerLiter: eniPrice) == .notApplicable(remainingKm: 650, referenceKm: 613), "650 km > 613 → stima non applicabile")
check(estimate(FuelEstimator.outcome(forInput: "613", calibration: calibration, pricePerLiter: eniPrice))?.cost == 0, "613 km = pieno → 0,00 €")
check(near(estimate(FuelEstimator.outcome(forInput: "0", calibration: calibration, pricePerLiter: eniPrice))?.liters, 29.94), "0 km → 29,94 L")
check(near(estimate(FuelEstimator.outcome(forInput: " 45 ", calibration: calibration, pricePerLiter: eniPrice))?.liters, 27.75), "' 45 ' con spazi accettato")

// MARK: - 5. Ricalibrazione

print("Ricalibrazione")
do {
    let recal = try calibration.addingFillUp(rangeBeforeKm: 100, litersAdded: 25.0, rangeAfterKm: 620)
    check(near(recal.consumptionLitersPer100Km, (49.63 + 25.0) / (1016 + 520) * 100, 1e-12), "Nuovo pieno: media ponderata aggiornata (4,859)")
    check(recal.referenceFullRangeKm == 620, "Nuovo riferimento: 620 km")
    check(recal.method == .fillUpRecalibration, "Metodo: ricalibrazione")
} catch {
    check(false, "Ricalibrazione valida non deve fallire: \(error)")
}
check((try? calibration.addingFillUp(rangeBeforeKm: 300, litersAdded: 20, rangeAfterKm: 200)) == nil, "Autonomia dopo < prima → rifiutato")
check((try? calibration.addingFillUp(rangeBeforeKm: 100, litersAdded: 60, rangeAfterKm: 600)) == nil, "60 L (> serbatoio) → rifiutato")
check((try? calibration.addingFillUp(rangeBeforeKm: 100, litersAdded: 2, rangeAfterKm: 600)) == nil, "Consumo implausibile (0,4 L/100) → rifiutato")
do {
    let manual = try calibration.manuallySet(consumptionLitersPer100Km: 5.1, referenceFullRangeKm: 600)
    check(near(manual.consumptionLitersPer100Km, 5.1) && manual.referenceFullRangeKm == 600, "Modifica manuale applicata")
    check(near(manual.accumulatedRangeKm, 1016), "Modifica manuale: peso in km conservato")
} catch {
    check(false, "Modifica manuale valida non deve fallire")
}
check((try? calibration.manuallySet(consumptionLitersPer100Km: 0.5, referenceFullRangeKm: 600)) == nil, "Consumo 0,5 → rifiutato")
check((try? calibration.manuallySet(consumptionLitersPer100Km: 4.9, referenceFullRangeKm: 50)) == nil, "Riferimento 50 km → rifiutato")

// MARK: - 6. Persistenza e riavvio

print("Persistenza (simulazione riavvio)")
let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("yarisfuel-selftest-\(UUID().uuidString)")
let stateURL = tempDir.appendingPathComponent("state.json")
do {
    let firstLaunch = AppStateStore(fileURL: stateURL).load()
    check(firstLaunch.state.calibration == .initial && firstLaunch.warning == nil, "Primo avvio: calibrazione iniziale, nessun avviso")

    var state = firstLaunch.state
    state.calibration = try state.calibration.addingFillUp(rangeBeforeKm: 80, litersAdded: 26.1, rangeAfterKm: 615, date: Date(timeIntervalSince1970: 1_800_000_000))
    let price = FuelPrice(pricePerLiter: 1.925, stationId: 53409, stationAddress: "VIA VITTORIO VENETO 35/A - 39100 BOLZANO (BZ)",
                          communicatedAt: Date(timeIntervalSince1970: 1_795_000_000), fetchedAt: Date(timeIntervalSince1970: 1_795_100_000),
                          source: .mimitOsservaprezzi)
    state = state.recording(newPrice: price)
    try AppStateStore(fileURL: stateURL).save(state)

    // "Riavvio": nuova istanza dello store che legge lo stesso file.
    let reloaded = AppStateStore(fileURL: stateURL).load()
    check(reloaded.warning == nil, "Riavvio: nessun avviso")
    check(reloaded.state.calibration == state.calibration, "Riavvio: calibrazione conservata")
    check(reloaded.state.calibration.referenceFullRangeKm == 615, "Riavvio: riferimento 615 km conservato")
    check(reloaded.state.lastPrice == price, "Riavvio: ultimo prezzo ENI conservato")
    check(reloaded.state.update.stationId == 53409, "Riavvio: ID stazione conservato")

    // Variazione di prezzo: il vecchio diventa "precedente".
    var newer = price
    newer.pricePerLiter = 1.939
    let updated = reloaded.state.recording(newPrice: newer)
    check(updated.previousPrice?.pricePerLiter == 1.925 && updated.lastPrice?.pricePerLiter == 1.939, "Prezzo precedente memorizzato")

    // File danneggiato → calibrazione iniziale + avviso, nessun crash.
    try Data("{ non è json".utf8).write(to: stateURL)
    let corrupted = AppStateStore(fileURL: stateURL).load()
    check(corrupted.state.calibration == .initial && corrupted.warning != nil, "File danneggiato: ripristino con avviso")

    // Calibrazione mancante nel file → avviso.
    try Data("{\"schemaVersion\":1}".utf8).write(to: stateURL)
    let missing = AppStateStore(fileURL: stateURL).load()
    check(missing.state.calibration == .initial && missing.warning != nil, "Calibrazione mancante: ripristino con avviso")
} catch {
    check(false, "Persistenza: errore inatteso \(error)")
}
try? FileManager.default.removeItem(at: tempDir)

// MARK: - 7. Stato del prezzo

print("Stato del prezzo")
let now = Date(timeIntervalSince1970: 1_800_000_000)
let recentPrice = FuelPrice(pricePerLiter: 1.925, stationId: 53409, stationAddress: nil,
                            communicatedAt: now.addingTimeInterval(-5 * 3600), fetchedAt: now, source: .mimitOsservaprezzi)
check(PriceFreshness.evaluate(price: nil, lastRefreshFailed: true, now: now, staleAfterHours: 72) == .unavailable, "Nessun prezzo → non disponibile")
check(PriceFreshness.evaluate(price: recentPrice, lastRefreshFailed: false, now: now, staleAfterHours: 72) == .current, "Prezzo recente → aggiornato")
check(PriceFreshness.evaluate(price: recentPrice, lastRefreshFailed: true, now: now, staleAfterHours: 72) == .notUpdated, "Aggiornamento fallito → NON aggiornato")
var oldPrice = recentPrice
oldPrice.communicatedAt = now.addingTimeInterval(-100 * 3600)
check(PriceFreshness.evaluate(price: oldPrice, lastRefreshFailed: false, now: now, staleAfterHours: 72) == .oldCommunication(hours: 100), "Comunicato 100 h fa → vecchio")

// MARK: - 8. Parsing dati MIMIT reali

print("Parsing MIMIT (risposta reale del 29/11/2026)")
let serviceAreaJSON = """
{"id":53409,"name":"FUEL STATION di De Curtis Mauro & C. S.A.S.","nomeImpianto":"FUEL STATION DI DE CURTIS MAURO & C SAS","address":"VIA VITTORIO VENETO 35/A - 39100 BOLZANO (BZ)","brand":"AgipEni","fuels":[{"id":125753112,"price":2.145,"name":"Benzina","fuelId":1,"isSelf":false,"serviceAreaId":53409,"insertDate":"2026-11-27T06:34:25Z","validityDate":"2026-11-27T06:34:25Z"},{"id":125751094,"price":1.925,"name":"Benzina","fuelId":1,"isSelf":true,"serviceAreaId":53409,"insertDate":"2026-11-27T06:13:16Z","validityDate":"2026-11-27T06:13:16Z"},{"id":125773398,"price":2.425,"name":"Gasolio","fuelId":2,"isSelf":false,"serviceAreaId":53409,"insertDate":"2026-11-27T13:10:13Z","validityDate":"2026-11-27T13:10:13Z"},{"id":125773397,"price":2.205,"name":"Gasolio","fuelId":2,"isSelf":true,"serviceAreaId":53409,"insertDate":"2026-11-27T13:10:13Z","validityDate":"2026-11-27T13:10:13Z"},{"id":125773399,"price":2.205,"name":"HVOlution","fuelId":394,"isSelf":true,"serviceAreaId":53409,"insertDate":"2026-11-27T13:10:13Z","validityDate":"2026-11-27T13:10:13Z"}],"phoneNumber":"0471273101","company":"FUEL STATION DI DE CURTIS MAURO & C. S.A.S."}
"""
do {
    let detail = try MimitPriceService.decodeServiceArea(Data(serviceAreaJSON.utf8))
    let price = try MimitPriceService.extractSelfPetrolPrice(from: detail, fetchedAt: now)
    check(price.pricePerLiter == 1.925, "Benzina SELF = 1,925 (non il servito 2,145)")
    check(price.communicatedAt == MimitDate.parse("2026-11-27T06:13:16Z"), "Data comunicazione del self letta correttamente")
    check(price.stationId == 53409 && price.source == .mimitOsservaprezzi, "ID e fonte corretti")
} catch {
    check(false, "Parsing fixture MIMIT: \(error)")
}
check(StationIdentity.matches(address: "VIA VITTORIO VENETO 35/A - 39100 BOLZANO (BZ)", brand: "AgipEni"), "Identità: indirizzo e bandiera riconosciuti")
check(StationIdentity.matches(address: "Via Vittorio Veneto, 35 A, Bolzano", brand: "Enilive"), "Identità: varianti di scrittura")
check(!StationIdentity.matches(address: "Via Roma 96 - 39100 BOLZANO (BZ)", brand: "AgipEni"), "Identità: altra stazione ENI rifiutata")
check(!StationIdentity.matches(address: "Via Vittorio Veneto 350 - 39100 BOLZANO (BZ)", brand: "AgipEni"), "Identità: civico 350 ≠ 35")
check(!StationIdentity.matches(address: "Via Vittorio Veneto 35 - 38100 TRENTO (TN)", brand: "AgipEni"), "Identità: altra città rifiutata")
check(!StationIdentity.matches(address: "VIA VITTORIO VENETO 35/A - 39100 BOLZANO (BZ)", brand: "Q8"), "Identità: altra bandiera rifiutata")
check(MimitDate.parse("2026-11-28T07:52:54+01:00") != nil, "Data con fuso orario")

let onlyServed = serviceAreaJSON.replacingOccurrences(of: "\"price\":1.925,\"name\":\"Benzina\",\"fuelId\":1,\"isSelf\":true", with: "\"price\":1.925,\"name\":\"Benzina\",\"fuelId\":1,\"isSelf\":false")
do {
    let detail = try MimitPriceService.decodeServiceArea(Data(onlyServed.utf8))
    _ = try MimitPriceService.extractSelfPetrolPrice(from: detail, fetchedAt: now)
    check(false, "Solo servito → errore (mai usare il servito)")
} catch let error as YarisFuelError {
    check(error == .selfPetrolPriceMissing, "Solo servito → errore 'self mancante'")
} catch {
    check(false, "Solo servito → errore inatteso")
}

print("Parsing open data CSV")
let csvPipe = """
Estrazione del 2026-11-29
idImpianto|descCarburante|prezzo|isSelf|dtComu
53408|Benzina|1.899|1|27/11/2026 06:00:00
53409|Benzina|2.145|0|27/11/2026 07:34:25
53409|Benzina|1.925|1|27/11/2026 07:13:16
53409|Gasolio|2.205|1|27/11/2026 14:10:13
534090|Benzina|1.111|1|27/11/2026 07:13:16
"""
let csvSemicolon = csvPipe.replacingOccurrences(of: "|", with: ";")
for (label, csv) in [("separatore |", csvPipe), ("separatore ;", csvSemicolon)] {
    let row = try? MimitOpenDataParser.selfPetrolPrice(csv: csv, stationId: 53409)
    check(row?.price == 1.925, "CSV (\(label)): Benzina self 1,925")
    check(row?.communicatedAt != nil, "CSV (\(label)): data letta")
}
check((try? MimitOpenDataParser.selfPetrolPrice(csv: csvPipe, stationId: 99999)) == nil, "CSV: stazione assente → errore")

// MARK: - 9. Assenza di connessione (client simulato)

print("Rete assente / errori MIMIT (client simulato)")

final class MockHTTPClient: HTTPClient {
    var handler: (URLRequest) throws -> HTTPResponse
    var requests: [URL] = []
    init(handler: @escaping (URLRequest) throws -> HTTPResponse) { self.handler = handler }
    func send(_ request: URLRequest) async throws -> HTTPResponse {
        requests.append(request.url!)
        return try handler(request)
    }
}

func runAsync(_ body: @escaping () async -> Void) {
    let semaphore = DispatchSemaphore(value: 0)
    Task {
        await body()
        semaphore.signal()
    }
    semaphore.wait()
}

runAsync {
    // Offline: nessuna fonte raggiungibile → errore .offline, nessun prezzo inventato.
    let offline = MockHTTPClient { _ in throw YarisFuelError.offline }
    do {
        _ = try await MimitPriceService(http: offline).fetchSelfPetrolPrice(stationId: 53409)
        check(false, "Offline → errore")
    } catch {
        check(YarisFuelError.from(error) == .offline, "Offline → errore 'Nessuna connessione'")
    }

    // Offline: lo stato salvato conserva l'ultimo prezzo e viene segnalato come NON aggiornato.
    let saved = AppState().recording(newPrice: recentPrice)
    check(saved.lastPrice?.pricePerLiter == 1.925, "Offline: ultimo prezzo salvato ancora disponibile")
    check(PriceFreshness.evaluate(price: saved.lastPrice, lastRefreshFailed: true, now: now, staleAfterHours: 72) == .notUpdated, "Offline: prezzo segnalato come NON aggiornato")

    // Successo dalla fonte primaria.
    let ok = MockHTTPClient { request in
        if request.url!.absoluteString.hasSuffix("registry/servicearea/53409") {
            return HTTPResponse(statusCode: 200, data: Data(serviceAreaJSON.utf8))
        }
        return HTTPResponse(statusCode: 500, data: Data())
    }
    do {
        let price = try await MimitPriceService(http: ok).fetchSelfPetrolPrice(stationId: 53409)
        check(price.pricePerLiter == 1.925, "Online: prezzo 1,925 dalla fonte primaria")
    } catch {
        check(false, "Online: errore inatteso \(error)")
    }

    // Server primario in errore → fonte ufficiale secondaria (CSV).
    let primaryDown = MockHTTPClient { request in
        if request.url! == MimitPriceService.openDataPricesURL {
            return HTTPResponse(statusCode: 200, data: Data(csvPipe.utf8))
        }
        return HTTPResponse(statusCode: 503, data: Data())
    }
    do {
        let price = try await MimitPriceService(http: primaryDown).fetchSelfPetrolPrice(stationId: 53409)
        check(price.pricePerLiter == 1.925 && price.source == .mimitOpenData, "Server primario giù → open data MIMIT (1,925)")
    } catch {
        check(false, "Fallback open data: errore inatteso \(error)")
    }

    // L'ID restituisce un'altra stazione e la ricerca non la trova → prezzo scartato.
    let wrongStation = serviceAreaJSON.replacingOccurrences(of: "VIA VITTORIO VENETO 35/A", with: "VIA ROMA 96")
    let mismatch = MockHTTPClient { request in
        if request.url!.absoluteString.contains("search/zone") {
            return HTTPResponse(statusCode: 200, data: Data("{\"success\":true,\"results\":[]}".utf8))
        }
        return HTTPResponse(statusCode: 200, data: Data(wrongStation.utf8))
    }
    do {
        _ = try await MimitPriceService(http: mismatch).fetchSelfPetrolPrice(stationId: 53409)
        check(false, "Stazione diversa → errore")
    } catch {
        if case .stationMismatch = YarisFuelError.from(error) { check(true, "Stazione diversa → prezzo scartato") }
        else { check(false, "Stazione diversa → errore inatteso \(error)") }
    }

    // L'ID non esiste più (404) → la stazione viene ritrovata per indirizzo vicino alle coordinate.
    let moved = serviceAreaJSON.replacingOccurrences(of: "\"id\":53409,", with: "\"id\":70001,")
    let relocated = MockHTTPClient { request in
        let url = request.url!.absoluteString
        if url.hasSuffix("registry/servicearea/53409") { return HTTPResponse(statusCode: 404, data: Data()) }
        if url.contains("search/zone") {
            return HTTPResponse(statusCode: 200, data: Data("{\"success\":true,\"results\":[{\"id\":61063,\"brand\":\"AgipEni\"},{\"id\":70001,\"brand\":\"AgipEni\"},{\"id\":4397,\"brand\":\"GNP\"}]}".utf8))
        }
        if url.hasSuffix("registry/servicearea/61063") { return HTTPResponse(statusCode: 200, data: Data(wrongStation.utf8)) }
        if url.hasSuffix("registry/servicearea/70001") { return HTTPResponse(statusCode: 200, data: Data(moved.utf8)) }
        return HTTPResponse(statusCode: 500, data: Data())
    }
    do {
        let price = try await MimitPriceService(http: relocated).fetchSelfPetrolPrice(stationId: 53409)
        check(price.stationId == 70001 && price.pricePerLiter == 1.925, "ID cambiato → stazione ritrovata (nuovo ID 70001)")
    } catch {
        check(false, "Ricerca stazione: errore inatteso \(error)")
    }

    // Prezzo assurdo → scartato.
    let absurd = serviceAreaJSON.replacingOccurrences(of: "\"price\":1.925", with: "\"price\":19.25")
    let absurdClient = MockHTTPClient { _ in HTTPResponse(statusCode: 200, data: Data(absurd.utf8)) }
    do {
        _ = try await MimitPriceService(http: absurdClient).fetchSelfPetrolPrice(stationId: 53409)
        check(false, "Prezzo 19,25 → scartato")
    } catch {
        check(YarisFuelError.from(error) == .implausiblePrice(19.25), "Prezzo 19,25 → scartato")
    }
}

// MARK: - 10. Formattazione

print("Formattazione italiana")
check(ItalianFormat.pricePerLiter(1.925) == "1,925 €/L", "1,925 €/L")
check(ItalianFormat.euro(53.41) == "53,41 €", "53,41 €")
check(ItalianFormat.euro(1234.5) == "1234,50 €", "1234,50 € (senza separatore migliaia)")
check(ItalianFormat.parseDecimal("24,260") == 24.26 && ItalianFormat.parseDecimal("24.260") == 24.26, "Litri con virgola o punto")
check(ItalianFormat.parseDecimal("1,2,3") == nil, "Decimale non valido rifiutato")
check(ItalianFormat.number(27.745, fractionDigits: 2) == "27,75", "Arrotondamento 27,745 → 27,75")

// MARK: - Riepilogo

print("")
print("Test superati: \(passed), falliti: \(failed)")
exit(failed == 0 ? 0 : 1)
