import SwiftUI
import UIKit

/// Stessa palette della versione Mac (stessi valori RGB), con UIColor dinamici per chiaro/scuro.
enum Theme {
    static func dynamic(light: UIColor, dark: UIColor) -> Color {
        Color(UIColor { traits in traits.userInterfaceStyle == .dark ? dark : light })
    }

    static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> UIColor {
        UIColor(red: r / 255, green: g / 255, blue: b / 255, alpha: 1)
    }

    static let background = dynamic(light: rgb(244, 245, 247), dark: rgb(0, 0, 0))
    static let card = dynamic(light: rgb(255, 255, 255), dark: rgb(28, 28, 30))
    static let cardBorder = dynamic(light: rgb(226, 228, 232), dark: rgb(44, 44, 46))
    static let accent = dynamic(light: rgb(14, 110, 98), dark: rgb(72, 196, 172))
    static let heroBackground = dynamic(light: rgb(14, 110, 98), dark: rgb(28, 72, 66))
    static let heroText = dynamic(light: rgb(255, 255, 255), dark: rgb(236, 250, 246))
    static let warning = dynamic(light: rgb(176, 96, 0), dark: rgb(255, 184, 76))
    static let warningBackground = dynamic(light: rgb(255, 243, 224), dark: rgb(60, 44, 20))
    static let fieldBackground = dynamic(light: rgb(244, 245, 247), dark: rgb(44, 44, 46))

    static let cornerRadius: CGFloat = 16
}

struct Card<Content: View>: View {
    let content: Content
    var padding: CGFloat = 16

    init(padding: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous).stroke(Theme.cardBorder, lineWidth: 1))
    }
}

struct SectionLabel: View {
    let text: String
    var color: Color = .secondary

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .tracking(1.2)
            .foregroundColor(color)
    }
}

struct StatusPill: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: icon)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundColor(Theme.warning)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.warningBackground))
        .multilineTextAlignment(.leading)
    }
}
