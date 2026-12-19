import SwiftUI

extension AppTheme {
    var displayName: String {
        switch self {
        case .filmNegative: String(localized: "Kayısı Kremi", bundle: .appLanguage)
        case .paper: String(localized: "Lavanta Sisi", bundle: .appLanguage)
        case .coastal: String(localized: "Nane Yaprağı", bundle: .appLanguage)
        case .cyber: String(localized: "Gece İrisi", bundle: .appLanguage)
        case .darkroom: String(localized: "Gül Kurusu", bundle: .appLanguage)
        case .fjord: String(localized: "Yeşil Çay", bundle: .appLanguage)
        }
    }

    var palette: ThemePalette {
        switch self {
        case .filmNegative:
            makePalette(canvas: "FCF2E8", surface: "FBEBDA", accent: "994329", secondary: "3D6455",
                        ink: "34241F", muted: "6B5348", wash: "F5D8C3")
        case .paper:
            makePalette(canvas: "F7F0F8", surface: "F3E7F4", accent: "694584", secondary: "575285",
                        ink: "352642", muted: "64536F", wash: "E9D8F0")
        case .coastal:
            makePalette(canvas: "EFF7F1", surface: "E2F0E7", accent: "205C4E", secondary: "3D567B",
                        ink: "203631", muted: "496359", wash: "D0E7DA")
        case .cyber:
            makePalette(canvas: "242136", surface: "302B45", accent: "D2C0F0", secondary: "ABD6DF",
                        ink: "FAF3FF", muted: "C6BBD8", wash: "3D3656")
        case .darkroom:
            makePalette(canvas: "2D2027", surface: "3C2B35", accent: "F4B69A", secondary: "E5C4D5",
                        ink: "FFF3EB", muted: "DCC0C3", wash: "503741")
        case .fjord:
            makePalette(canvas: "172D2A", surface: "223B36", accent: "CEDDA5", secondary: "A6D2C1",
                        ink: "F2F7EC", muted: "B7CBBF", wash: "314B41")
        }
    }

    private func makePalette(
        canvas: String, surface: String, accent: String, secondary: String, ink: String, muted: String, wash: String
    ) -> ThemePalette {
        ThemePalette(accent: Color(hex: accent), secondary: Color(hex: secondary),
                     canvas: Color(hex: canvas), surface: Color(hex: surface),
                     ink: Color(hex: ink), inkMuted: Color(hex: muted), accentWash: Color(hex: wash))
    }
}
