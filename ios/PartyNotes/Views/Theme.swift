import SwiftUI
import BACKit

/// Dark nightlife look: near-black violet background, neon pink / violet / cyan accents.
/// Presentation only. No logic, labels, or formulas live here.
enum Theme {
    static let bgTop = Color(red: 0.10, green: 0.04, blue: 0.20)
    static let bgBottom = Color(red: 0.02, green: 0.01, blue: 0.06)
    static let card = Color.white.opacity(0.07)
    static let cardStroke = Color.white.opacity(0.10)

    static let pink = Color(red: 1.00, green: 0.25, blue: 0.70)
    static let violet = Color(red: 0.62, green: 0.36, blue: 1.00)
    static let cyan = Color(red: 0.20, green: 0.92, blue: 0.95)
    static let lime = Color(red: 0.55, green: 1.00, blue: 0.45)
    static let amber = Color(red: 1.00, green: 0.75, blue: 0.20)
    static let danger = Color(red: 1.00, green: 0.30, blue: 0.40)

    static let neon = LinearGradient(colors: [pink, violet], startPoint: .leading, endPoint: .trailing)

    /// Accent color for a level label. Color only; the label text itself is unchanged.
    static func color(for label: BACLabel) -> Color {
        switch label {
        case .sober: return lime
        case .buzzed: return cyan
        case .tipsy: return amber
        case .drunk: return pink
        case .veryDrunk, .blackoutRisk, .dangerous: return danger
        }
    }
}

/// Full-screen gradient with soft neon glows.
struct NightBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.bgTop, Theme.bgBottom], startPoint: .top, endPoint: .bottom)
            Circle().fill(Theme.pink.opacity(0.22)).frame(width: 320).blur(radius: 90).offset(x: -140, y: -300)
            Circle().fill(Theme.violet.opacity(0.22)).frame(width: 300).blur(radius: 90).offset(x: 150, y: 260)
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Dark themed List or Form: hidden system background, gradient behind, dark nav bar.
    func nightScreen() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(NightBackground())
            .toolbarBackground(.hidden, for: .navigationBar)
            .tint(Theme.pink)
            .preferredColorScheme(.dark)
    }

    /// Translucent card row for a Section's content.
    func nightRow() -> some View {
        listRowBackground(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.card)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.cardStroke))
                .padding(.vertical, 2)
        )
    }

    /// Row with no card, for hero content and big buttons.
    func plainRow() -> some View {
        listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
    }

    /// Small neon-glow text for headers and values.
    func neonGlow(_ color: Color, radius: CGFloat = 12) -> some View {
        shadow(color: color.opacity(0.7), radius: radius)
    }
}

/// Filled neon button for the main action on a screen.
struct NeonButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Theme.neon, in: Capsule())
            .shadow(color: Theme.pink.opacity(enabled ? 0.55 : 0), radius: 14, y: 2)
            .opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.35)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

/// Outlined neon button for secondary actions.
struct GhostButtonStyle: ButtonStyle {
    var color: Color = Theme.cyan
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .overlay(Capsule().stroke(color.opacity(0.8), lineWidth: 1.5))
            .background(color.opacity(configuration.isPressed ? 0.15 : 0.05), in: Capsule())
            .opacity(enabled ? 1 : 0.35)
    }
}

/// Small colored pill, used for flags like "Unsure".
struct Pill: View {
    let text: String
    var color: Color = Theme.amber
    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(color.opacity(0.15), in: Capsule())
    }
}
