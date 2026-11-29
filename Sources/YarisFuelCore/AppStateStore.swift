import Foundation

/// Parametri di aggiornamento del prezzo.
public struct UpdateSettings: Codable, Equatable {
    /// ID impianto MIMIT della stazione (può essere aggiornato automaticamente se MIMIT lo cambia).
    public var stationId: Int
    /// Aggiorna il prezzo all'avvio.
    public var refreshOnLaunch: Bool
    /// Oltre queste ore dalla comunicazione del gestore, il prezzo viene segnalato come "vecchio".
    public var staleAfterHours: Int

    public init(stationId: Int = StationIdentity.defaultStationId, refreshOnLaunch: Bool = true, staleAfterHours: Int = 72) {
        self.stationId = stationId
        self.refreshOnLaunch = refreshOnLaunch
        self.staleAfterHours = staleAfterHours
    }

    private enum CodingKeys: String, CodingKey { case stationId, refreshOnLaunch, staleAfterHours }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = UpdateSettings()
        stationId = try c.decodeIfPresent(Int.self, forKey: .stationId) ?? defaults.stationId
        refreshOnLaunch = try c.decodeIfPresent(Bool.self, forKey: .refreshOnLaunch) ?? defaults.refreshOnLaunch
        staleAfterHours = try c.decodeIfPresent(Int.self, forKey: .staleAfterHours) ?? defaults.staleAfterHours
    }
}

/// Tutto ciò che l'app conserva tra un avvio e l'altro. Nessuno storico dei rifornimenti.
public struct AppState: Codable, Equatable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var calibration: Calibration
    /// Ultimo prezzo valido letto da MIMIT.
    public var lastPrice: FuelPrice?
    /// Prezzo valido precedente (diverso dall'ultimo), per mostrare la variazione.
    public var previousPrice: FuelPrice?
    public var update: UpdateSettings

    public init(calibration: Calibration = .initial, lastPrice: FuelPrice? = nil, previousPrice: FuelPrice? = nil,
                update: UpdateSettings = UpdateSettings()) {
        self.schemaVersion = AppState.currentSchemaVersion
        self.calibration = calibration
        self.lastPrice = lastPrice
        self.previousPrice = previousPrice
        self.update = update
    }

    private enum CodingKeys: String, CodingKey { case schemaVersion, calibration, lastPrice, previousPrice, update }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? AppState.currentSchemaVersion
        calibration = try c.decode(Calibration.self, forKey: .calibration)
        lastPrice = try? c.decodeIfPresent(FuelPrice.self, forKey: .lastPrice)
        previousPrice = try? c.decodeIfPresent(FuelPrice.self, forKey: .previousPrice)
        update = (try? c.decodeIfPresent(UpdateSettings.self, forKey: .update)) ?? UpdateSettings()
    }

    /// Registra un nuovo prezzo valido, spostando il precedente in `previousPrice` se è cambiato.
    public func recording(newPrice: FuelPrice) -> AppState {
        var copy = self
        if let old = lastPrice, abs(old.pricePerLiter - newPrice.pricePerLiter) > 0.0005 {
            copy.previousPrice = old
        }
        copy.lastPrice = newPrice
        copy.update.stationId = newPrice.stationId
        return copy
    }
}

/// Salvataggio locale in JSON: ~/Library/Application Support/YarisFuel/state.json
public final class AppStateStore {
    public struct LoadResult {
        public let state: AppState
        /// Avviso da mostrare all'utente (es. file danneggiato), nil se tutto è regolare.
        public let warning: String?
    }

    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public static func defaultFileURL() -> URL {
        let fm = FileManager.default
        #if os(macOS)
        // macOS: ~/Library/Application Support
        let fallbackHome = fm.homeDirectoryForCurrentUser
        #else
        // iOS: cartella "sandbox" dell'app (Library/Application Support dentro il contenitore dell'app)
        let fallbackHome = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        #endif
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fallbackHome.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("YarisFuel", isDirectory: true).appendingPathComponent("state.json")
    }

    public func load() -> LoadResult {
        let fm = FileManager.default
        guard fm.fileExists(atPath: fileURL.path) else {
            // Primo avvio: si parte dalla calibrazione iniziale basata sui due rifornimenti reali.
            return LoadResult(state: AppState(), warning: nil)
        }
        do {
            let data = try Data(contentsOf: fileURL)
            var state = try AppStateStore.decoder.decode(AppState.self, from: data)
            do {
                try state.calibration.validate()
                return LoadResult(state: state, warning: nil)
            } catch {
                state.calibration = .initial
                return LoadResult(state: state,
                                  warning: "I dati di calibrazione salvati non erano validi: è stata ripristinata la calibrazione iniziale.")
            }
        } catch {
            backupCorruptedFile()
            return LoadResult(state: AppState(),
                              warning: "I dati salvati erano mancanti o danneggiati: è stata ripristinata la calibrazione iniziale.")
        }
    }

    public func save(_ state: AppState) throws {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try AppStateStore.encoder.encode(state)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            throw YarisFuelError.persistence(error.localizedDescription)
        }
    }

    private func backupCorruptedFile() {
        let stamp = Int(Date().timeIntervalSince1970)
        let backup = fileURL.deletingLastPathComponent().appendingPathComponent("state.corrupted-\(stamp).json")
        try? FileManager.default.moveItem(at: fileURL, to: backup)
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
