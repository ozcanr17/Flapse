import XCTest

final class PopulatedProjectQualificationTests: XCTestCase {
    @MainActor
    func testSignInExplanationFitsAndSkipOpensImporter() throws {
        guard ProcessInfo.processInfo.environment["FLAPSE_QA_FRESH_GATE"] == "1" else {
            throw XCTSkip("Run on an isolated app installation that has not skipped the sign-in prompt.")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["--uitests", "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        app.launch()
        let welcome = app.buttons["Başla"]
        if welcome.waitForExistence(timeout: 3) { welcome.tap() }
        app.buttons["projectsTab"].tap()
        app.buttons["importProjectButton"].tap()
        let text = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Apple ile giriş ve iCloud hesabı ayrıdır.")).firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 8))
        XCTAssertGreaterThan(text.frame.height, 30)
        capture(app, named: "sign-in-gate-after")
        app.buttons["Giriş yapmadan devam et"].tap()
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 8))
    }

    @MainActor
    func testGeneratedPlantSequenceThroughSystemPicker() throws {
        guard ProcessInfo.processInfo.environment["FLAPSE_QA_PLANT_PICKER"] == "1" else {
            throw XCTSkip("Run only on the iPhone 14 QA simulator with the nine plant fixtures visible first in PHPicker.")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        let persist = ProcessInfo.processInfo.environment["FLAPSE_QA_PERSIST"] == "1"
        let projectName = persist ? "QA Room" : "QA Plant"
        app.launchArguments += ["-auth.appleUserID", "uitest-user", "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        if !persist { app.launchArguments.append("--uitests") }
        app.launch()
        let welcome = app.buttons["Başla"]
        if welcome.waitForExistence(timeout: 3) { welcome.tap() }
        app.buttons["projectsTab"].tap()
        app.buttons["importProjectButton"].tap()
        let title = app.textFields.firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        title.tap()
        title.typeText(projectName)
        let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Fotoğraf Seç")).firstMatch
        XCTAssertTrue(picker.isHittable)
        picker.tap()
        let pickerTitle = app.staticTexts["En fazla 14 fotoğraf seçin."]
        XCTAssertTrue(pickerTitle.waitForExistence(timeout: 15))
        capture(app, named: "plant-system-picker")
        for y in [0.44, 0.59, 0.74] {
            for x in [0.16, 0.50, 0.83] {
                app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
            }
        }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.12)).tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "9 fotoğraf seçildi")).firstMatch.waitForExistence(timeout: 6))
        let importButton = app.buttons["İçeri aktar"]
        XCTAssertTrue(importButton.isEnabled)
        importButton.tap()
        let project = app.buttons["projectCard-\(projectName)"]
        XCTAssertTrue(project.waitForExistence(timeout: 20))
        XCTAssertTrue(project.label.contains("9"))
        project.tap()
        verifyHeroAndRender(app)
        if persist {
            verifySaveAndRelaunch(app, name: projectName)
        }
    }

    @MainActor
    func testImportedLandscapeProjectFitsScreenAndExports() throws {
        guard let title = ProcessInfo.processInfo.environment["FLAPSE_QA_PERSISTED_PROJECT"] else {
            throw XCTSkip("Run on the isolated QA device after importing landscape photos through PHPicker.")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        app.launch()
        let start = app.buttons["Başla"]
        if start.waitForExistence(timeout: 3) { start.tap() }
        app.buttons["projectsTab"].tap()
        let project = app.buttons["projectCard-\(title)"]
        XCTAssertTrue(project.waitForExistence(timeout: 10))
        project.tap()
        verifyHeroAndRender(app)
        verifySaveAndRelaunch(app, name: title)
    }

    @MainActor
    private func verifySaveAndRelaunch(_ app: XCUIApplication, name: String) {
        let save = app.buttons["saveToLibraryButton"]
        save.tap()
        let reviewDismiss = app.buttons["Şimdi Değil"]
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            reviewDismiss.exists || (save.exists && save.label.contains("eklendi"))
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 15), .completed)
        if reviewDismiss.exists { reviewDismiss.tap() }
        app.terminate()
        app.launch()
        let projects = app.buttons["projectsTab"]
        XCTAssertTrue(projects.waitForExistence(timeout: 10))
        projects.tap()
        XCTAssertTrue(projects.isSelected)
        XCTAssertTrue(app.buttons["projectCard-\(name)"].waitForExistence(timeout: 8))
        app.buttons["savedTab"].tap()
        let movie = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(movie.waitForExistence(timeout: 8))
        capture(app, named: "saved-after-relaunch")
    }

    @MainActor
    private func verifyHeroAndRender(_ app: XCUIApplication) {
        let hero = app.descendants(matching: .any)["projectDetailHero"].firstMatch
        XCTAssertTrue(hero.waitForExistence(timeout: 10))
        capture(app, named: "populated-project-detail")
        XCTAssertGreaterThan(hero.frame.width, 0)

        let export = app.buttons["exportButton"]
        if !export.isHittable { app.swipeUp() }
        XCTAssertTrue(export.isHittable)
        XCTAssertGreaterThanOrEqual(export.frame.minX, app.frame.minX + 8)
        XCTAssertLessThanOrEqual(export.frame.maxX, app.frame.maxX - 8)
        export.tap()
        let startRender = app.buttons["Timelapse Oluştur"]
        XCTAssertTrue(startRender.waitForExistence(timeout: 10))
        startRender.tap()
        let save = app.buttons["saveToLibraryButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 35))
        capture(app, named: "timelapse-preview")
    }

    @MainActor
    private func capture(_ app: XCUIApplication, named name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
