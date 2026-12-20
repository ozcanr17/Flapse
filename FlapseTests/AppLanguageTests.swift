import XCTest
@testable import Flapse

final class AppLanguageTests: XCTestCase {

    override func tearDown() {
        LanguageOverrideBundle.apply(.system)
        super.tearDown()
    }

    func test_overrideBundle_secilenDildeCevirir() {
        LanguageOverrideBundle.apply(.portuguese)
        XCTAssertEqual(String(localized: "Ayarlar", bundle: .appLanguage), "Ajustes")

        LanguageOverrideBundle.apply(.german)
        XCTAssertEqual(String(localized: "Ayarlar", bundle: .appLanguage), "Einstellungen")

        LanguageOverrideBundle.apply(.japanese)
        XCTAssertEqual(String(localized: "Ayarlar", bundle: .appLanguage), "設定")

        LanguageOverrideBundle.apply(.thai)
        XCTAssertEqual(String(localized: "Ayarlar", bundle: .appLanguage), "การตั้งค่า")

        LanguageOverrideBundle.apply(.traditionalChinese)
        XCTAssertEqual(String(localized: "Ayarlar", bundle: .appLanguage), "設定")
    }

    func test_sistemDili_anaPaketeDoner() {
        LanguageOverrideBundle.apply(.system)
        XCTAssertNil(LanguageOverrideBundle.override)
    }

    func test_tumDillerinLprojPaketiVar() {
        for language in AppLanguage.allCases {
            guard let code = language.localeIdentifier else { continue }
            XCTAssertNotNil(
                Bundle.main.path(forResource: code, ofType: "lproj"),
                "\(code).lproj eksik"
            )
        }
    }

    func testWelcomeAndProjectSuggestionCopyIsLocalizedInEveryLanguage() throws {
        let keys = [
            "Akıllı hizalama, video oluştururken kareleri eşleştirmeye yardımcı olur.",
            "Flapse bir proje önerir, sen onaylarsın."
        ]
        for language in AppLanguage.allCases {
            guard let code = language.localeIdentifier, code != "tr" else { continue }
            let path = try XCTUnwrap(Bundle.main.path(forResource: code, ofType: "lproj"))
            let bundle = try XCTUnwrap(Bundle(path: path))
            for key in keys {
                let translated = bundle.localizedString(forKey: key, value: "__missing__", table: nil)
                XCTAssertNotEqual(translated, "__missing__", "\(code): \(key)")
                XCTAssertNotEqual(translated, key, "\(code): unexpectedly fell back to Turkish")
            }
        }
    }
}
