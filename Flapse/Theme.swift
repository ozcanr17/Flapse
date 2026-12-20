import SwiftUI
import UIKit

struct ThemePalette: Equatable {
    let accent: Color
    let secondary: Color
    let canvas: Color
    let surface: Color
    let ink: Color
    let inkMuted: Color
    var isGlass: Bool = false
    var glow: Color? = nil
    var accentWash: Color? = nil

    var hasTonalSurfaces: Bool { accentWash != nil }

    func projectAccent(for category: ProjectCategory) -> Color {
        hasTonalSurfaces ? accent : Theme.accent(for: category)
    }

    func coverWash(for category: ProjectCategory) -> Color? {
        guard let accentWash else { return nil }
        switch category {
        case .plant, .pet, .interiorDecor, .video:
            return surface.mix(with: secondary, by: 0.12)
        case .other, .selfPortrait, .fitness:
            return surface
        default:
            return accentWash
        }
    }
}

struct FilledControlColors {
    let foreground: Color
    let background: Color

    init(tint: Color, colorScheme: ColorScheme) {
        let style: UIUserInterfaceStyle = colorScheme == .dark ? .dark : .light
        let source = UIColor(tint).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        let luminance = source.relativeLuminance
        if luminance >= 0.80 && source.hasPaleComponents {
            foreground = Color(hex: "17171A")
            background = Color(uiColor: source)
        } else {
            foreground = .white
            let maxLuminance: CGFloat = 0.16
            if luminance <= maxLuminance {
                background = Color(uiColor: source)
                return
            }
            var lower: CGFloat = 0
            var upper: CGFloat = 1
            for _ in 0..<10 {
                let fraction = (lower + upper) / 2
                if source.blended(with: .black, fraction: fraction).relativeLuminance > maxLuminance {
                    lower = fraction
                } else {
                    upper = fraction
                }
            }
            background = Color(uiColor: source.blended(with: .black, fraction: upper))
        }
    }
}

enum AppTheme: String, CaseIterable, Identifiable {
    case filmNegative = "film_negative"
    case paper
    case coastal
    case cyber
    case darkroom
    case fjord

    static let storageKey = "appTheme"

    var id: String { rawValue }

    var preferredColorScheme: ColorScheme? {
        switch self {
        case .filmNegative, .paper, .coastal: .light
        case .fjord, .cyber, .darkroom: .dark
        }
    }

    static func resolved(storedID: String) -> AppTheme {
        if let exact = AppTheme(rawValue: storedID) { return exact }
        switch storedID {
        case "daylight": return .coastal
        case "bright": return .paper
        case "lavender": return .filmNegative
        default: return .filmNegative
        }
    }
}

struct ThemeConfiguration: Equatable {
    let palette: ThemePalette
    let preferredColorScheme: ColorScheme
}

enum ThemePreference {
    static let customEnabledKey = "customTheme.enabled"
    static let primaryHexKey = "customTheme.primaryHex"
    static let secondaryHexKey = "customTheme.secondaryHex"
    static let defaultPrimaryHex = "F3F0EA"
    static let defaultSecondaryHex = "2E8B57"

    static func configuration(
        themeID: String,
        customEnabled: Bool,
        primaryHex: String,
        secondaryHex: String
    ) -> ThemeConfiguration {
        guard customEnabled else {
            let theme = AppTheme.resolved(storedID: themeID)
            return ThemeConfiguration(
                palette: theme.palette,
                preferredColorScheme: theme.preferredColorScheme ?? .light
            )
        }

        let primary = UIColor(hex: normalized(primaryHex, fallback: defaultPrimaryHex))
        let accent = UIColor(hex: normalized(secondaryHex, fallback: defaultSecondaryHex))
        let isDark = primary.relativeLuminance < 0.42
        let surface = primary.blended(with: .white, fraction: isDark ? 0.09 : 0.68)
        let secondary = accent.blended(with: isDark ? .white : .black, fraction: 0.2)

        return ThemeConfiguration(
            palette: ThemePalette(
                accent: Color(uiColor: accent),
                secondary: Color(uiColor: secondary),
                canvas: Color(uiColor: primary),
                surface: Color(uiColor: surface),
                ink: Color(hex: isDark ? "F5F5F7" : "17171A"),
                inkMuted: Color(hex: isDark ? "B3B3BB" : "66666E"),
                glow: Color(uiColor: accent)
            ),
            preferredColorScheme: isDark ? .dark : .light
        )
    }

    private static func normalized(_ hex: String, fallback: String) -> String {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted).uppercased()
        guard cleaned.count == 6, UInt64(cleaned, radix: 16) != nil else { return fallback }
        return cleaned
    }
}

