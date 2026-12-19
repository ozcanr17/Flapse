import SwiftUI

// QA-only boundary stubs for unrelated app dependencies. AlignmentSubject,
// the full frame matcher and the MP4 renderer are the production source files.
enum ProjectCategory: String {
    case selfPortrait = "self", person, child, plant, hairAndBeard = "hair_beard", pet, fitness
    case pregnancy, baby, outfit, interiorDecor = "interior_decor", coupleMode = "capture_together", video, other
}
enum FeatureGate {
    enum Feature { case highResExport }
    static func isUnlocked(_ feature: Feature, isPro: Bool) -> Bool { isPro }
}
extension Bundle { static let appLanguage = Bundle.main }
enum AppLanguage { static let currentLocale = Locale(identifier: "en_US") }
enum AppTheme: String {
    case filmNegative
    static let storageKey = "theme"
    var palette: ThemePreference.Palette { .init() }
}
enum Theme { static let brand = Color.green }
enum ThemePreference {
    struct Palette { var canvas: Color = .black; var ink: Color = .white }
    struct Configuration { var palette = Palette(); var preferredColorScheme: ColorScheme = .dark }
    static let customEnabledKey = "custom"
    static let primaryHexKey = "primary"
    static let secondaryHexKey = "secondary"
    static let defaultPrimaryHex = "000000"
    static let defaultSecondaryHex = "FFFFFF"
    static func configuration(themeID: String, customEnabled: Bool, primaryHex: String,
                              secondaryHex: String) -> Configuration { Configuration() }
}
