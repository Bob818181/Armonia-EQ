import SwiftUI
import AppKit
#if canImport(YarisFuelCore)
import YarisFuelCore
#endif

/// Schermata principale: prezzo ENI self, campo autonomia, litri e costo.
struct MainView: View {
    @EnvironmentObject private var model: FuelViewModel
    @FocusState private var rangeFieldFocused: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                if let warning = model.storageWarning {
                    WarningBanner(text: warning) { model.storageWarning = nil }
                }
                priceCard
                inputCard
                resultCards
                footnote
            }
            .padding(24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.background)
        // Finestra iniziale alta abbastanza da mostrare anche il costo senza scorrere.
        .background(WindowSizer(size: NSSize(width: 500, height: 880)))
        .task {
            await model.onLaunch()
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { rangeFieldFocused = true }
        }
    }

    // MARK: Intestazione

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("YARIS FUEL")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .tracking(3)
                Text(VehicleProfile.displayName)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
            Spacer()
            Button {
                Task { await model.refreshPrice() }
            } label: {
                if model.isRefreshing {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .buttonStyle(.borderless)
            .disabled(model.isRefreshing)
            .help("Aggiorna il prezzo ENI (⌘R)")

            Button {
                SettingsOpener.open()
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .help("Impostazioni e calibrazione (⌘,)")
        }
        .font(.system(size: 15))
    }

    // MARK: Prezzo

    private var priceCard: some View {
        Card {
            VStack(spacing: 8) {
                SectionLabel(text: "ENI SELF · BENZINA")
                if let price = model.price {
                    Text(ItalianFormat.pricePerLiter(price.pricePerLiter))
                        .font(.system(size: 34, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundColor(model.freshness.isWarning ? Theme.warning : .primary)
                        .textSelection(.enabled)
                } else {
                    Text("— €/L")
                        .font(.system(size: 34, weight: .semibold, design: .rounded))
                        .foregroundColor(.secondary)
                }
                Text(StationIdentity.displayAddress)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                priceStatus
            }
        }
    }

    @ViewBuilder
    private var priceStatus: some View {
        let freshness = model.freshness
        VStack(spacing: 4) {
            if let price = model.price {
                if let communicated = price.communicatedAt {
                    Text("Comunicato dal gestore: \(ItalianFormat.dateTime(communicated))")
                } else {
                    Text("Data di comunicazione non disponibile")
                }
                Text("Ultimo aggiornamento: \(ItalianFormat.dateTime(price.fetchedAt))")
            }
        }
        .font(.system(size: 11))
        .foregroundColor(.secondary)

        if model.isRefreshing {
            Text("Aggiornamento in corso…")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        } else {
            switch freshness {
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

    // MARK: Input

    private var inputCard: some View {
        Card {
            VStack(spacing: 10) {
                SectionLabel(text: "QUANTA AUTONOMIA HAI?")
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    TextField("0", text: $model.rangeText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 48, weight: .bold, design: .rounded).monospacedDigit())
                        .multilineTextAlignment(.center)
                        .frame(width: 150)
                        .focused($rangeFieldFocused)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Theme.background)
                        )
                    Text("km")
                        .font(.system(size: 22, weight: .medium, design: .rounded))
                        .foregroundColor(.secondary)
                }
                Text("Autonomia residua indicata sul cruscotto")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
        }
    }

    // MARK: Risultati

    @ViewBuilder
    private var resultCards: some View {
        switch model.outcome {
        case .awaitingInput:
            resultPlaceholder(message: "Inserisci i km residui per vedere litri e costo.")
        case .invalidInput(let message):
            resultPlaceholder(message: message, isWarning: true)
        case .notApplicable(let remaining, let reference):
            resultPlaceholder(message: "Con \(ItalianFormat.kilometers(remaining)) la stima non è applicabile: supera l'autonomia di riferimento a pieno (\(ItalianFormat.kilometers(reference))) della calibrazione corrente. Aggiorna la calibrazione nelle Impostazioni.",
                              isWarning: true)
        case .estimate(let estimate):
            litersCard(estimate)
            costCard(estimate)
        }
    }

    private func litersCard(_ estimate: FuelEstimate) -> some View {
        Card {
            VStack(spacing: 6) {
                SectionLabel(text: "LITRI DA AGGIUNGERE")
                Text(ItalianFormat.liters(estimate.liters))
                    .font(.system(size: 32, weight: .semibold, design: .rounded).monospacedDigit())
                    .textSelection(.enabled)
                if estimate.kmToFull == 0 {
                    Text("Il serbatoio risulta già pieno secondo la calibrazione.")
                        .font(.system(size: 11)).foregroundColor(.secondary)
                }
                if estimate.exceedsNominalTank {
                    StatusPill(icon: "exclamationmark.triangle.fill",
                               text: "La stima supera il serbatoio nominale di 36 L: verifica la calibrazione.")
                }
            }
        }
    }

    private func costCard(_ estimate: FuelEstimate) -> some View {
        VStack(spacing: 8) {
            SectionLabel(text: "COSTO PER IL PIENO", color: Theme.heroText.opacity(0.85))
            if let cost = estimate.cost, let price = estimate.pricePerLiter {
                Text(ItalianFormat.euro(cost))
                    .font(.system(size: 64, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundColor(Theme.heroText)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .textSelection(.enabled)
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
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.heroText.opacity(0.6))
                Text("Costo non calcolabile: nessun prezzo ENI disponibile.")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.heroText.opacity(0.85))
            }
        }
        .padding(.vertical, 24)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                .fill(Theme.heroBackground)
        )
    }

    private func resultPlaceholder(message: String, isWarning: Bool = false) -> some View {
        Card {
            HStack(spacing: 10) {
                if isWarning {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundColor(Theme.warning)
                }
                Text(message)
                    .font(.system(size: 13))
                    .foregroundColor(isWarning ? .primary : .secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Nota

    private var footnote: some View {
        let c = model.calibration
        return VStack(spacing: 4) {
            Text("Previsione basata sulla calibrazione personale: consumo stimato \(ItalianFormat.consumption(c.consumptionLitersPer100Km)), autonomia a pieno \(ItalianFormat.kilometers(c.referenceFullRangeKm)) (calibrata il \(ItalianFormat.date(c.calibratedAt))).")
            Text("Non è una misura certificata: può variare con stile di guida, temperatura e percorso.")
        }
        .font(.system(size: 11))
        .foregroundColor(.secondary)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 8)
    }
}

/// Piccolo avviso arrotondato.
struct StatusPill: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: icon)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundColor(Theme.warning)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Theme.warningBackground))
        .multilineTextAlignment(.leading)
    }
}

/// Avviso chiudibile (es. dati locali ripristinati).
struct WarningBanner: View {
    let text: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
            Text(text).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(action: onDismiss) { Image(systemName: "xmark") }
                .buttonStyle(.borderless)
        }
        .font(.system(size: 12))
        .foregroundColor(Theme.warning)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.warningBackground))
    }
}

/// Apre la finestra Impostazioni (selettore valido su macOS 12; quello di macOS 13+ come riserva).
enum SettingsOpener {
    static func open() {
        NSApp.activate(ignoringOtherApps: true)
        if !NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil) {
            _ = NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        }
    }
}
