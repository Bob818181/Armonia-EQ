import SwiftUI
#if canImport(YarisFuelCore)
import YarisFuelCore
#endif

/// Finestra Impostazioni (⌘,): calibrazione e aggiornamento prezzo. Non invasiva, separata dalla schermata principale.
struct SettingsView: View {
    var body: some View {
        TabView {
            CalibrationSettingsView()
                .tabItem { Label("Calibrazione", systemImage: "gauge") }
            PriceSettingsView()
                .tabItem { Label("Prezzo ENI", systemImage: "fuelpump") }
        }
        .frame(width: 520, height: 560)
    }
}

// MARK: - Calibrazione

struct CalibrationSettingsView: View {
    @EnvironmentObject private var model: FuelViewModel

    // Nuovo rifornimento
    @State private var beforeText = ""
    @State private var litersText = ""
    @State private var afterText = ""
    // Modifica manuale
    @State private var consumptionText = ""
    @State private var referenceText = ""

    @State private var message: String?
    @State private var messageIsError = false
    @State private var confirmReset = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                currentValues
                Divider()
                fillUpSection
                Divider()
                manualSection
                Divider()
                HStack {
                    Button("Ripristina calibrazione iniziale…") { confirmReset = true }
                    Spacer()
                }
                if let message = message {
                    Text(message)
                        .font(.system(size: 12))
                        .foregroundColor(messageIsError ? Theme.warning : Theme.accent)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(20)
        }
        .onAppear(perform: loadManualFields)
        .alert("Ripristinare la calibrazione iniziale?", isPresented: $confirmReset) {
            Button("Ripristina", role: .destructive) {
                model.resetCalibration()
                loadManualFields()
                show("Calibrazione iniziale ripristinata (4,885 L/100 km, 613 km).", error: false)
            }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Verranno usati di nuovo i due rifornimenti di novembre 2026.")
        }
    }

    private var currentValues: some View {
        let c = model.calibration
        return VStack(alignment: .leading, spacing: 6) {
            Text("Calibrazione attuale").font(.headline)
            row("Consumo medio stimato", ItalianFormat.consumption(c.consumptionLitersPer100Km))
            row("Autonomia di riferimento a pieno", ItalianFormat.kilometers(c.referenceFullRangeKm))
            row("Ultima calibrazione", ItalianFormat.date(c.calibratedAt))
            row("Metodo", c.methodDescription)
            row("Base della media", "\(ItalianFormat.number(c.accumulatedLiters, fractionDigits: 2)) L su \(ItalianFormat.number(c.accumulatedRangeKm, fractionDigits: 0)) km")
        }
    }

    private var fillUpSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Aggiungi un rifornimento").font(.headline)
            Text("Dopo un pieno, inserisci l'autonomia del cruscotto prima e dopo e i litri erogati. Il consumo viene ricalcolato con una media ponderata e l'autonomia dopo il pieno diventa il nuovo riferimento.")
                .font(.system(size: 11)).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                labeledField("Autonomia prima (km)", text: $beforeText, placeholder: "97")
                labeledField("Litri inseriti", text: $litersText, placeholder: "25,370")
                labeledField("Autonomia dopo (km)", text: $afterText, placeholder: "613")
            }
            Button("Applica rifornimento") { applyFillUp() }
                .keyboardShortcut(.defaultAction)
        }
    }

    private var manualSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Modifica manuale").font(.headline)
            HStack(spacing: 10) {
                labeledField("Consumo (L/100 km)", text: $consumptionText, placeholder: "4,885")
                labeledField("Autonomia a pieno (km)", text: $referenceText, placeholder: "613")
            }
            Button("Salva valori") { applyManual() }
        }
    }

    // MARK: Helpers

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundColor(.secondary)
            Spacer()
            Text(value).font(.system(size: 13).monospacedDigit())
        }
        .font(.system(size: 13))
    }

    private func labeledField(_ title: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 11)).foregroundColor(.secondary)
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
        }
    }

    private func loadManualFields() {
        consumptionText = ItalianFormat.number(model.calibration.consumptionLitersPer100Km, fractionDigits: 3)
        referenceText = String(model.calibration.referenceFullRangeKm)
    }

    private func show(_ text: String, error: Bool) {
        message = text
        messageIsError = error
    }

    private func applyFillUp() {
        guard let before = ItalianFormat.parseNonNegativeInteger(beforeText),
              let after = ItalianFormat.parseNonNegativeInteger(afterText) else {
            show("Le autonomie devono essere numeri interi di km.", error: true)
            return
        }
        guard let liters = ItalianFormat.parseDecimal(litersText) else {
            show("Litri non validi (es. 25,370).", error: true)
            return
        }
        do {
            try model.addFillUp(rangeBeforeKm: before, litersAdded: liters, rangeAfterKm: after)
            beforeText = ""; litersText = ""; afterText = ""
            loadManualFields()
            show("Calibrazione aggiornata: \(ItalianFormat.consumption(model.calibration.consumptionLitersPer100Km)), riferimento \(ItalianFormat.kilometers(model.calibration.referenceFullRangeKm)).", error: false)
        } catch {
            show(YarisFuelError.from(error).errorDescription ?? "Dati non validi.", error: true)
        }
    }

    private func applyManual() {
        guard let consumption = ItalianFormat.parseDecimal(consumptionText) else {
            show("Consumo non valido (es. 4,885).", error: true)
            return
        }
        guard let reference = ItalianFormat.parseNonNegativeInteger(referenceText) else {
            show("L'autonomia di riferimento deve essere un numero intero di km.", error: true)
            return
        }
        do {
            try model.setCalibrationManually(consumption: consumption, referenceKm: reference)
            loadManualFields()
            show("Valori salvati.", error: false)
        } catch {
            show(YarisFuelError.from(error).errorDescription ?? "Dati non validi.", error: true)
        }
    }
}

