import XCTest

@MainActor
final class SportsAlignmentUITests: XCTestCase {
    func testCreateBallSportsProjectWithoutPro() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["--uitests", "-hasSeenWelcome", "YES", "-app.language", "tr",
                                "-debug.store.proOverride", "NO"]
        app.launch()
        let tab = app.buttons["projectsTab"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        tab.tap()
        let add = app.buttons["addProjectButton"]
        XCTAssertTrue(add.waitForExistence(timeout: 6))
        add.tap()
        let skip = app.buttons["Giriş yapmadan devam et"]
        if skip.waitForExistence(timeout: 3) { skip.tap() }
        let title = app.textFields.firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 6))
        title.tap()
        title.typeText("QA Sports Creation")
        let sports = app.buttons["Toplu Sporlar"]
        reveal(sports, in: app)
        sports.tap()
        capture(app, "sports-category-selected")
        app.buttons["Kaydet"].tap()
        let project = app.buttons["projectCard-QA Sports Creation"]
        XCTAssertTrue(project.waitForExistence(timeout: 6))
        project.tap()
        XCTAssertTrue(app.staticTexts["Toplu Sporlar"].waitForExistence(timeout: 5))
    }

    func testManualBallRingCanResizeAndRender() throws {
        guard ProcessInfo.processInfo.environment["FLAPSE_QA_SPORTS_UI"] == "1" else {
            throw XCTSkip("Run only after staging and seeding QA Ball Sports on a disposable simulator.")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-hasSeenWelcome", "YES", "-app.language", "tr", "-debug.store.proOverride", "YES"]
        app.launch()
        let projects = app.buttons["projectsTab"]
        XCTAssertTrue(projects.waitForExistence(timeout: 10))
        projects.tap()
        let project = app.buttons["projectCard-QA Ball Sports"]
        reveal(project, in: app)
        project.tap()
        let export = app.buttons["exportButton"]
        reveal(export, in: app)
        export.tap()
        let manual = app.buttons["Manuel"]
        reveal(manual, in: app)
        manual.tap()
        let slider = app.sliders["Çember Boyutu"].firstMatch
        XCTAssertTrue(slider.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Tümüne Uygula"].isEnabled)
        capture(app, "sports-manual-before-resize")
        let previous = slider.value as? String
        slider.adjust(toNormalizedSliderPosition: 0.45)
        XCTAssertNotEqual(slider.value as? String, previous)
        XCTAssertTrue(app.buttons["Tümüne Uygula"].isEnabled)
        capture(app, "sports-manual-after-resize")
        slider.adjust(toNormalizedSliderPosition: 0.14)
        app.buttons["Tümüne Uygula"].tap()
        let apply = app.buttons["Uygula"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in apply.isEnabled }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 15), .completed)
        apply.tap()
        let render = app.buttons["Timelapse Oluştur"]
        for _ in 0..<5 where !render.isHittable { app.swipeDown() }
        XCTAssertTrue(render.isHittable)
        render.tap()
        let save = app.buttons["saveToLibraryButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 40))
        capture(app, "sports-manual-export")
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<5 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable, "Not reachable: \(element)")
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
