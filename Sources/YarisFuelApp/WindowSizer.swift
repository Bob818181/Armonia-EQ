import SwiftUI
import AppKit

/// Imposta la dimensione iniziale della finestra principale (macOS 12 non ha `.defaultSize`).
/// Al primo avvio la finestra è alta abbastanza da mostrare tutto, costo compreso;
/// poi macOS ricorda posizione e dimensione scelte dall'utente.
struct WindowSizer: NSViewRepresentable {
    let size: NSSize
    let autosaveName = "YarisFuelMainWindow"

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            if !window.setFrameUsingName(autosaveName) {
                var target = size
                if let visible = window.screen?.visibleFrame.size {
                    target.width = min(target.width, visible.width - 40)
                    target.height = min(target.height, visible.height - 40)
                }
                window.setContentSize(target)
                window.center()
            }
            window.setFrameAutosaveName(autosaveName)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
