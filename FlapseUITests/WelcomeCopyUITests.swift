import XCTest

@MainActor
final class WelcomeCopyUITests: XCTestCase {
    func testWelcomeDescribesAlignmentDuringVideoCreation() {
        let cases = [
            ("tr", "Akıllı hizalama, video oluştururken kareleri eşleştirmeye yardımcı olur.", "Başla"),
            ("en", "Smart alignment helps line up your frames when you create a video.", "Get Started")
        ]
        for (language, description, start) in cases {
            let app = XCUIApplication()
            app.launchArguments = ["--uitests", "-hasSeenWelcome", "NO", "-app.language", language]
            app.launch()
            let text = app.staticTexts[description]
            XCTAssertTrue(text.waitForExistence(timeout: 8), language)
            XCTAssertTrue(app.buttons[start].exists, language)
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = "welcome-current-copy-\(language)"
            screenshot.lifetime = .keepAlways
            add(screenshot)
            app.terminate()
        }
    }
}
