import SwiftUI

/// Punto d'ingresso dell'app iPhone. Riutilizza `FuelViewModel` e tutto `YarisFuelCore`
/// della versione Mac (stessi file sorgente, nessuna copia).
@main
struct YarisFuelIOSApp: App {
    @StateObject private var model = FuelViewModel.live()
    @Environment(\.scenePhase) private var scenePhase
    @State private var lastAutomaticRefresh: Date?

    var body: some Scene {
        WindowGroup {
            IOSMainView()
                .environmentObject(model)
        }
        .onChange(of: scenePhase) { phase in
            // Su iPhone le app restano sospese in memoria: "all'avvio" equivale a "ogni volta che
            // l'app torna in primo piano". Stessa regola del Mac (impostazione refreshOnLaunch),
            // al massimo una volta ogni 10 minuti.
            guard phase == .active else { return }
            if let last = lastAutomaticRefresh, Date().timeIntervalSince(last) < 600 { return }
            lastAutomaticRefresh = Date()
            Task { await model.onLaunch() }
        }
    }
}