// MARK: - Prezzo

struct PriceSettingsView: View {
    @EnvironmentObject private var model: FuelViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Stazione").font(.headline)
                    row("Impianto", "\(StationIdentity.displayName) — \(StationIdentity.displayAddress)")
                    row("ID impianto MIMIT", String(model.state.update.stationId))
                    if let address = model.price?.stationAddress {
                        row("Indirizzo registrato MIMIT", address)
                    }
                    row("Carburante", "Benzina · self-service")
                }
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Text("Ultimo prezzo valido").font(.headline)
                    if let price = model.price {
                        row("Prezzo", ItalianFormat.pricePerLiter(price.pricePerLiter))
                        row("Fonte", price.source.displayName)
                        row("Comunicato dal gestore", price.communicatedAt.map(ItalianFormat.dateTime) ?? "non disponibile")
                        row("Letto dall'app", ItalianFormat.dateTime(price.fetchedAt))
                    } else {
                        Text("Nessun prezzo salvato.").foregroundColor(.secondary)
                    }
                    if let previous = model.previousPrice {
                        row("Prezzo precedente", "\(ItalianFormat.pricePerLiter(previous.pricePerLiter)) (letto il \(ItalianFormat.dateTime(previous.fetchedAt)))")
                    }
                    if let error = model.lastRefreshError {
                        Text("Ultimo tentativo fallito: \(error.errorDescription ?? "")")
                            .font(.system(size: 12)).foregroundColor(Theme.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button(model.isRefreshing ? "Aggiornamento…" : "Aggiorna ora") {
                        Task { await model.refreshPrice() }
                    }
                    .disabled(model.isRefreshing)
                }
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    Text("Aggiornamento").font(.headline)
                    Toggle("Aggiorna il prezzo all'avvio", isOn: Binding(
                        get: { model.state.update.refreshOnLaunch },
                        set: { model.setRefreshOnLaunch($0) }))
                    Stepper(value: Binding(
                        get: { model.state.update.staleAfterHours },
                        set: { model.setStaleAfterHours($0) }), in: 12...336, step: 12) {
                        Text("Segnala come vecchio un prezzo comunicato da oltre \(model.state.update.staleAfterHours) ore")
                    }
                }
                Divider()
                Text("Fonte: dati ufficiali del Ministero delle Imprese e del Made in Italy (Osservatorio prezzi carburanti, carburanti.mise.gov.it; in riserva l'open data mimit.gov.it). Il prezzo è quello comunicato dal gestore: in caso di dubbio fa fede il prezzo esposto alla pompa.")
                    .font(.system(size: 11)).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(title).foregroundColor(.secondary)
            Spacer()
            Text(value).multilineTextAlignment(.trailing).textSelection(.enabled)
        }
        .font(.system(size: 13))
    }
}
