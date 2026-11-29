import Foundation

/// Parametri di calibrazione personalizzati, ricavati dai rifornimenti reali.
///
/// Metodo: a ogni pieno si confronta l'autonomia mostrata dal cruscotto prima e
/// dopo il rifornimento. L'aumento di autonomia (km) e i litri inseriti danno
/// un consumo "secondo il computer di bordo". Più rifornimenti vengono combinati
/// con una media ponderata sui km: Σ litri / Σ km × 100.
///
/// Per poter aggiungere nuovi rifornimenti senza tenerne lo storico, si
/// memorizzano soltanto i due totali cumulativi (`accumulatedLiters`,
/// `accumulatedRangeKm`). È una stima, non una misura certificata.
public struct Calibration: Codable, Equatable {
    public enum Method: String, Codable {
        case initialFillUps      // i due rifornimenti di novembre 2026
        case fillUpRecalibration // aggiunto un nuovo rifornimento
        case manual              // valori inseriti a mano nelle Impostazioni
    }

    /// Consumo medio stimato, in L/100 km.
    public var consumptionLitersPer100Km: Double
    /// Autonomia mostrata dopo l'ultimo pieno (riferimento "serbatoio pieno"), in km.
    public var referenceFullRangeKm: Int
    /// Data dell'ultima calibrazione.
    public var calibratedAt: Date
    /// Totale litri usati per la media ponderata.
    public var accumulatedLiters: Double
    /// Totale km di autonomia recuperata usati per la media ponderata.
    public var accumulatedRangeKm: Double
    public var method: Method

    public init(consumptionLitersPer100Km: Double, referenceFullRangeKm: Int, calibratedAt: Date,
                accumulatedLiters: Double, accumulatedRangeKm: Double, method: Method) {
        self.consumptionLitersPer100Km = consumptionLitersPer100Km
        self.referenceFullRangeKm = referenceFullRangeKm
        self.calibratedAt = calibratedAt
        self.accumulatedLiters = accumulatedLiters
        self.accumulatedRangeKm = accumulatedRangeKm
        self.method = method
    }

    // MARK: Limiti di plausibilità

    public static let consumptionRange: ClosedRange<Double> = 2.0...12.0
    public static let referenceRangeKm: ClosedRange<Int> = 150...1500
    /// Litri massimi accettati per un singolo pieno (36 L nominali + margine del bocchettone).
    public static let maxLitersPerFillUp: Double = 42.0

    // MARK: Calibrazione iniziale

    /// Un rifornimento di riferimento (usato solo per costruire la calibrazione iniziale).
    public struct FillUp: Equatable {
        public let date: Date
        public let rangeBeforeKm: Int
        public let litersAdded: Double
        public let rangeAfterKm: Int
        public var rangeGainedKm: Int { rangeAfterKm - rangeBeforeKm }
        public var consumptionLitersPer100Km: Double { litersAdded / Double(rangeGainedKm) * 100 }
    }

    /// I due rifornimenti reali forniti dal proprietario.
    public static let initialFillUps: [FillUp] = [
        FillUp(date: makeDate(2026, 11, 5), rangeBeforeKm: 130, litersAdded: 24.260, rangeAfterKm: 630),
        FillUp(date: makeDate(2026, 11, 28), rangeBeforeKm: 97, litersAdded: 25.370, rangeAfterKm: 613),
    ]

    /// (24,260 + 25,370) / (500 + 516) × 100 ≈ 4,885 L/100 km; riferimento 613 km.
    public static var initial: Calibration {
        let fills = initialFillUps
        let liters = fills.reduce(0) { $0 + $1.litersAdded }
        let km = Double(fills.reduce(0) { $0 + $1.rangeGainedKm })
        let last = fills[fills.count - 1]
        return Calibration(consumptionLitersPer100Km: liters / km * 100,
                           referenceFullRangeKm: last.rangeAfterKm,
                           calibratedAt: last.date,
                           accumulatedLiters: liters,
                           accumulatedRangeKm: km,
                           method: .initialFillUps)
    }

    // MARK: Aggiornamenti

