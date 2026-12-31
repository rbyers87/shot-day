import SwiftUI
import UIKit

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { (traits: UITraitCollection) -> UIColor in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
    }
}

enum Theme {
    static let accent = Color(light: 0x0F7C86, dark: 0x4FD1C5)
    static let card = Color(light: 0xFFFFFF, dark: 0x15242B)
    static let late = Color(light: 0xC0392B, dark: 0xFF8A7A)

    static let background = LinearGradient(
        colors: [
            Color(light: 0xD6F1EE, dark: 0x0D2A30),
            Color(light: 0xF2F6FA, dark: 0x0A1216)
        ],
        startPoint: .top,
        endPoint: .bottom
    )
}

extension View {
    func cardStyle() -> some View {
        self
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: Color.black.opacity(0.06), radius: 12, y: 4)
    }

    func themedList() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
    }
}

/// Rounded icon used to identify a medication everywhere in the app.
struct MedicationBadge: View {
    let symbol: String
    let tint: TintChoice
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(tint.fill.gradient, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}
