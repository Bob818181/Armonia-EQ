import SwiftUI
import AppKit
#if canImport(YarisFuelCore)
import YarisFuelCore
#endif

/// Chiude l'app quando si chiude la finestra principale (app a finestra singola).
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct YarisFuelApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = FuelViewModel.live()

    var body: some Scene {
        WindowGroup("Yaris Fuel") {
            MainView()
                .environmentObject(model)
                .frame(minWidth: 400, idealWidth: 460, minHeight: 560, idealHeight: 780)
        }
        .commands {
            // Una sola finestra: niente "Nuova finestra".
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Prezzo") {
                Button("Aggiorna prezzo ENI") {
                    Task { await model.refreshPrice() }
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }

        Settings {
            SettingsView()
                .environmentObject(model)
        }
    }
}
