import SwiftUI
import XCTest
@testable import Flapse

final class AppThemeTests: XCTestCase {

    func test_tumTemalar_rawValueIleGeriYuklenebilir() {
        for theme in AppTheme.allCases {
            XCTAssertEqual(AppTheme(rawValue: theme.rawValue), theme)
        }
    }

    func test_temaVurgulari_birbirindenFarklidir() {
        let accents = AppTheme.allCases.map(\.palette.accent)
        XCTAssertEqual(Set(accents).count, AppTheme.allCases.count)
    }

    func test_varsayilanTemaKayisiKremi_kayitliFilmNegativeKimliginiKorur() {
        XCTAssertEqual(AppTheme(rawValue: "film_negative"), .filmNegative)
        XCTAssertEqual(AppTheme.filmNegative.palette.canvas.hexRGB, "FCF2E8")
    }

    func test_altiHazirTema_ucAcikUcKoyuOlarakDagilir() {
        XCTAssertEqual(AppTheme.allCases.count, 6)
        let lightThemes = AppTheme.allCases.filter { $0.preferredColorScheme == .light }
        let darkThemes = AppTheme.allCases.filter { $0.preferredColorScheme == .dark }
        XCTAssertEqual(lightThemes.count, 3)
        XCTAssertEqual(darkThemes.count, 3)
    }

    func test_eskiTemaKimlikleri_enYakinYeniPaleteTasinir() {
        XCTAssertEqual(AppTheme.resolved(storedID: "daylight"), .coastal)
        XCTAssertEqual(AppTheme.resolved(storedID: "bright"), .paper)
        XCTAssertEqual(AppTheme.resolved(storedID: "lavender"), .filmNegative)
    }

    func test_ozelTema_birincilVeIkincilRenkleriUygular() {
        let configuration = ThemePreference.configuration(
            themeID: AppTheme.filmNegative.rawValue,
            customEnabled: true,
            primaryHex: "101820",
            secondaryHex: "FF6B6B"
        )

        XCTAssertEqual(configuration.preferredColorScheme, .dark)
        XCTAssertEqual(configuration.palette.canvas.hexRGB, "101820")
        XCTAssertEqual(configuration.palette.accent.hexRGB, "FF6B6B")
        XCTAssertFalse(configuration.palette.hasTonalSurfaces)
    }

    func test_hazirTemalar_metinKontrastiWcagAAEsiginiKarsilar() {
        for theme in AppTheme.allCases {
            let palette = theme.palette
            for background in [palette.canvas, palette.surface] {
                XCTAssertGreaterThanOrEqual(
                    contrastRatio(palette.ink, background),
                    4.5,
                    "\(theme.rawValue) ana metin kontrastı yetersiz"
                )
                XCTAssertGreaterThanOrEqual(
                    contrastRatio(palette.inkMuted, background),
                    4.5,
                    "\(theme.rawValue) ikincil metin kontrastı yetersiz"
                )
            }
            let button = FilledControlColors(tint: palette.accent, colorScheme: theme.preferredColorScheme ?? .light)
            XCTAssertGreaterThanOrEqual(
                contrastRatio(button.foreground, button.background),
                4.5,
                "\(theme.rawValue) birincil düğme kontrastı yetersiz"
            )
            XCTAssertEqual(button.foreground, .white, theme.rawValue)
        }
    }

    func testSaturatedControlColorsUseWhiteTextAndPreserveContrast() {
        for name in ["2E8B57", "65C69A", "00FFFF", "FFFF00", "FFD21A", "FF5375", "19133E"] {
            let colors = FilledControlColors(tint: Color(hex: name), colorScheme: .light)
            XCTAssertEqual(colors.foreground, .white, name)
            XCTAssertGreaterThanOrEqual(contrastRatio(colors.foreground, colors.background), 4.5, name)
        }
    }

    func testNearWhiteControlDoesNotDarkenTheFill() {
        let tint = Color(hex: "FFF9ED")
        let colors = FilledControlColors(tint: tint, colorScheme: .dark)
        XCTAssertEqual(colors.background.hexRGB, tint.hexRGB)
        XCTAssertGreaterThanOrEqual(contrastRatio(colors.foreground, colors.background), 4.5)
        XCTAssertLessThan(luminance(colors.foreground), 0.1)
    }

    func testPresetPalettesKeepTextReadableAcrossAllThemedSurfaces() {
        let palettes = AppTheme.allCases.map(\.palette)
        XCTAssertEqual(Set(palettes.map(\.canvas)).count, AppTheme.allCases.count)
        for theme in AppTheme.allCases {
            let palette = theme.palette
            let washes = ProjectCategory.allCases.compactMap(palette.coverWash(for:))
            XCTAssertEqual(washes.count, ProjectCategory.allCases.count, theme.rawValue)
            let backgrounds = [palette.canvas, palette.surface] + washes
            for background in backgrounds {
                for ink in [palette.ink, palette.inkMuted, palette.accent, palette.secondary] {
                    XCTAssertGreaterThanOrEqual(contrastRatio(ink, background), 4.5, theme.rawValue)
                }
            }
            let fill = FilledControlColors(tint: palette.accent, colorScheme: theme.preferredColorScheme ?? .light)
            XCTAssertGreaterThanOrEqual(contrastRatio(fill.foreground, fill.background), 4.5, theme.rawValue)
        }
    }

    func testExistingThemeIDsResolveToApprovedPalettes() {
        let presets = [
            ("film_negative", "FCF2E8", "994329", ColorScheme.light),
            ("paper", "F7F0F8", "694584", ColorScheme.light),
            ("coastal", "EFF7F1", "205C4E", ColorScheme.light),
            ("cyber", "242136", "D2C0F0", ColorScheme.dark),
            ("darkroom", "2D2027", "F4B69A", ColorScheme.dark),
            ("fjord", "172D2A", "CEDDA5", ColorScheme.dark)
        ]
        for (id, canvas, accent, scheme) in presets {
            let configuration = ThemePreference.configuration(
                themeID: id, customEnabled: false, primaryHex: "101820", secondaryHex: "86709B"
            )
            XCTAssertEqual(configuration.palette.canvas.hexRGB, canvas, id)
            XCTAssertEqual(configuration.palette.accent.hexRGB, accent, id)
            XCTAssertEqual(configuration.preferredColorScheme, scheme, id)
            XCTAssertTrue(configuration.palette.hasTonalSurfaces, id)
        }
    }

    private func contrastRatio(_ first: Color, _ second: Color) -> CGFloat {
        let firstLuminance = luminance(first)
        let secondLuminance = luminance(second)
        let lighter = max(firstLuminance, secondLuminance)
        let darker = min(firstLuminance, secondLuminance)
        return (lighter + 0.05) / (darker + 0.05)
    }

    private func luminance(_ color: Color) -> CGFloat {
        let resolved = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return 0 }
        func channel(_ value: CGFloat) -> CGFloat {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(red) + 0.7152 * channel(green) + 0.0722 * channel(blue)
    }
}
