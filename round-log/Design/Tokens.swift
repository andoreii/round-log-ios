import SwiftUI
import CoreText

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }

    static let bg = Color(hex: 0xFBFBFA)
    static let card = Color(hex: 0xF0F0EE)
    static let ink = Color(hex: 0x111111)
    static let inkSoft = Color(hex: 0x3A3A38)
    static let muted = Color(hex: 0x6F6F6B)
    static let label = Color(hex: 0x6B6B68)
    static let faint = Color(hex: 0xB4B4B0)
    static let faint2 = Color(hex: 0xBDBDB9)
    static let unsetNum = Color(hex: 0xC4C4C0)
    static let hairline = Color.black.opacity(0.08)
    static let accent = Color(hex: 0xEE7A2F)
    static let accentText = Color(hex: 0xC2560F)
    static let good = Color(hex: 0x1E9E5A)
    static let goodText = Color(hex: 0x17824A)
    static let goodPill = Color(red: 31 / 255, green: 160 / 255, blue: 90 / 255, opacity: 0.13)
    static let bad = Color(hex: 0xD64535)
    static let badText = Color(hex: 0xC0392B)
    static let badPill = Color(red: 214 / 255, green: 60 / 255, blue: 48 / 255, opacity: 0.11)
    static let outOfBounds = Color(hex: 0x8E1F1A)
    static let greenSurface = Color(hex: 0xCFE3C1)
    static let greenRing = Color(hex: 0xE1ECD8)
    static let greenInk = Color(hex: 0x1F3A14)
    static let bunker = Color(hex: 0xE3C88E)
    static let hazard = Color(hex: 0x5B8FD8)
    static let danger = Color(hex: 0xB3401A)
}

enum Typeface {
    static func registerBundledFonts() {
        let urls = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []
        for url in urls { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
        hasInter = UIFont(name: "Inter-Regular", size: 12) != nil
        hasMono = UIFont(name: "JetBrainsMono-Regular", size: 12) != nil
    }

    static func styleNavigationBars() {
        let ink = UIColor(red: 0x11 / 255, green: 0x11 / 255, blue: 0x11 / 255, alpha: 1)
        let large = UIFont(name: "Inter-SemiBold", size: 32) ?? .systemFont(ofSize: 32, weight: .semibold)
        let inline = UIFont(name: "Inter-SemiBold", size: 17) ?? .systemFont(ofSize: 17, weight: .semibold)
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: large, .kern: -1, .foregroundColor: ink]
        bar.titleTextAttributes = [.font: inline, .kern: -0.2, .foregroundColor: ink]
        bar.tintColor = ink
    }

    static var hasInter = false
    static var hasMono = false
}

extension Font {
    static func inter(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        guard Typeface.hasInter else { return .system(size: size, weight: weight) }
        let face: String
        switch weight {
        case .ultraLight, .thin, .light: face = "Light"
        case .medium: face = "Medium"
        case .semibold: face = "SemiBold"
        case .bold, .heavy, .black: face = "ExtraBold"
        default: face = "Regular"
        }
        if let style = textStyle(for: size) { return .custom("Inter-\(face)", size: size, relativeTo: style) }
        return .custom("Inter-\(face)", fixedSize: size)
    }

    private static func textStyle(for size: CGFloat) -> Font.TextStyle? {
        switch size {
        case ..<12: .caption2
        case ..<14: .footnote
        case ..<16: .subheadline
        case ..<18: .body
        case ..<21: .title3
        default: nil
        }
    }

    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        guard Typeface.hasMono else { return .system(size: size, weight: weight, design: .monospaced) }
        let face = weight == .regular || weight == .light ? "JetBrainsMono-Regular" : "JetBrainsMono-Medium"
        return size <= 13 ? .custom(face, size: size, relativeTo: .caption2) : .custom(face, fixedSize: size)
    }
}

extension View {
    func monoLabel(_ size: CGFloat = 10, tracking: CGFloat = 1.3, color: Color = .label) -> some View {
        font(.mono(size)).tracking(tracking).foregroundStyle(color).textCase(.uppercase)
    }

    func heroTitle() -> some View {
        font(.inter(38, .heavy)).tracking(-1.4).textCase(.uppercase).foregroundStyle(Color.ink)
    }
}

extension Animation {
    static let logSpring = Animation.spring(response: 0.48, dampingFraction: 0.76)
    static let pressSpring = Animation.spring(response: 0.3, dampingFraction: 0.55)
}
