import SwiftUI

/// Schermata principale per iPhone: stessa struttura della versione Mac
/// (prezzo ENI → autonomia → litri → costo), compattata perché resti visibile
/// anche con la tastiera numerica aperta.
struct IOSMainView: View {
    @EnvironmentObject private var model: FuelViewModel
    @FocusState private var rangeFieldFocused: Bool
    @State private var showSettings = false

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 10) {
                    if let warning = model.storageWarning {
                        warningBanner(warning)
                    }
                    priceCard
                    inputCard
                    resultCards
                    footnote
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .background(Theme.background.ignoresSafeArea())
            .refreshable { await model.refreshPrice() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("YARIS FUEL")
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .tracking(3)
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        Task { await model.refreshPrice() }
                    } label: {
                        if model.isRefreshing {
                            ProgressView()
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .disabled(model.isRefreshing)
                    .accessibilityLabel("Aggiorna prezzo ENI")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Impostazioni")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fine") { rangeFieldFocused = false }
                }
            }
            .sheet(isPresented: $showSettings) {
                IOSSettingsView().environmentObject(model)
            }
        }
        .navigationViewStyle(.stack)
        .tint(Theme.accent)
    }

    // MARK: Prezzo

    private var priceCard: some View {
        Card(padding: 14) {
            VStack(spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        SectionLabel(text: "ENI SELF · BENZINA")
                        Text(StationIdentity.displayAddress)
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    if let price = model.price {
                        Text(ItalianFormat.pricePerLiter(price.pricePerLiter))
                            .font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundColor(model.freshness.isWarning ? Theme.warning : .primary)
                    } else {
                        Text("— €/L")
                            .font(.system(size: 26, weight: .semibold, design: .rounded))
                            .foregroundColor(.secondary)
                    }
                }
                priceDates
                priceStatus
            }
        }
    }

    @ViewBuilder
    private var priceDates: some View {
        if let price = model.price {
            VStack(alignment: .leading, spacing: 1) {
                if let communicated = price.communicatedAt {
                    Text("Comunicato dal gestore: \(ItalianFormat.dateTime(communicated))")
                } else {
                    Text("Data di comunicazione non disponibile")
                }
                Text("Ultimo aggiornamento: \(ItalianFormat.dateTime(price.fetchedAt))")
            }
            .font(.system(size: 11))
            .foregroundColor(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var priceStatus: some View {
        if model.isRefreshing {
            Text("Aggiornamento in corso…")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            switch model.freshness {
            case .current:
                EmptyView()
            case .unavailable:
                StatusPill(icon: "exclamationmark.triangle.fill",
                           text: "Prezzo non disponibile. " + (model.lastRefreshError?.errorDescription ?? ""))
            case .notUpdated:
                StatusPill(icon: "wifi.slash",
                           text: "NON AGGIORNATO — ultimo prezzo salvato. " + (model.lastRefreshError?.errorDescription ?? ""))
            case .oldCommunication(let hours):
                StatusPill(icon: "clock",
                           text: "Il gestore non aggiorna il prezzo da \(hours / 24) giorni: potrebbe non essere attuale.")
            }
        }
    }

    // MARK: Autonomia

    private var inputCard: some View {
        Card(padding: 14) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    SectionLabel(text: "QUANTA AUTONOMIA HAI?")
                    Text("Km residui sul cruscotto")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                Spacer(minLength: 4)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    TextField("0", text: $model.rangeText)
                        .keyboardType(.numberPad)
                        .font(.system(size: 36, weight: .bold, design: .rounded).monospacedDigit())
                        .multilineTextAlignment(.center)
                        .frame(width: 104)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.fieldBackground))
                        .focused($rangeFieldFocused)
                        .accessibilityLabel("Autonomia residua in chilometri")
                    Text("km")
                        .font(.system(size: 18, weight: .medium, design: .rounded))
                        .foregroundColor(.secondary)
                }
            }
        }
        .onTapGesture { rangeFieldFocused = true }
    }

    // MARK: Risultati

    @ViewBuilder
    private var resultCards: some View {
        switch model.outcome {
        case .awaitingInput:
            placeholder("Inserisci i km residui per vedere litri e costo.")
        case .invalidInput(let message):
            placeholder(message, isWarning: true)
        case .notApplicable(let remaining, let reference):
            placeholder("Con \(ItalianFormat.kilometers(remaining)) la stima non è applicabile: supera l'autonomia di riferimento a pieno (\(ItalianFormat.kilometers(reference))) della calibrazione corrente. Aggiornala nelle Impostazioni.",
                        isWarning: true)
        case .estimate(let estimate):
            litersCard(estimate)
            costCard(estimate)
        }
    }

    private func litersCard(_ estimate: FuelEstimate) -> some View {
        Card(padding: 14) {
            VStack(spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    SectionLabel(text: "LITRI DA AGGIUNGERE")
                    Spacer()
                    Text(ItalianFormat.liters(estimate.liters))
                        .font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
                }
                if estimate.kmToFull == 0 {
                    Text("Il serbatoio risulta già pieno secondo la calibrazione.")
                        .font(.system(size: 11)).foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if estimate.exceedsNominalTank {
                    StatusPill(icon: "exclamationmark.triangle.fill",
                               text: "La stima supera il serbatoio nominale di 36 L: verifica la calibrazione.")
                }
            }
        }
    }

    private func costCard(_ estimate: FuelEstimate) -> some View {
        VStack(spacing: 6) {
            SectionLabel(text: "COSTO PER IL PIENO", color: Theme.heroText.opacity(0.85))
            if let cost = estimate.cost, let price = estimate.pricePerLiter {
                Text(ItalianFormat.euro(cost))
                    .font(.system(size: 60, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundColor(Theme.heroText)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text("\(ItalianFormat.liters(estimate.liters)) × \(ItalianFormat.pricePerLiter(price))")
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundColor(Theme.heroText.opacity(0.85))
                if model.freshness.isWarning {
                    Text("Prezzo non verificato adesso: costo indicativo")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Theme.heroText)
                }
            } else {
                Text("— €")
                    .font(.system(size: 60, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.heroText.opacity(0.6))
                Text("Costo non calcolabile: nessun prezzo ENI disponibile.")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.heroText.opacity(0.85))
            }
        }
        .padding(.vertical, 18)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous).fill(Theme.heroBackground))
        .accessibilityElement(children: .combine)
    }

    private func placeholder(_ message: String, isWarning: Bool = false) -> some View {
        Card(padding: 14) {
            HStack(spacing: 10) {
                if isWarning {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundColor(Theme.warning)
                }
                Text(message)
                    .font(.system(size: 14))
                    .foregroundColor(isWarning ? .primary : .secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func warningBanner(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
            Text(text).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button { model.storageWarning = nil } label: { Image(systemName: "xmark") }
        }
        .font(.system(size: 13))
        .foregroundColor(Theme.warning)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.warningBackground))
    }

    // MARK: Nota

    private var footnote: some View {
        let c = model.calibration
        return Text("Previsione basata sulla calibrazione personale: consumo stimato \(ItalianFormat.consumption(c.consumptionLitersPer100Km)), autonomia a pieno \(ItalianFormat.kilometers(c.referenceFullRangeKm)) (calibrata il \(ItalianFormat.date(c.calibratedAt))). Non è una misura certificata.")
            .font(.system(size: 11))
            .foregroundColor(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 8)
            .padding(.top, 4)
    }
}
