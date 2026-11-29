import SwiftUI
import AppKit

/// Palette sobria con varianti per modalità chiara e scura (API disponibili da macOS 10.15/12).
enum Theme {
    static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
        NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: 1)
    }

    /// Sfondo della finestra.
    static let background = dynamic(light: rgb(244, 245, 247), dark: rgb(24, 25, 28))
    /// Sfondo delle schede.
    static let card = dynamic(light: rgb(255, 255, 255), dark: rgb(36, 38, 42))
    /// Bordo sottile delle schede.
    static let cardBorder = dynamic(light: rgb(226, 228, 232), dark: rgb(52, 55, 60))
    /// Colore principale (verde petrolio, sobrio).
    static let accent = dynamic(light: rgb(14, 110, 98), dark: rgb(72, 196, 172))
    /// Sfondo della scheda del costo, elemento più importante.
    static let heroBackground = dynamic(light: rgb(14, 110, 98), dark: rgb(28, 72, 66))
    static let heroText = dynamic(light: rgb(255, 255, 255), dark: rgb(236, 250, 246))
    /// Avvisi.
    static let warning = dynamic(light: rgb(176, 96, 0), dark: rgb(255, 184, 76))
    static let warningBackground = dynamic(light: rgb(255, 243, 224), dark: rgb(60, 44, 20))

    static let cornerRadius: CGFloat = 16
}

/// Contenitore a scheda con angoli arrotondati.
struct Card<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(20)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                    .fill(Theme.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                    .stroke(Theme.cardBorder, lineWidth: 1)
            )
    }
}

/// Etichetta in maiuscoletto spaziato ("ENI SELF", "LITRI DA AGGIUNGERE"…).
struct SectionLabel: View {
    let text: String
    var color: Color = .secondary

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .tracking(1.4)
            .foregroundColor(color)
    }
}