extension EnvironmentValues {
    @Entry var theme: ThemePalette = AppTheme.filmNegative.palette
}

enum Theme {

    static let brand = Color(light: "2E8B57", dark: "5FD98A")

    private static let categoryAccents: [ProjectCategory: Color] = [
        .selfPortrait: Color(light: "2E8B57", dark: "5FD98A"),
        .person:       Color(light: "5E5CE6", dark: "9D9BF5"),
        .child:        Color(light: "B8637A", dark: "E79CAE"),
        .plant:        Color(light: "4C7A52", dark: "8FC79A"),
        .hairAndBeard: Color(light: "8A6A4E", dark: "C9A97D"),
        .pet:          Color(light: "5B7FBF", dark: "94B4F2"),
        .fitness:      Color(light: "B0722E", dark: "E0A468"),
        .pregnancy:    Color(light: "9A5BA6", dark: "C99BD6"),
        .baby:         Color(light: "3E8E9E", dark: "7FC3D1"),
        .outfit:       Color(light: "B0568A", dark: "D98BB8"),
        .interiorDecor: Color(light: "82715B", dark: "C7B69E"),
        .sports:       Color(light: "28716C", dark: "75C3B5"),
        .coupleMode:   Color(light: "C2566B", dark: "F191A6"),
        .video:        Color(light: "5B6B8A", dark: "9AAAD1"),
        .other:        Color(light: "6E675E", dark: "B3ABA0")
    ]

    static func accent(for category: ProjectCategory) -> Color {
        categoryAccents[category] ?? Color(light: "6E675E", dark: "B3ABA0")
    }

    static func icon(for category: ProjectCategory) -> String {
        switch category {
        case .selfPortrait: "person.crop.circle"
        case .person:       "person.fill"
        case .child:        "figure.child"
        case .plant:        "leaf.fill"
        case .hairAndBeard: "scissors"
        case .pet:          "pawprint.fill"
        case .fitness:      "dumbbell.fill"
        case .pregnancy:    "figure.stand"
        case .baby:         "stroller.fill"
        case .outfit:       "tshirt.fill"
        case .interiorDecor: "sofa.fill"
        case .sports:       "sportscourt.fill"
        case .coupleMode:   "person.2.fill"
        case .video:        "video.fill"
        case .other:        "sparkles"
        }
    }

    static func headline(_ size: CGFloat = 20) -> Font {
        if size >= 24 { return .title2.weight(.bold) }
        if size >= 20 { return .title3.weight(.semibold) }
        return .headline.weight(.semibold)
    }
    static func body(_ size: CGFloat = 16) -> Font {
        size <= 15 ? .callout : .body
    }
    static func caption(_ size: CGFloat = 13) -> Font {
        size >= 14 ? .footnote.weight(.medium) : .caption.weight(.medium)
    }
    static func stamp(_ size: CGFloat = 15, weight: Font.Weight = .semibold) -> Font {
        (size >= 17 ? Font.body : Font.callout).monospaced().weight(weight)
    }

    static let cornerRadius: CGFloat = 20
}

extension Color {
    init(hex: String) {
        self.init(uiColor: UIColor(hex: hex))
    }

    var hexRGB: String? {
        let color = UIColor(self).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        return String(
            format: "%02X%02X%02X",
            Int(round(red * 255)),
            Int(round(green * 255)),
            Int(round(blue * 255))
        )
    }

    init(light: String, dark: String) {
        self.init(uiColor: UIColor { trait in
            UIColor(hex: trait.userInterfaceStyle == .dark ? dark : light)
        })
    }

    func mix(with other: Color, by fraction: Double) -> Color {
        let f = min(max(fraction, 0), 1)
        let a = UIColor(self)
        let b = UIColor(other)
        var ar: CGFloat = 0, ag: CGFloat = 0, ab: CGFloat = 0, aa: CGFloat = 0
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        a.getRed(&ar, green: &ag, blue: &ab, alpha: &aa)
        b.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        return Color(
            red: ar + (br - ar) * f,
            green: ag + (bg - ag) * f,
            blue: ab + (bb - ab) * f,
            opacity: aa + (ba - aa) * f
        )
    }
}

private extension UIColor {
    convenience init(hex: String) {
        let value = UInt64(hex, radix: 16) ?? 0
        let r = CGFloat((value & 0xFF0000) >> 16) / 255
        let g = CGFloat((value & 0x00FF00) >> 8) / 255
        let b = CGFloat(value & 0x0000FF) / 255
        self.init(red: r, green: g, blue: b, alpha: 1)
    }

    var relativeLuminance: CGFloat {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return 0 }

