import SwiftUI

/// Impostazioni per iPhone: le stesse della versione Mac (calibrazione e aggiornamento prezzo),
/// presentate come foglio. Tutta la logica (validazione, ricalibrazione, salvataggio) è nel codice comune.
struct IOSSettingsView: View {
    @EnvironmentObject private var model: FuelViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var beforeText = ""
    @State private var litersText = ""
    @State private var afterText = ""
    @State private var consumptionText = ""
    @State private var referenceText = ""
    @State private var message: String?
    @State private var messageIsError = false
    @State private var confirmReset = false

    var body: some View {
        NavigationView {
            Form {
                if let message = message {
                    Section {
                        Text(message)
                            .font(.system(size: 14))
                            .foregroundColor(messageIsError ? Theme.warning : Theme.accent)
                    }
                }
                currentCalibration
                fillUpSection
                manualSection
                Section {
                    Button("Ripristina calibrazione iniziale", role: .destructive) { confirmReset = true }
                }
                priceSection
                updateSection
                Section {
                    Text("Fonte: dati ufficiali del Ministero delle Imprese e del Made in Italy (Osservatorio prezzi carburanti, carburanti.mise.gov.it; in riserva l'open data mimit.gov.it). Il prezzo è quello comunicato dal gestore: in caso di dubbio fa fede il prezzo esposto alla pompa.")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle("Impostazioni")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fine") { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Chiudi tastiera") { hideKeyboard() }
                }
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
        .navigationViewStyle(.stack)
        .tint(Theme.accent)
    }

    // MARK: Sezioni

    private var currentCalibration: some View {
        let c = model.calibration
        return Section("Calibrazione attuale") {
            row("Consumo medio stimato", ItalianFormat.consumption(c.consumptionLitersPer100Km))
            row("Autonomia a pieno", ItalianFormat.kilometers(c.referenceFullRangeKm))
            row("Ultima calibrazione", ItalianFormat.date(c.calibratedAt))
            row("Metodo", c.methodDescription)
            row("Base della media", "\(ItalianFormat.number(c.accumulatedLiters, fractionDigits: 2)) L su \(ItalianFormat.number(c.accumulatedRangeKm, fractionDigits: 0)) km")
        }
    }

    private var fillUpSection: some View {
        Section {
            field("Autonomia prima (km)", text: $beforeText, placeholder: "97", keyboard: .numberPad)
            field("Litri inseriti", text: $litersText, placeholder: "25,370", keyboard: .decimalPad)
            field("Autonomia dopo (km)", text: $afterText, placeholder: "613", keyboard: .numberPad)
            Button("Applica rifornimento") { applyFillUp() }
        } header: {
            Text("Aggiungi un rifornimento")
        } footer: {
            Text("Dopo un pieno, inserisci l'autonomia del cruscotto prima e dopo e i litri erogati. Il consumo viene ricalcolato con media ponderata e l'autonomia dopo il pieno diventa il nuovo riferimento.")
        }
    }

    private var manualSection: some View {
        Section("Modifica manuale") {
            field("Consumo (L/100 km)", text: $consumptionText, placeholder: "4,885", keyboard: .decimalPad)
            field("Autonomia a pieno (km)", text: $referenceText, placeholder: "613", keyboard: .numberPad)
            Button("Salva valori") { applyManual() }
        }
    }

    private var priceSection: some View {
        Section("Prezzo ENI") {
            row("Impianto", "\(StationIdentity.displayName)\n\(StationIdentity.displayAddress)")
            row("ID impianto MIMIT", String(model.state.update.stationId))
            row("Carburante", "Benzina · self-service")
            if let price = model.price {
                row("Ultimo prezzo", ItalianFormat.pricePerLiter(price.pricePerLiter))
                row("Fonte", price.source.displayName)
                row("Comunicato dal gestore", price.communicatedAt.map(ItalianFormat.dateTime) ?? "non disponibile")
                row("Letto dall'app", ItalianFormat.dateTime(price.fetchedAt))
            } else {
                Text("Nessun prezzo salvato.").foregroundColor(.secondary)
            }
            if let previous = model.previousPrice {
                row("Prezzo precedente", ItalianFormat.pricePerLiter(previous.pricePerLiter))
            }
            if let error = model.lastRefreshError {
                Text("Ultimo tentativo fallito: \(error.errorDescription ?? "")")
                    .font(.system(size: 13))
                    .foregroundColor(Theme.warning)
            }
            Button(model.isRefreshing ? "Aggiornamento…" : "Aggiorna ora") {
                Task { await model.refreshPrice() }
            }
            .disabled(model.isRefreshing)
        }
    }

    private var updateSection: some View {
        Section("Aggiornamento") {
            Toggle("Aggiorna all'apertura dell'app", isOn: Binding(
                get: { model.state.update.refreshOnLaunch },
                set: { model.setRefreshOnLaunch($0) }))
            Stepper(value: Binding(
                get: { model.state.update.staleAfterHours },
                set: { model.setStaleAfterHours($0) }), in: 12...336, step: 12) {
                Text("Prezzo «vecchio» dopo \(model.state.update.staleAfterHours) ore")
            }
        }
    }

    // MARK: Helpers

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(title)
            Spacer()
            Text(value)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .font(.system(size: 15))
    }

    private func field(_ title: String, text: Binding<String>, placeholder: String, keyboard: UIKeyboardType) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(placeholder, text: text)
                .keyboardType(keyboard)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
        }
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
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
        hideKeyboard()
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
        hideKeyboard()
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
