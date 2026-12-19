import XCTest

final class FlapseUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testArabicKeepsTheFiveTabPositionsAndDestinations() throws {
        let app = XCUIApplication()
        app.launchArguments += ["--uitests", "-hasSeenWelcome", "YES", "-app.language", "ar"]
        app.launch()
        let items = ["homeTab", "projectsTab", "homeCaptureButton", "savedTab", "settingsButton"].map { app.buttons[$0] }
        XCTAssertTrue(items[0].waitForExistence(timeout: 10))
        XCTAssertTrue(items.allSatisfy(\.isHittable))
        let positions = items.map { $0.frame.midX }
        XCTAssertEqual(positions, positions.sorted())
        XCTAssertEqual(Set(positions).count, 5)
        for index in [1, 3, 4, 0] {
            let item = items[index]
            item.tap()
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in item.isSelected }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
        }
        attachScreenshot(of: app, named: "arabic-fixed-tab-order")
    }

    @MainActor
    func testProjectDeleteCanBeCancelledAndDoesNotAffectAnotherProject() throws {
        let app = XCUIApplication()
        app.launchArguments += ["--uitests", "-hasSeenWelcome", "YES", "-app.language", "tr",
                                "-auth.appleUserID", "uitest-user", "-debug.store.proOverride", "YES"]
        app.launchEnvironment["FLAPSE_UI_TESTS"] = "1"
        app.launch()
        let projects = app.buttons["projectsTab"]
        XCTAssertTrue(projects.waitForExistence(timeout: 10))
        projects.tap()
        let add = app.buttons["addProjectButton"]
        for name in ["QA Neighbor", "QA Initial"] {
            XCTAssertTrue(add.waitForExistence(timeout: 5))
            add.tap()
            let field = app.textFields.firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            field.typeText(name)
            app.buttons["Saç & Sakal"].tap()
            app.buttons["Kaydet"].tap()
            XCTAssertTrue(app.buttons["projectCard-\(name)"].waitForExistence(timeout: 8))
        }

        let initial = app.buttons["projectCard-QA Initial"]
        initial.tap()
        app.buttons["editButton"].tap()
        let title = app.textFields.firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText(" Renamed")
        app.buttons["Kaydet"].tap()
        XCTAssertTrue(app.staticTexts["QA Initial Renamed"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()

        let target = app.buttons["projectCard-QA Initial Renamed"]
        let neighbor = app.buttons["projectCard-QA Neighbor"]
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        for shouldDelete in [false, true] {
            target.press(forDuration: 0.8)
            let delete = app.buttons["Sil"].firstMatch
            XCTAssertTrue(delete.waitForExistence(timeout: 5))
            delete.tap()
            let prompt = app.staticTexts["Proje Son Silinenler’e taşınsın mı?"]
            XCTAssertTrue(prompt.waitForExistence(timeout: 5))
            attachScreenshot(of: app, named: shouldDelete ? "project-move-to-trash" : "project-delete-cancel")
            if shouldDelete {
                app.buttons["Sil"].firstMatch.tap()
                XCTAssertTrue(target.waitForNonExistence(timeout: 8))
            } else {
                let cancel = app.buttons["Vazgeç"]
                if cancel.exists {
                    cancel.tap()
                } else {
                    let outside = app.otherElements["PopoverDismissRegion"].firstMatch
                    XCTAssertTrue(outside.exists)
                    outside.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.16)).tap()
                }
                XCTAssertTrue(prompt.waitForNonExistence(timeout: 5))
                XCTAssertTrue(target.exists)
            }
            XCTAssertTrue(neighbor.exists)
        }
    }

    @MainActor
    func testFullJourney() throws {
        let app = XCUIApplication()
        app.launchArguments += ["--uitests", "-auth.appleUserID", "uitest-user", "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR", "-debug.store.proOverride", "NO"]
        app.launchEnvironment["FLAPSE_UI_TESTS"] = "1"
        app.launch()

        let startButton = app.buttons["Başla"]
        if startButton.waitForExistence(timeout: 5) {
            attachScreenshot(of: app, named: "welcome")
            startButton.tap()
        }

        let projectsTab = app.buttons["projectsTab"]
        XCTAssertTrue(projectsTab.waitForExistence(timeout: 5))
        projectsTab.tap()

        let addButton = app.buttons["addProjectButton"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        addButton.tap()

        let titleField = app.textFields.firstMatch
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        titleField.tap()
        titleField.typeText("Sakal")
        app.buttons["Saç & Sakal"].tap()
        app.buttons["Kaydet"].tap()

        let card = app.buttons["projectCard-Sakal"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "project-list")

        card.tap()
        XCTAssertTrue(app.staticTexts["Henüz çekim yok"].waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "project-detail")
        app.navigationBars.buttons.firstMatch.tap()

        let settingsButton = app.buttons["settingsButton"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
        settingsButton.tap()
        XCTAssertTrue(app.navigationBars["Ayarlar"].waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "settings")

        let settingsScroll = app.collectionViews.firstMatch
        let showWelcomeButton = app.buttons["Karşılama ekranını göster"]
        var scrollAttempts = 0
        while !showWelcomeButton.exists, scrollAttempts < 20 {
            settingsScroll.swipeUp()
            scrollAttempts += 1
        }
        XCTAssertTrue(showWelcomeButton.waitForExistence(timeout: 5))
        showWelcomeButton.tap()
        XCTAssertTrue(app.buttons["Başla"].waitForExistence(timeout: 5))
        app.buttons["Başla"].tap()
        XCTAssertTrue(app.buttons["homeTab"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["homeTab"].isSelected)
        settingsButton.tap()
        XCTAssertTrue(app.navigationBars["Ayarlar"].waitForExistence(timeout: 5))

        // Ayarlar listesi, karşılama tekrarından dönerken kaydırma konumunu
        // koruyabildiği için tema bölümü görünürün altında da üstünde de kalabilir:
        // önce başa dönüp sonra aşağı tarayarak iki durumu da karşılıyoruz.
        let darkroomTheme = app.buttons["theme-darkroom"]
        scrollAttempts = 0
        while !darkroomTheme.exists, scrollAttempts < 12 {
            settingsScroll.swipeDown()
            scrollAttempts += 1
        }
        scrollAttempts = 0
        while !darkroomTheme.exists, scrollAttempts < 12 {
            settingsScroll.swipeUp()
            scrollAttempts += 1
        }
        XCTAssertTrue(darkroomTheme.waitForExistence(timeout: 5))
        darkroomTheme.tap()
        attachScreenshot(of: app, named: "settings-darkroom-theme")
        projectsTab.tap()

        XCTAssertTrue(card.waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "project-list-darkroom-theme")

        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        addButton.tap()
        XCTAssertTrue(app.staticTexts["Flapse Pro"].waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "paywall")
    }

    @MainActor
    func testSavedTabShowsEmptyState() throws {
        let app = XCUIApplication()
        app.launchArguments += ["--uitests", "-auth.appleUserID", "uitest-user", "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        app.launchEnvironment["FLAPSE_UI_TESTS"] = "1"
        app.launch()

        let startButton = app.buttons["Başla"]
        if startButton.waitForExistence(timeout: 5) {
            startButton.tap()
        }

        let savedTab = app.buttons["savedTab"]
        XCTAssertTrue(savedTab.waitForExistence(timeout: 5))
        savedTab.tap()

        XCTAssertTrue(app.staticTexts["Henüz kayıtlı timelapse yok"].waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "saved-empty")
    }

    /// Apple'ın iOS 17+ yerleşik erişilebilirlik denetimini ana gezinme yüzeylerinde
    /// çalıştırır. Yeni ikon düğmeleri, yetersiz dokunma alanları, eksik açıklamalar
    /// ve hatalı accessibility trait'leri release öncesinde otomatik yakalanır.
    @MainActor
    func testHomePassesAccessibilityAudit() throws {
        let app = launchForAccessibilityAudit()
        try performStructuralAccessibilityAudit(on: app)
    }

    @MainActor
    func testProjectsPassAccessibilityAudit() throws {
        let app = launchForAccessibilityAudit()
        app.buttons["projectsTab"].tap()
        XCTAssertTrue(app.buttons["addProjectButton"].waitForExistence(timeout: 5))
        try performStructuralAccessibilityAudit(on: app)
    }

    @MainActor
    func testSettingsPassAccessibilityAudit() throws {
        let app = launchForAccessibilityAudit()
        app.buttons["settingsButton"].tap()
        XCTAssertTrue(app.navigationBars["Ayarlar"].waitForExistence(timeout: 5))
        try performStructuralAccessibilityAudit(on: app)
    }

    @MainActor
    private func launchForAccessibilityAudit(largestText: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["--uitests", "-hasSeenWelcome", "YES", "-app.language", "tr",
                                "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR", "-debug.store.proOverride", "NO"]
        if largestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityExtraExtraExtraLarge"]
        }
        app.launchEnvironment["FLAPSE_UI_TESTS"] = "1"
        app.launch()
        XCTAssertTrue(app.buttons["homeTab"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func performStructuralAccessibilityAudit(on app: XCUIApplication) throws {
        // XCTest'in kontrast analizi yarı saydam SwiftUI/Liquid Glass katmanlarında
        // görünür piksel yerine ara katmanı örnekleyerek yanlış pozitif üretebiliyor.
        // Kontrast, AppThemeTests'te gerçek WCAG luminance oranıyla deterministik
        // doğrulanır. Dynamic Type ve textClipped denetimleri de semantik SwiftUI
        // fontlarında glifin sıkı AX sınırını kesilme sanabildiği için aşağıdaki
        // gerçek erişilebilirlik boyutu testiyle doğrulanır.
        try performNativeAccessibilityAudit(on: app, for: [
            .elementDetection,
            .hitRegion,
            .sufficientElementDescription,
            .trait
        ])
    }

    @MainActor
    private func performNativeAccessibilityAudit(on app: XCUIApplication, for types: XCUIAccessibilityAuditType) throws {
        do {
            try app.performAccessibilityAudit(for: types)
        } catch let error as NSError where error.domain == "com.apple.xcode.xctest.accessibilityAudit" && error.code == -56 {
            try XCTContext.runActivity(named: "Repeat native audit after XCTest timeout") { _ in
                try app.performAccessibilityAudit(for: types)
            }
        }
    }

    @MainActor
    func testCoreScreensRemainUsableAtLargestAccessibilityTextSize() throws {
        let app = launchForAccessibilityAudit(largestText: true)
        app.buttons["projectsTab"].tap()
        XCTAssertTrue(app.buttons["addProjectButton"].waitForExistence(timeout: 5))
        app.buttons["settingsButton"].tap()
        XCTAssertTrue(app.navigationBars["Ayarlar"].waitForExistence(timeout: 5))
        let proTitle = app.staticTexts["Flapse Pro'ya Geç"]
        let smartAlignmentTitle = app.staticTexts["Akıllı hizalama"]
        XCTAssertTrue(proTitle.waitForExistence(timeout: 5))
        XCTAssertTrue(smartAlignmentTitle.waitForExistence(timeout: 5))
        XCTAssertTrue(app.frame.insetBy(dx: -1, dy: -1).contains(proTitle.frame))
        XCTAssertTrue(app.frame.insetBy(dx: -1, dy: -1).contains(smartAlignmentTitle.frame))

        try performNativeAccessibilityAudit(on: app, for: [.hitRegion])
    }

    @MainActor
    func testInviteButtonDoesNotCrash() throws {
        let app = XCUIApplication()
        app.launchArguments += ["--uitests", "-auth.appleUserID", "uitest-user", "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        app.launchEnvironment["FLAPSE_UI_TESTS"] = "1"
        app.launch()

        let startButton = app.buttons["Başla"]
        if startButton.waitForExistence(timeout: 5) {
            startButton.tap()
        }

        let projectsTab = app.buttons["projectsTab"]
        XCTAssertTrue(projectsTab.waitForExistence(timeout: 5))
        projectsTab.tap()

        let addButton = app.buttons["addProjectButton"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        addButton.tap()

        let titleField = app.textFields.firstMatch
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        titleField.tap()
        titleField.typeText("Sakal")
        app.buttons["Saç & Sakal"].tap()
        app.buttons["Kaydet"].tap()

        let card = app.buttons["projectCard-Sakal"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()

        let inviteButton = app.buttons["inviteButton"]
        XCTAssertTrue(inviteButton.waitForExistence(timeout: 5))
        inviteButton.tap()

        sleep(3)
        XCTAssertEqual(app.state, .runningForeground)
        attachScreenshot(of: app, named: "invite-flow")
    }

    @MainActor
    func testPhotoImportPanelIsEdgeAttached() throws {
        let app = XCUIApplication()
        app.launchArguments += ["--uitests", "-auth.appleUserID", "uitest-user", "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        app.launchEnvironment["FLAPSE_UI_TESTS"] = "1"
        app.launch()

        let startButton = app.buttons["Başla"]
        if startButton.waitForExistence(timeout: 5) {
            startButton.tap()
        }

        let projectsTab = app.buttons["projectsTab"]
        XCTAssertTrue(projectsTab.waitForExistence(timeout: 5))
        projectsTab.tap()

        let addButton = app.buttons["addProjectButton"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        addButton.tap()

        let titleField = app.textFields.firstMatch
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        titleField.tap()
        titleField.typeText("Panel Testi")
        app.buttons["Kaydet"].tap()

        let card = app.buttons["projectCard-Panel Testi"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()

        let importButton = app.buttons["importButton"]
        XCTAssertTrue(importButton.waitForExistence(timeout: 5))
        importButton.tap()

        let panel = app.otherElements["photoImportPanel"]
        XCTAssertTrue(panel.waitForExistence(timeout: 5))
        XCTAssertEqual(panel.frame.minX, app.frame.minX, accuracy: 1)
        XCTAssertEqual(panel.frame.maxX, app.frame.maxX, accuracy: 1)
        XCTAssertEqual(panel.frame.height, app.frame.height * 0.75, accuracy: 2)
        attachScreenshot(of: app, named: "photo-import-edge-attached")
    }

    @MainActor
    func testRapidTabNavigationRemainsResponsive() throws {
        let app = XCUIApplication()
        app.launchArguments += ["--uitests", "-auth.appleUserID", "uitest-user", "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        app.launchEnvironment["FLAPSE_UI_TESTS"] = "1"
        app.launch()

        let startButton = app.buttons["Başla"]
        if startButton.waitForExistence(timeout: 5) {
            startButton.tap()
        }

        let tabs = ["projectsTab", "savedTab", "settingsButton", "homeTab"].map { app.buttons[$0] }
        XCTAssertTrue(tabs.allSatisfy { $0.waitForExistence(timeout: 5) })

        let options = XCTMeasureOptions()
        options.iterationCount = 3
        measure(metrics: [XCTClockMetric()], options: options) {
            for tab in tabs {
                tab.tap()
                XCTAssertTrue(tab.waitForExistence(timeout: 2))
            }
        }

        XCTAssertTrue(app.buttons["homeTab"].isSelected)
    }

    /// Kamera açılış/mod geçişi zamanlamasını ölçmek için: bir proje oluşturur,
    /// otomatik-sıralama kamera akışını açar, Foto/Video anahtarına art arda dokunur.
    /// Simülatörde gerçek kamera donanımı yok — oturum `.ready` durumuna geçemez,
    /// ama yetkilendirme/kuyruk-dispatch/SwiftUI tarafındaki yazılım gecikmesi
    /// `cameraLog` (rozcan.Flapse/camera) üzerinden ölçülebilir.
    @MainActor
    func testCameraOpenAndShutterTiming() throws {
        let app = XCUIApplication()
        app.launchArguments += ["--uitests", "-auth.appleUserID", "uitest-user", "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        app.launchEnvironment["FLAPSE_UI_TESTS"] = "1"
        app.launch()

        let startButton = app.buttons["Başla"]
        if startButton.waitForExistence(timeout: 5) {
            startButton.tap()
        }

        let projectsTab = app.buttons["projectsTab"]
        XCTAssertTrue(projectsTab.waitForExistence(timeout: 5))
        projectsTab.tap()

        let addButton = app.buttons["addProjectButton"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        addButton.tap()

        let titleField = app.textFields.firstMatch
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        titleField.tap()
        titleField.typeText("Zamanlama")
        app.buttons["Kaydet"].tap()

        let card = app.buttons["projectCard-Zamanlama"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))

        let captureButton = app.buttons["homeCaptureButton"]
        XCTAssertTrue(captureButton.waitForExistence(timeout: 5))

        NSLog("TIMING_TEST: tapping homeCaptureButton at \(Date())")
        captureButton.tap()
        let quickPickProject = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "Zamanlama")
        ).firstMatch
        if quickPickProject.waitForExistence(timeout: 2), quickPickProject.isHittable {
            quickPickProject.tap()
        }
        attachScreenshot(of: app, named: "camera-launch-transition")

        // Kamera hazır ya da hata ekranı — hangisi önce gelirse. Simülatörde donanım
        // olmadığından muhtemelen hata ekranı gelecek; asıl önemli olan bu ana kadar
        // geçen süre ve deklanşörün dokunuşa yanıt vermesi.
        let permission = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if permission.waitForExistence(timeout: 2) {
            let allow = permission.buttons.matching(NSPredicate(format: "label IN %@", ["İzin Ver", "Allow", "OK", "Tamam"])).firstMatch
            if allow.exists { allow.tap() }
        }
        let closeButton = app.buttons["cameraFailureClose"]
        let shutter = app.buttons["cameraShutter"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            closeButton.exists || (shutter.exists && shutter.isEnabled && shutter.isHittable)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        attachScreenshot(of: app, named: "camera-screen-reached")

        if closeButton.exists {
            closeButton.tap()
            XCTAssertTrue(captureButton.waitForExistence(timeout: 5))
        } else {
            NSLog("TIMING_TEST: shutter visible, tap at \(Date())")
            shutter.tap()
            // A successful project capture dismisses the camera.
            XCTAssertTrue(captureButton.waitForExistence(timeout: 5))
        }

        attachScreenshot(of: app, named: "camera-final-state")
    }

    @MainActor
    func testFeedbackSheetOpensFromSettings() throws {
        let app = XCUIApplication()
        app.launchArguments += ["--uitests", "-auth.appleUserID", "uitest-user", "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        app.launchEnvironment["FLAPSE_UI_TESTS"] = "1"
        app.launch()

        let startButton = app.buttons["Başla"]
        if startButton.waitForExistence(timeout: 5) {
            startButton.tap()
        }

        let settingsButton = app.buttons["settingsButton"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
        settingsButton.tap()
        XCTAssertTrue(app.navigationBars["Ayarlar"].waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "settings-with-report-row")

        let feedbackButton = app.buttons["feedbackButton"]
        XCTAssertTrue(feedbackButton.waitForExistence(timeout: 5))
        feedbackButton.tap()

        XCTAssertTrue(app.navigationBars["Geri bildirim"].waitForExistence(timeout: 5))
        let field = app.textViews["feedbackMessageField"].exists
            ? app.textViews["feedbackMessageField"]
            : app.textFields["feedbackMessageField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Kamera modu geçişi yavaş geliyor")
        attachScreenshot(of: app, named: "feedback-sheet-filled")

        XCTAssertTrue(app.buttons["Gönder"].isEnabled)
    }

    @MainActor
    private func attachScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