        func channel(_ value: CGFloat) -> CGFloat {
            value <= 0.04045
                ? value / 12.92
                : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(red) + 0.7152 * channel(green) + 0.0722 * channel(blue)
    }

    var hasPaleComponents: Bool {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        return getRed(&red, green: &green, blue: &blue, alpha: nil) && min(red, green, blue) >= 0.78
    }

    func blended(with other: UIColor, fraction: CGFloat) -> UIColor {
        let amount = min(max(fraction, 0), 1)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        var otherRed: CGFloat = 0
        var otherGreen: CGFloat = 0
        var otherBlue: CGFloat = 0
        var otherAlpha: CGFloat = 0
        guard getRed(&red, green: &green, blue: &blue, alpha: &alpha),
              other.getRed(&otherRed, green: &otherGreen, blue: &otherBlue, alpha: &otherAlpha) else {
            return self
        }
        return UIColor(
            red: red + (otherRed - red) * amount,
            green: green + (otherGreen - green) * amount,
            blue: blue + (otherBlue - blue) * amount,
            alpha: alpha + (otherAlpha - alpha) * amount
        )
    }
}

struct LiquidGlassStyle<S: InsettableShape>: ViewModifier {
    var shape: S
    var tint: Color? = nil
    var interactive: Bool = false
    var scrimOpacity: Double = 0
    var clear: Bool = false
    var opaqueFallback: Color? = nil
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(shape: S, tint: Color? = nil, interactive: Bool = false, scrimOpacity: Double = 0,
         clear: Bool = false, opaqueFallback: Color? = nil) {
        self.shape = shape
        self.tint = tint
        self.interactive = interactive
        self.scrimOpacity = scrimOpacity
        self.clear = clear
        self.opaqueFallback = opaqueFallback
    }

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(shape.fill(opaqueFallback ?? theme.surface))
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(theme.inkMuted.opacity(0.16), lineWidth: 0.5)
                }
        } else if #available(iOS 26.0, *) {
            content
                .clipShape(shape)
                .glassEffect(glass, in: shape)
                .overlay {
                    if !clear && scrimOpacity == 0 {
                        shape.strokeBorder(
                            .white.opacity(colorScheme == .dark ? 0.15 : 0.34),
                            lineWidth: 0.5
                        )
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }
        } else {
            content
                .background {
                    if let tint {
                        ZStack {
                            shape.fill(.ultraThinMaterial)
                            shape.fill(tint)
                        }
                        .overlay {
                            LinearGradient(
                                colors: [.white.opacity(0.06), .clear],
                                startPoint: .top, endPoint: .bottom
                            )
                            .clipShape(shape)
                        }
                    } else {
                        ZStack {
                            shape.fill(.ultraThinMaterial)
                            if scrimOpacity > 0 {
                                shape.fill(theme.surface.opacity(scrimOpacity))
                            }
                        }
                        .overlay {
                            shape.strokeBorder(
                                LinearGradient(
                                    colors: [.white.opacity(0.28), .white.opacity(0.05), .white.opacity(0.16)],
                                    startPoint: .topLeading, endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.8
                            )
                        }
                    }
                }
                .clipShape(shape)
                .shadow(color: .black.opacity(0.08), radius: 12, x: 0, y: 4)
        }
    }

    @available(iOS 26.0, *)
    private var glass: Glass {
        var glass: Glass = clear ? .clear : .regular
        if let tint {
            glass = glass.tint(tint)
        } else if scrimOpacity > 0 {
            glass = glass.tint(theme.surface.opacity(scrimOpacity))
        } else if !clear {
            glass = glass.tint(theme.surface.opacity(interactive ? 0.16 : 0.24))
        }
        if interactive { glass = glass.interactive() }
        return glass
    }
}

struct CardBackground: ViewModifier {
    @Environment(\.theme) private var theme

    private var surfaceTint: Color {
        if #available(iOS 26.0, *) {
            return theme.surface.opacity(0.36)
        }
        return theme.surface.opacity(0.60)
    }

    func body(content: Content) -> some View {
        if theme.hasTonalSurfaces {
            content.modifier(LiquidGlassStyle(
                shape: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous),
                tint: surfaceTint,
                opaqueFallback: theme.surface
            ))
        } else {
            content.liquidGlassStyle()
        }
    }
}