    /// Aggiunge un nuovo pieno alla media ponderata e aggiorna l'autonomia di riferimento.
    public func addingFillUp(rangeBeforeKm: Int, litersAdded: Double, rangeAfterKm: Int,
                             date: Date = Date()) throws -> Calibration {
        guard rangeBeforeKm >= 0 else {
            throw YarisFuelError.invalidCalibration("L'autonomia prima del rifornimento non può essere negativa.")
        }
        guard rangeAfterKm > rangeBeforeKm else {
            throw YarisFuelError.invalidCalibration("L'autonomia dopo il rifornimento deve essere maggiore di quella prima.")
        }
        guard litersAdded > 0, litersAdded <= Calibration.maxLitersPerFillUp else {
            throw YarisFuelError.invalidCalibration("I litri inseriti devono essere compresi tra 0 e \(Int(Calibration.maxLitersPerFillUp)).")
        }
        guard Calibration.referenceRangeKm.contains(rangeAfterKm) else {
            throw YarisFuelError.invalidCalibration("L'autonomia dopo il pieno deve essere tra \(Calibration.referenceRangeKm.lowerBound) e \(Calibration.referenceRangeKm.upperBound) km.")
        }
        let gained = Double(rangeAfterKm - rangeBeforeKm)
        let single = litersAdded / gained * 100
        guard Calibration.consumptionRange.contains(single) else {
            throw YarisFuelError.invalidCalibration("Questo rifornimento indica \(ItalianFormat.consumption(single)): valore non plausibile, controlla i dati.")
        }
        let liters = accumulatedLiters + litersAdded
        let km = accumulatedRangeKm + gained
        return Calibration(consumptionLitersPer100Km: liters / km * 100,
                           referenceFullRangeKm: rangeAfterKm,
                           calibratedAt: date,
                           accumulatedLiters: liters,
                           accumulatedRangeKm: km,
                           method: .fillUpRecalibration)
    }

    /// Imposta manualmente consumo e autonomia di riferimento.
    /// Il peso in km della media viene mantenuto, così un futuro pieno si combina correttamente.
    public func manuallySet(consumptionLitersPer100Km consumption: Double, referenceFullRangeKm reference: Int,
                            date: Date = Date()) throws -> Calibration {
        let candidate = Calibration(consumptionLitersPer100Km: consumption,
                                    referenceFullRangeKm: reference,
                                    calibratedAt: date,
                                    accumulatedLiters: consumption / 100 * accumulatedRangeKm,
                                    accumulatedRangeKm: accumulatedRangeKm,
                                    method: .manual)
        try candidate.validate()
        return candidate
    }

    /// Controlla che i parametri siano utilizzabili per un calcolo sensato.
    public func validate() throws {
        guard consumptionLitersPer100Km.isFinite, Calibration.consumptionRange.contains(consumptionLitersPer100Km) else {
            throw YarisFuelError.invalidCalibration("Il consumo deve essere compreso tra \(ItalianFormat.number(Calibration.consumptionRange.lowerBound, fractionDigits: 1)) e \(ItalianFormat.number(Calibration.consumptionRange.upperBound, fractionDigits: 1)) L/100 km.")
        }
        guard Calibration.referenceRangeKm.contains(referenceFullRangeKm) else {
            throw YarisFuelError.invalidCalibration("L'autonomia di riferimento deve essere tra \(Calibration.referenceRangeKm.lowerBound) e \(Calibration.referenceRangeKm.upperBound) km.")
        }
        guard accumulatedRangeKm.isFinite, accumulatedRangeKm > 0, accumulatedLiters.isFinite, accumulatedLiters > 0 else {
            throw YarisFuelError.invalidCalibration("Totali di calibrazione non validi.")
        }
    }

    public var methodDescription: String {
        switch method {
        case .initialFillUps: return "Rifornimenti del 5 e 28 novembre 2026"
        case .fillUpRecalibration: return "Ricalibrata con un nuovo rifornimento"
        case .manual: return "Impostata manualmente"
        }
    }

    static func makeDate(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome") ?? TimeZone.current
        return calendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
    }
}
