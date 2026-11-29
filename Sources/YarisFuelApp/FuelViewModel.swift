import Foundation
import SwiftUI
#if canImport(YarisFuelCore)
import YarisFuelCore
#endif

/// Collega interfaccia, motore di calcolo, servizio prezzi e persistenza.
/// Tutti i metodi sono chiamati dal thread principale (UI); quelli asincroni sono esplicitamente @MainActor.
final class FuelViewModel: ObservableObject {
    // Input dell'utente
    @Published var rangeText: String = ""

    // Stato persistente
    @Published private(set) var state: AppState

    // Stato della sessione
    @Published private(set) var isRefreshing = false
    @Published private(set) var lastRefreshError: YarisFuelError?
    /// true finché nessun aggiornamento è riuscito in questa sessione.
    @Published private(set) var refreshSucceededThisSession = false
    @Published var storageWarning: String?

    private let store: AppStateStore
    private let service: MimitPriceService

    init(store: AppStateStore, service: MimitPriceService) {
        self.store = store
        self.service = service
        let loaded = store.load()
        self.state = loaded.state
        self.storageWarning = loaded.warning
        // Solo per la verifica automatica: `open … --args -YFInitialRange 45` precompila il campo.
        // Senza questo argomento il campo parte vuoto.
        if let initial = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)["YFInitialRange"] as? String {
            self.rangeText = initial
        }
    }

    static func live() -> FuelViewModel {
        FuelViewModel(store: AppStateStore(fileURL: AppStateStore.defaultFileURL()), service: MimitPriceService())
    }

    // MARK: Valori derivati

    var calibration: Calibration { state.calibration }
    var price: FuelPrice? { state.lastPrice }
    var previousPrice: FuelPrice? { state.previousPrice }

    var outcome: EstimateOutcome {
        FuelEstimator.outcome(forInput: rangeText, calibration: state.calibration, pricePerLiter: state.lastPrice?.pricePerLiter)
    }

    var freshness: PriceFreshness {
        PriceFreshness.evaluate(price: state.lastPrice,
                                lastRefreshFailed: !refreshSucceededThisSession,
                                now: Date(),
                                staleAfterHours: state.update.staleAfterHours)
    }

    // MARK: Azioni

    @MainActor
    func onLaunch() async {
        if state.update.refreshOnLaunch {
            await refreshPrice()
        }
    }

    @MainActor
    func refreshPrice() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let newPrice = try await service.fetchSelfPetrolPrice(stationId: state.update.stationId)
            lastRefreshError = nil
            refreshSucceededThisSession = true
            apply(state.recording(newPrice: newPrice))
        } catch {
            // Si conserva l'ultimo prezzo valido: verrà mostrato come NON aggiornato.
            lastRefreshError = YarisFuelError.from(error)
            refreshSucceededThisSession = false
        }
    }

    func addFillUp(rangeBeforeKm: Int, litersAdded: Double, rangeAfterKm: Int) throws {
        let updated = try state.calibration.addingFillUp(rangeBeforeKm: rangeBeforeKm, litersAdded: litersAdded, rangeAfterKm: rangeAfterKm)
        var copy = state
        copy.calibration = updated
        apply(copy)
    }

    func setCalibrationManually(consumption: Double, referenceKm: Int) throws {
        let updated = try state.calibration.manuallySet(consumptionLitersPer100Km: consumption, referenceFullRangeKm: referenceKm)
        var copy = state
        copy.calibration = updated
        apply(copy)
    }

    func resetCalibration() {
        var copy = state
        copy.calibration = .initial
        apply(copy)
    }

    func setRefreshOnLaunch(_ value: Bool) {
        var copy = state
        copy.update.refreshOnLaunch = value
        apply(copy)
    }

    func setStaleAfterHours(_ value: Int) {
        var copy = state
        copy.update.staleAfterHours = min(max(value, 12), 336)
        apply(copy)
    }

    private func apply(_ newState: AppState) {
        state = newState
        do {
            try store.save(newState)
        } catch {
            storageWarning = YarisFuelError.from(error).errorDescription
        }
    }
}