extension View {
    func liquidGlassStyle(
        cornerRadius: CGFloat = Theme.cornerRadius,
        tint: Color? = nil,
        interactive: Bool = false,
        scrimOpacity: Double = 0,
        clear: Bool = false
    ) -> some View {
        modifier(
            LiquidGlassStyle(
                shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous),
                tint: tint,
                interactive: interactive,
                scrimOpacity: scrimOpacity,
                clear: clear
            )
        )
    }

    func liquidGlassCapsule(tint: Color? = nil, interactive: Bool = false, scrimOpacity: Double = 0, clear: Bool = false) -> some View {
        modifier(LiquidGlassStyle(shape: Capsule(), tint: tint, interactive: interactive, scrimOpacity: scrimOpacity, clear: clear))
    }

    func liquidGlassCircle(tint: Color? = nil, interactive: Bool = false, scrimOpacity: Double = 0, clear: Bool = false) -> some View {
        modifier(LiquidGlassStyle(shape: Circle(), tint: tint, interactive: interactive, scrimOpacity: scrimOpacity, clear: clear))
    }

    func liquidGlassBar(cornerRadius: CGFloat = Theme.cornerRadius, interactive: Bool = false) -> some View {
        liquidGlassStyle(cornerRadius: cornerRadius, interactive: interactive, scrimOpacity: 0.08)
    }

    func liquidGlassBarCapsule(interactive: Bool = false) -> some View {
        liquidGlassCapsule(interactive: interactive, scrimOpacity: 0.08)
    }

    func liquidGlassBarCircle(interactive: Bool = false) -> some View {
        liquidGlassCircle(interactive: interactive, scrimOpacity: 0.08)
    }

    func cardStyle() -> some View { modifier(CardBackground()) }
    func glassSurface(cornerRadius: CGFloat = 18, tint: Color) -> some View {
        modifier(GlassSurface(cornerRadius: cornerRadius, tint: tint))
    }
}

struct GlassSurface: ViewModifier {
    var cornerRadius: CGFloat = 18
    var tint: Color

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return content
            .background {
                shape.fill(tint)
                    .overlay {
                        LinearGradient(
                            colors: [.white.opacity(0.06), .clear],
                            startPoint: .top, endPoint: .bottom
                        )
                        .clipShape(shape)
                    }
            }
            .clipShape(shape)
    }
}

private struct FilledControlSurface<S: Shape>: ViewModifier {
    let tint: Color
    let shape: S
    let isFilled: Bool
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(tint: Color, shape: S, isFilled: Bool) {
        self.tint = tint
        self.shape = shape
        self.isFilled = isFilled
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        let colors = isFilled ? FilledControlColors(tint: tint, colorScheme: colorScheme) : nil
        let label = content.foregroundStyle(colors?.foreground ?? theme.ink)
        if #available(iOS 26.0, *), !reduceTransparency, let colors {
            label.glassEffect(.regular.tint(colors.background), in: shape)
        } else {
            label.background(colors?.background ?? theme.surface, in: shape)
        }
    }
}

extension View {
    func filledControlSurface(tint: Color, in shape: some Shape, isFilled: Bool = true) -> some View {
        modifier(FilledControlSurface(tint: tint, shape: shape, isFilled: isFilled))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color? = nil
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.isEnabled) private var isEnabled

    init(tint: Color? = nil) {
        self.tint = tint
    }

    private var shadowOpacity: Double {
        guard isEnabled else { return 0 }
        if #available(iOS 26.0, *), !reduceTransparency { return 0.07 }
        return 0.12
    }

    func makeBody(configuration: Configuration) -> some View {
        let colors = FilledControlColors(tint: tint ?? theme.accent, colorScheme: colorScheme)
        return configuration.label
            // Metin boyutu kullanıcının Dynamic Type tercihine uyar; sabit 17 pt
            // erişilebilirlik denetiminde büyütülemeyen kontrol olarak işaretleniyordu.
            .font(.headline.weight(.semibold))
            .foregroundStyle(isEnabled ? colors.foreground : theme.inkMuted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .modifier(LiquidGlassStyle(
                shape: RoundedRectangle(cornerRadius: 14, style: .continuous),
                tint: isEnabled ? colors.background : theme.inkMuted.opacity(0.4),
                interactive: isEnabled,
                opaqueFallback: isEnabled ? colors.background : theme.surface
            ))
            .shadow(color: .black.opacity(shadowOpacity), radius: 8, x: 0, y: 3)
            .opacity(configuration.isPressed ? 0.85 : (isEnabled ? 1 : 0.6))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8), value: configuration.isPressed)
            .animation(.easeInOut(duration: 0.18), value: isEnabled)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var flapsePrimary: PrimaryButtonStyle { PrimaryButtonStyle() }
    static func flapsePrimary(tint: Color) -> PrimaryButtonStyle { PrimaryButtonStyle(tint: tint) }
}

struct GlassIconButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.88 : 1)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == GlassIconButtonStyle {
    static var glassIcon: GlassIconButtonStyle { GlassIconButtonStyle() }
}
