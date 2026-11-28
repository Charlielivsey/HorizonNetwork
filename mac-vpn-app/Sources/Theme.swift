import SwiftUI
import AppKit
import CoreText

/// Current HN interface: fixed charcoal surfaces, white type and lavender actions.
/// The independent SAT product icon and native menu-bar assets are retained.
enum Theme {
    // HN Group palette.
    static let pink = Color(hex: 0xE97DE8)
    static let purple = Color(hex: 0x5514B4)
    static let yellow = Color(hex: 0xE3E65B)
    static let teal = Color(hex: 0x3E9BA3)
    static let plum = Color(hex: 0x7A1F6C)
    static let raspberry = Color(hex: 0xC2306B)
    static let green = Color(hex: 0x5FAE7B)
    static let navy = Color(hex: 0x1C2135)

    // Fixed surfaces and text, matching the current staff workspace.
    static let background = Color.dynamic(light: 0x252629, dark: 0x252629)
    static let sidebar = Color.dynamic(light: 0x252629, dark: 0x252629)
    static let surface = Color.dynamic(light: 0x303136, dark: 0x303136)
    static let surface2 = Color.dynamic(light: 0x393A40, dark: 0x393A40)
    static let text = Color.dynamic(light: 0xFFFFFF, dark: 0xFFFFFF)
    static let muted = Color.dynamic(light: 0xBEBAC8, dark: 0xBEBAC8)
    static let border = Color.dynamic(light: 0x484650, dark: 0x484650)
    static let accent = Color.dynamic(light: 0xC5A8F5, dark: 0xC5A8F5)
    static let accentSoft = Color.dynamic(light: 0x40384E, dark: 0x40384E)
    static let success = Color.dynamic(light: 0x83D4AF, dark: 0x83D4AF)
    static let danger = Color.dynamic(light: 0xF28AA8, dark: 0xF28AA8)

    /// The eight-colour HN stripe, with its proportions.
    static let stripe: [(Color, CGFloat)] = [(pink, 14), (purple, 14), (yellow, 6), (teal, 20), (plum, 10), (raspberry, 10), (green, 13), (navy, 13)]

    // Deep night tones for the hero panels, and the brand gradients.
    static let night = Color(hex: 0x0D0B1F)
    static let nightRaised = Color(hex: 0x1B1640)
    static let violet = Color(hex: 0x7B3FF2)
    static let brand = LinearGradient(colors: [Color(hex: 0x6A1FD8), Theme.purple, Color(hex: 0x2B0D6B)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let heroOn = LinearGradient(colors: [Color(hex: 0x2A0F6E), Color(hex: 0x16124A), Color(hex: 0x0E2A3A)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let heroOff = LinearGradient(colors: [Color(hex: 0x17152B), Color(hex: 0x100E22)], startPoint: .topLeading, endPoint: .bottomTrailing)
    /// The HN stripe's colours as a ring (for the connect orb).
    static let ring = AngularGradient(colors: [pink, purple, teal, green, yellow, raspberry, pink], center: .center)
    static let radius: CGFloat = 14

    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom("Plus Jakarta Sans", size: size).weight(weight)
    }

    /// Makes the bundled Plus Jakarta Sans available to the app.
    static func registerFont() {
        guard let url = Bundle.main.url(forResource: "PlusJakartaSans", withExtension: "ttf") else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}

/// The HN stripe as a bar.
struct HNStripe: View {
    var body: some View {
        GeometryReader { geo in
            let total = Theme.stripe.reduce(0) { $0 + $1.1 }
            HStack(spacing: 0) {
                ForEach(0..<Theme.stripe.count, id: \.self) { i in
                    Theme.stripe[i].0.frame(width: geo.size.width * Theme.stripe[i].1 / total)
                }
            }
        }
    }
}

/// Decode bundled artwork once, rather than rereading PNGs during every focus/state update.
enum BundledArt {
    private static let images: [String: NSImage] = {
        var result: [String: NSImage] = [:]
        for name in ["wordmark", "wordmark-white", "AppIcon", "MenuBarTemplate@2x", "MenuBarConnectedTemplate@2x"] {
            if let url = Bundle.main.url(forResource: name, withExtension: "png"), let image = NSImage(contentsOf: url) {
                if name.hasPrefix("MenuBar") { image.size = NSSize(width: 22, height: 20); image.isTemplate = true }
                result[name] = image
            }
        }
        return result
    }()
    static func image(_ name: String) -> NSImage? { images[name] }
}

/// The approved HN Group wordmark, light or dark.
struct HNWordmark: View {
    @Environment(\.colorScheme) private var scheme
    let height: CGFloat
    init(height: CGFloat = 30) { self.height = height }
    var body: some View {
        if let image = BundledArt.image("wordmark-white") {
            Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit).frame(height: height)
                .accessibilityLabel("HN Group")
        } else {
            Text("HN Group").font(Theme.font(height * 0.6, .bold))
        }
    }
}

/// A rounded HN card.
struct Card<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.border.opacity(0.8)))
    }
}

/// The new terminal/lock mark, rendered as a native template for either menu-bar appearance.
struct MenuBarMark: View {
    let connected: Bool
    let busy: Bool
    private var image: NSImage? {
        BundledArt.image(connected ? "MenuBarConnectedTemplate@2x" : "MenuBarTemplate@2x")
    }
    var body: some View {
        Group {
            if let image = image {
                Image(nsImage: image).renderingMode(.template)
            } else {
                Image(systemName: "terminal")
            }
        }
        .frame(width: 22, height: 20)
        .opacity(busy ? 0.6 : 1)
    }
}

/// The HN Secure Access Terminal application mark.
struct AppMark: View {
    var size: CGFloat = 34
    var body: some View {
        Group {
            if let image = BundledArt.image("AppIcon") {
                Image(nsImage: image).resizable().scaledToFit()
            } else {
                Image(systemName: "terminal.fill").resizable().scaledToFit().foregroundStyle(Theme.purple)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: Theme.purple.opacity(0.35), radius: size * 0.2, y: size * 0.08)
        .accessibilityHidden(true)
    }
}

/// HN actions use charcoal type on lavender, with outlined secondary controls.
struct HNButtonStyle: ButtonStyle {
    let primary: Bool
    let wide: Bool
    init(primary: Bool = true, wide: Bool = false) { self.primary = primary; self.wide = wide }
    func makeBody(configuration: Configuration) -> some View {
        HNButtonLabel(configuration: configuration, primary: primary, wide: wide)
    }
}

private struct HNButtonLabel: View {
    let configuration: ButtonStyleConfiguration
    let primary: Bool
    let wide: Bool
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        configuration.label.font(Theme.font(12, .semibold))
            .foregroundStyle(primary ? Color(hex: 0x252629) : Theme.text)
            .padding(.horizontal, 16).frame(maxWidth: wide ? .infinity : nil, minHeight: 40)
            .background(RoundedRectangle(cornerRadius: 12).fill(primary ? AnyShapeStyle(AccessDesign.fill) : AnyShapeStyle(Theme.surface2)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(primary ? Color.white.opacity(0.14) : Theme.border))
            .opacity(enabled ? (configuration.isPressed ? 0.78 : 1) : 0.45)
    }
}

/// A small coloured label, like the portal's badges.
struct Badge: View {
    let text: String
    var colour: Color = Theme.accent
    var body: some View {
        Text(text).font(Theme.font(11, .bold)).textCase(.uppercase).tracking(0.6)
            .foregroundStyle(colour)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(colour.opacity(0.16)))
            .overlay(Capsule().strokeBorder(colour.opacity(0.28)))
    }
}
