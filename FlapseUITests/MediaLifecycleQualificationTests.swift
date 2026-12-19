import XCTest

@MainActor
final class MediaLifecycleQualificationTests: XCTestCase {
    func testLiquidGlassIntensityAndStudioSliders() throws {
        try requireSeed()
        for theme in ["film_negative", "fjord"] {
            let app = launch(pro: true, theme: theme)
            let projects = app.buttons["projectsTab"]
            XCTAssertTrue(projects.waitForExistence(timeout: 12))
            for id in ["homeTab", "projectsTab", "homeCaptureButton", "savedTab", "settingsButton"] {
                XCTAssertGreaterThanOrEqual(app.buttons[id].frame.height, 44)
            }
            projects.tap()
            assertSelected(projects)
            let card = app.buttons["projectCard-QA Long Render"]
            reveal(card, in: app)
            capture(XCUIScreen.main.screenshot(), "glass-refinement-tabs-\(theme)")
            card.tap()
            let export = app.buttons["exportButton"]
            reveal(export, in: app)
            capture(XCUIScreen.main.screenshot(), "glass-refinement-project-\(theme)")
            export.tap()
            XCTAssertTrue(app.buttons["Timelapse Oluştur"].waitForExistence(timeout: 10))
            let speed = app.sliders["studioSpeedSlider"]
            let zoom = app.sliders["studioZoomSlider"]
            reveal(zoom, in: app)
            capture(XCUIScreen.main.screenshot(), "glass-refinement-studio-\(theme)")
            for slider in [speed, zoom] {
                reveal(slider, in: app)
                let before = slider.value as? String
                slider.adjust(toNormalizedSliderPosition: 0.75)
                let adjusted = slider.value as? String
                XCTAssertNotEqual(adjusted, before)
                if #available(iOS 26.0, *) {
                    let gripOffset = CGVector(dx: 0, dy: 10)
                    let start = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.5))
                        .withOffset(gripOffset)
                    let end = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.38, dy: 0.5))
                        .withOffset(gripOffset)
                    start.press(forDuration: 0.05, thenDragTo: end)
                    XCTAssertNotEqual(slider.value as? String, adjusted, "Dragging near the lower edge of the thumb should still adjust the slider.")
                }
            }
            app.buttons["Kapat"].tap()
            XCTAssertTrue(export.waitForExistence(timeout: 8))
            app.terminate()
        }
    }

    func testSixPresetThemesOnHomeAndInAppearancePicker() throws {
        try requireSeed()
        let options = [
            ("film_negative", "Kayısı Kremi"), ("paper", "Lavanta Sisi"), ("coastal", "Nane Yaprağı"),
            ("cyber", "Gece İrisi"), ("darkroom", "Gül Kurusu"), ("fjord", "Yeşil Çay")
        ]
        for (index, option) in options.enumerated() {
            let app = launch(pro: true, theme: option.0, inMemory: true)
            XCTAssertTrue(app.buttons["homeTab"].waitForExistence(timeout: 10))
            XCTAssertTrue(app.buttons["Yeni Proje"].firstMatch.isHittable)
            capture(XCUIScreen.main.screenshot(), "palette-home-\(option.0)")
            if index == 0 {
                app.buttons["settingsButton"].tap()
                let lavender = app.buttons["theme-paper"]
                reveal(lavender, in: app)
                for (identifier, name) in options {
                    let card = app.buttons["theme-\(identifier)"]
                    XCTAssertTrue(card.exists)
                    XCTAssertTrue(card.label.contains(name), card.label)
                }
                capture(XCUIScreen.main.screenshot(), "palette-picker-all")
                lavender.tap()
                assertSelected(lavender)
                app.buttons["homeTab"].tap()
                XCTAssertTrue(app.buttons["Yeni Proje"].firstMatch.isHittable)
                capture(XCUIScreen.main.screenshot(), "palette-live-switch")
            }
            app.terminate()
        }
    }

    func testPresetPaletteKeepsProjectCoverAndStudioAction() throws {
        try requireSeed()
        for name in ["film_negative", "fjord"] {
            let app = launch(pro: true, theme: name)
            let projects = app.buttons["projectsTab"]
            XCTAssertTrue(projects.waitForExistence(timeout: 10))
            projects.tap()
            assertSelected(projects)
            let project = app.buttons["projectCard-QA Long Render"]
            reveal(project, in: app)
            capture(XCUIScreen.main.screenshot(), "palette-projects-\(name)")
            project.tap()
            XCTAssertTrue(app.descendants(matching: .any)["projectDetailHero"].firstMatch.waitForExistence(timeout: 8))
            capture(XCUIScreen.main.screenshot(), "palette-detail-\(name)")
            let export = app.buttons["exportButton"]
            reveal(export, in: app)
            export.tap()
            XCTAssertTrue(app.buttons["Timelapse Oluştur"].waitForExistence(timeout: 8))
            XCTAssertTrue(app.staticTexts["studioIdleCaption"].exists)
            capture(XCUIScreen.main.screenshot(), "palette-studio-\(name)")
            app.buttons["Kapat"].tap()
            XCTAssertTrue(export.waitForExistence(timeout: 8))
            app.terminate()
        }
    }

    func testDefaultLiquidGlassProjectEditAndStudio() throws {
        try requireSeed()
        let app = launch(pro: true, theme: "fjord")
        let projects = app.buttons["projectsTab"]
        openProject("QA Long Render", in: app)
        app.buttons["editButton"].tap()
        let weekly = app.buttons["Haftalık"]
        reveal(weekly, in: app)
        assertGlassSegmentsAvailable(in: app)
        weekly.tap()
        assertSelected(weekly)
        capture(XCUIScreen.main.screenshot(), "default-glass-project-edit")
        app.buttons["İptal"].tap()

        let export = app.buttons["exportButton"]
        reveal(export, in: app)
        export.tap()
        let smooth = app.buttons["Yumuşak"]
        reveal(smooth, in: app)
        assertGlassSegmentsAvailable(in: app)
        if smooth.frame.midY > app.frame.maxY - 60 { app.swipeUp() }
        smooth.tap()
        assertSelected(smooth)
        let manual = app.buttons["Manuel"]
        reveal(manual, in: app)
        if manual.frame.midY > app.frame.maxY - 60 { app.swipeUp() }
        capture(XCUIScreen.main.screenshot(), "default-glass-studio-controls")
        manual.tap()
        XCTAssertTrue(app.navigationBars["Manuel Hizalama"].waitForExistence(timeout: 10))
        app.buttons["İptal"].tap()
        XCTAssertTrue(app.buttons["Kapat"].waitForExistence(timeout: 8))
        app.buttons["Kapat"].tap()
        XCTAssertTrue(export.waitForExistence(timeout: 8))
        XCTAssertFalse(projects.isHittable)
    }

    func testDefaultGlassFeedbackAndAppearance() {
        continueAfterFailure = false
        let app = launch(pro: false, theme: "fjord", inMemory: true)
        let home = app.buttons["homeTab"]
        let saved = app.buttons["savedTab"]
        let settings = app.buttons["settingsButton"]
        XCTAssertTrue(home.waitForExistence(timeout: 12))
        for item in [saved, home, settings] {
            item.tap()
            assertSelected(item)
        }
        let feedback = app.buttons["feedbackButton"]
        reveal(feedback, in: app)
        feedback.tap()
        let idea = app.buttons["Yeni özellik"]
        reveal(idea, in: app)
        assertGlassSegmentsAvailable(in: app)
        idea.tap()
        assertSelected(idea)
        XCTAssertTrue(app.textViews["feedbackMessageField"].exists || app.textFields["feedbackMessageField"].exists)
        capture(XCUIScreen.main.screenshot(), "default-glass-feedback")
        app.buttons["Kapat"].tap()
        let theme = app.buttons["theme-fjord"]
        reveal(theme, in: app)
        capture(XCUIScreen.main.screenshot(), "default-glass-appearance")
        app.terminate()
    }

    private func assertGlassSegmentsAvailable(in app: XCUIApplication) {
        let segments = app.descendants(matching: .any).matching(identifier: "liquidGlassSegments").firstMatch
        if #available(iOS 26.0, *) {
            XCTAssertTrue(segments.exists)
        } else {
            XCTAssertFalse(segments.exists)
        }
    }

    private func assertSelected(_ element: XCUIElement) {
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in element.isSelected }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
    }

    func testDefaultLiquidGlassNavigationAndAspectInBothThemes() throws {
        try requireSeed()
        for theme in ["film_negative", "fjord"] {
            let app = launch(pro: true, theme: theme)
            let projects = app.buttons["projectsTab"]
            let saved = app.buttons["savedTab"]
            XCTAssertTrue(projects.waitForExistence(timeout: 12))
            for identifier in ["homeTab", "projectsTab", "homeCaptureButton", "savedTab", "settingsButton"] {
                XCTAssertTrue(app.buttons[identifier].isHittable)
                XCTAssertGreaterThanOrEqual(app.buttons[identifier].frame.height, 44)
            }
            saved.tap()
            assertSelected(saved)
            projects.tap()
            assertSelected(projects)
            let card = app.buttons["projectCard-QA Long Render"]
            reveal(card, in: app)
            capture(XCUIScreen.main.screenshot(), "default-glass-tabs-\(theme)")
            card.tap()
            XCTAssertTrue(app.buttons["editButton"].waitForExistence(timeout: 8))
            XCTAssertTrue(app.buttons["importButton"].isHittable)
            XCTAssertTrue(app.buttons["inviteButton"].isHittable)
            XCTAssertFalse(projects.isHittable)
            capture(XCUIScreen.main.screenshot(), "default-glass-project-\(theme)")
            let export = app.buttons["exportButton"]
            reveal(export, in: app)
            export.tap()
            let create = app.buttons["Timelapse Oluştur"]
            XCTAssertTrue(create.waitForExistence(timeout: 10))
            let ratio = app.buttons["16:9"].firstMatch
            reveal(ratio, in: app)
            assertGlassSegmentsAvailable(in: app)
            capture(XCUIScreen.main.screenshot(), "default-glass-studio-\(theme)")
            if ratio.frame.midY > app.frame.maxY - 60 {
                let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.76))
                let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.53))
                from.press(forDuration: 0.05, thenDragTo: to)
            }
            ratio.tap()
            let previewFrame = app.descendants(matching: .any)["studioPreviewFrame"].firstMatch
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                previewFrame.value as? String == "16:9"
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
            app.buttons["Kapat"].tap()
            XCTAssertTrue(export.waitForExistence(timeout: 8))
            app.terminate()
        }
    }

    func testHomeAndQuickCaptureAgreeWithTheFreeProjectLock() throws {
        try requireSeed()
        let newest = "QA Unlocked Newest"
        let older = "QA Locked Older"
        let app = launch(pro: false, theme: "paper")
        XCTAssertTrue(app.buttons["homeDueCapture-\(newest)"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.staticTexts[older].exists)
        app.buttons["homeCaptureButton"].tap()
        XCTAssertTrue(app.staticTexts[newest].waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts[older].exists)
        capture(app.screenshot(), "free-quick-capture-shows-only-newest")
        app.terminate()

        let pro = launch(pro: true, theme: "paper")
        XCTAssertTrue(pro.buttons["homeDueCapture-\(newest)"].waitForExistence(timeout: 12))
        XCTAssertTrue(pro.staticTexts[older].exists, "The older project's Home shortcut remains available to Pro.")
    }

    func testSettingsExplainCloudScopeAndDefaultToSilentRender() throws {
        let app = launch(pro: false, theme: "paper", inMemory: true)
        let settings = app.buttons["settingsButton"]
        XCTAssertTrue(settings.waitForExistence(timeout: 12))
        settings.tap()
        let cloudScope = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Video klipler ve kaydedilen timelapse dosyaları")).firstMatch
        reveal(cloudScope, in: app)
        let toggle = app.switches["systemRenderProgressToggle"]
        reveal(toggle, in: app)
        XCTAssertEqual(toggle.value as? String, "0")
        capture(app.screenshot(), "settings-quiet-background-default")
    }

    func testForegroundRenderCompletesWithoutStartingSystemIndicator() throws {
        try requireSeed()
        let app = openStudio(project: "QA Beat Render", pro: true)
        app.buttons["Timelapse Oluştur"].tap()
        let cancel = app.buttons["cancelRenderButton"]
        let save = app.buttons["saveToLibraryButton"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 3) || save.exists)
        capture(XCUIScreen.main.screenshot(), "foreground-render-system-overlay-check")
        XCTAssertTrue(save.waitForExistence(timeout: 40), "One tap should produce a saveable video.")
        XCTAssertFalse(cancel.exists)
        XCTAssertFalse(XCUIApplication(bundleIdentifier: "com.apple.springboard")
            .staticTexts["Timelapse oluşturuluyor…"].exists)
        capture(XCUIScreen.main.screenshot(), "foreground-finished-system-overlay-check")
    }

    func testLongRenderGoesHomeReturnsAndCancels() throws {
        try requireSeed()
        let app = openStudio(project: "QA Long Render", pro: true)
        if app.frame.width < 400 {
            let tall = app.buttons["9:18"].firstMatch
            if tall.isHittable { tall.tap() }
        }
        let start = app.buttons["Timelapse Oluştur"]
        let cancel = app.buttons["İptal Et"]
        start.tap()
        XCTAssertTrue(cancel.waitForExistence(timeout: 8))
        capture(app.screenshot(), "long-render-foreground")
        XCUIDevice.shared.press(.home)
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5) || app.state == .runningBackgroundSuspended)
        capture(XCUIScreen.main.screenshot(), "long-render-home")
        RunLoop.current.run(until: .now.addingTimeInterval(8))
        capture(XCUIScreen.main.screenshot(), "long-render-home-after-8-seconds")
        if system.frame.width >= 400 {
            system.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.03)).press(forDuration: 0.8)
            capture(XCUIScreen.main.screenshot(), "long-render-system-indicator-pressed")
        }
        let top = system.coordinate(withNormalizedOffset: CGVector(dx: 0.14, dy: 0.006))
        let down = system.coordinate(withNormalizedOffset: CGVector(dx: 0.14, dy: 0.72))
        top.press(forDuration: 0.05, thenDragTo: down)
        capture(XCUIScreen.main.screenshot(), "long-render-notification-center")
        app.activate()
        let save = app.buttons["saveToLibraryButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 240), "Render should finish after backgrounding, without pressing Create again.")
        capture(app.screenshot(), "long-render-preview")
        let rerender = app.buttons["Yeniden Oluştur"]
        reveal(rerender, in: app)
        rerender.tap()
        XCTAssertTrue(cancel.waitForExistence(timeout: 8))
        cancel.tap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 8))
        XCUIDevice.shared.press(.home)
        capture(XCUIScreen.main.screenshot(), "long-render-after-cancel-home")
    }

    func testChooseUnevenBeatFromSystemFilesAndCreate() throws {
        try requireSeed()
        let app = openStudio(project: "QA Beat Render", pro: true)
        let off = app.buttons["Kapalı"].firstMatch
        reveal(off, in: app)
        off.tap()
        let fromFiles = app.buttons["chooseSoundtrackFile"].firstMatch
        reveal(fromFiles, in: app)
        fromFiles.tap()
        capture(XCUIScreen.main.screenshot(), "audio-file-picker-initial")
        let name = "QA-Uneven-Beat-Verified"
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        if !file.waitForExistence(timeout: 3) {
            let browse = app.buttons.matching(NSPredicate(format: "label IN %@", ["Göz At", "Gözat", "Browse"])).firstMatch
            if browse.isHittable { browse.tap() }
            let location = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["iPhone’umda", "iPhone’um Üzerinde", "iPhone’umda", "On My iPhone"])).firstMatch
            if location.waitForExistence(timeout: 3), location.isHittable { location.tap() }
        }
        capture(XCUIScreen.main.screenshot(), "audio-file-picker-location")
        XCTAssertTrue(file.waitForExistence(timeout: 8), "Place the QA WAV in the simulator's On My iPhone provider.")
        file.tap()
        let title = app.buttons[name]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        let sync = app.switches["Ritme senkronla"]
        reveal(sync, in: app)
        if sync.value as? String != "1" { sync.tap() }
        XCTAssertEqual(sync.value as? String, "1")
        capture(app.screenshot(), "audio-stock-files-imported")
        let start = app.buttons["Timelapse Oluştur"]
        let header = app.navigationBars["Timelapse"]
        for _ in 0..<8 where !start.isHittable || start.frame.midY <= header.frame.maxY + 12 {
            app.swipeDown()
        }
        XCTAssertTrue(start.isHittable)
        XCTAssertGreaterThan(start.frame.midY, header.frame.maxY + 12)
        start.tap()
        let ready = app.buttons["saveToLibraryButton"]
        XCTAssertTrue(ready.waitForExistence(timeout: 40))
        capture(app.screenshot(), "audio-render-preview")
        let write = app.buttons["studioWriteCaption"]
        reveal(write, in: app)
        write.tap()
        let caption = app.staticTexts["studioShareCaption"]
        XCTAssertTrue(caption.waitForExistence(timeout: 5))
        XCTAssertTrue(caption.label.contains("QA Beat Render"))
        let copy = app.buttons["studioCopyCaption"]
        reveal(copy, in: app)
        copy.tap()
        capture(app.screenshot(), "share-caption-draft")
    }

    func testNoIslandNotificationCenterCancelAndTerminate() throws {
        try requireSeed()
        let app = openStudio(project: "QA Long Render", pro: true)
        guard app.frame.width < 400 else { throw XCTSkip("Run this test on the iPhone 14 QA simulator without Dynamic Island.") }
        let start = app.buttons["Timelapse Oluştur"]
        let cancel = app.buttons["İptal Et"]
        start.tap()
        XCTAssertTrue(cancel.waitForExistence(timeout: 8))
        capture(XCUIScreen.main.screenshot(), "no-island-during-render")
        XCUIDevice.shared.press(.home)
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let edge = system.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.004))
        edge.press(forDuration: 0.05, thenDragTo: system.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.72)))
        XCTAssertFalse(system.staticTexts["Timelapse oluşturuluyor…"].exists)
        capture(XCUIScreen.main.screenshot(), "no-island-notification-center-during-render")
        app.activate()
        XCTAssertTrue(cancel.waitForExistence(timeout: 6))
        cancel.tap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 8))
        XCUIDevice.shared.press(.home)
        RunLoop.current.run(until: .now.addingTimeInterval(1))
        XCTAssertFalse(system.staticTexts["Timelapse oluşturuluyor…"].exists)
        capture(XCUIScreen.main.screenshot(), "no-island-after-cancel")

        app.activate()
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        start.tap()
        XCTAssertTrue(cancel.waitForExistence(timeout: 8))
        app.terminate()
        app.launch()
        let projects = app.buttons["projectsTab"]
        XCTAssertTrue(projects.waitForExistence(timeout: 10))
        XCTAssertFalse(cancel.exists)
        openProject("QA Long Render", in: app)
        let export = app.buttons["exportButton"]
        reveal(export, in: app)
        export.tap()
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        XCTAssertFalse(cancel.exists)
        XCTAssertFalse(app.buttons["saveToLibraryButton"].exists)
        capture(app.screenshot(), "no-island-after-terminate-and-relaunch")
    }

    func testPaywallDisclosuresInLightAndDarkAppearance() throws {
        try requireSeed()
        for theme in ["paper", "fjord"] {
            let app = launch(pro: false, theme: theme, inMemory: true)
            let settings = app.buttons["settingsButton"]
            XCTAssertTrue(settings.waitForExistence(timeout: 10))
            settings.tap()
            let membership = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Flapse Pro'ya Geç")).firstMatch
            XCTAssertTrue(membership.waitForExistence(timeout: 8))
            membership.tap()
            let privacy = app.descendants(matching: .any)["Gizlilik Politikası"].firstMatch
            reveal(privacy, in: app)
            capture(app.screenshot(), "paywall-disclosures-\(theme)")
            app.terminate()
        }
    }

    func testStudioPresentationInLightAndDarkAppearance() throws {
        try requireSeed()
        for theme in ["film_negative", "fjord"] {
            let app = launch(pro: true, theme: theme)
            openProject("QA Beat Render", in: app)
            let export = app.buttons["exportButton"]
            reveal(export, in: app)
            export.tap()
            let create = app.buttons["Timelapse Oluştur"]
            XCTAssertTrue(create.waitForExistence(timeout: 10))
            XCTAssertTrue(create.isHittable)
            XCTAssertTrue(app.staticTexts["studioIdleCaption"].waitForExistence(timeout: 8))
            XCTAssertFalse(app.staticTexts["projectDetailTitle"].exists)
            capture(XCUIScreen.main.screenshot(), "studio-presentation-\(theme)")
            let close = app.buttons["Kapat"]
            XCTAssertTrue(close.isHittable)
            if theme == "film_negative" {
                close.tap()
            } else {
                let header = app.navigationBars["Timelapse"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                let lower = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9))
                header.press(forDuration: 0.05, thenDragTo: lower)
            }
            XCTAssertTrue(export.waitForExistence(timeout: 8))
            XCTAssertTrue(app.staticTexts["projectDetailTitle"].waitForExistence(timeout: 8))
            app.terminate()
        }
    }

    func testStudioRemainsUsableAtLargestAccessibilityTextSize() throws {
        try requireSeed()
        // Use the simulator's content-size setting, not a launch preference that
        // can mask the system's effective Dynamic Type category.
        let app = launch(pro: true, theme: "paper")
        openProject("QA Beat Render", in: app)
        let export = app.buttons["exportButton"]
        reveal(export, in: app)
        export.tap()
        let caption = app.staticTexts["studioIdleCaption"]
        XCTAssertTrue(caption.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(caption.frame.height, 36, "Set the simulator's system content size to accessibility-extra-extra-extra-large before running.")
        XCTAssertTrue(app.frame.contains(caption.frame))
        capture(XCUIScreen.main.screenshot(), "studio-accessibility-largest-text")
        reveal(app.buttons["Timelapse Oluştur"], in: app)
        reveal(app.buttons["16:9"].firstMatch, in: app)
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "liquidGlassSegments").firstMatch.exists)
        let close = app.buttons["Kapat"]
        XCTAssertTrue(close.isHittable)
        close.tap()
        XCTAssertTrue(export.waitForExistence(timeout: 8))
    }

    func testStudioBrandInIdleAndRenderingStates() throws {
        try requireSeed()
        let app = launch(pro: true, theme: "film_negative")
        openProject("QA Long Render", in: app)
        let export = app.buttons["exportButton"]
        reveal(export, in: app)
        export.tap()
        let create = app.buttons["Timelapse Oluştur"]
        XCTAssertTrue(create.waitForExistence(timeout: 12))
        XCTAssertTrue(create.isHittable)
        capture(XCUIScreen.main.screenshot(), "studio-brand-idle")
        create.tap()
        let cancel = app.buttons["cancelRenderButton"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["studioIdleCaption"].exists)
        capture(XCUIScreen.main.screenshot(), "studio-brand-rendering")
        cancel.tap()
        XCTAssertTrue(create.waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["studioIdleCaption"].exists)
    }

    func testStudioRatiosAndPrimaryControls() throws {
        try requireSeed()
        let app = openStudio(project: "QA Beat Render", pro: true)
        let preview = app.descendants(matching: .any)["studioPreviewFrame"].firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 8))
        let ratios: [(String, Double)] = [("3:4", 3.0 / 4), ("9:16", 9.0 / 16), ("9:18", 0.5), ("1:1", 1), ("4:3", 4.0 / 3), ("16:9", 16.0 / 9)]
        for (label, ratio) in ratios {
            let option = app.buttons[label].firstMatch
            reveal(option, in: app)
            // XCUI can mark a partially visible segment as hittable at the bottom
            // safe area. Give the segmented control room for a real tap.
            if option.frame.midY > app.frame.maxY - 50 {
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.77))
                let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.56))
                start.press(forDuration: 0.05, thenDragTo: end)
            }
            option.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                preview.value as? String == label
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 4), .completed, "Preview selection did not change to \(label); picker selected: \(option.isSelected)")
            // Inspect the actual preview after bringing it back below the navigation bar.
            if preview.frame.minY < 120 { app.swipeDown() }
            let sized = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                let rect = preview.frame
                return rect.height > 0 && abs(rect.width / rect.height - ratio) < 0.035
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [sized], timeout: 4), .completed, "\(label), preview \(preview.frame)")
            XCTAssertGreaterThanOrEqual(preview.frame.minX, app.frame.minX + 15)
            XCTAssertLessThanOrEqual(preview.frame.maxX, app.frame.maxX - 15)
            capture(XCUIScreen.main.screenshot(), "studio-ratio-\(label.replacingOccurrences(of: ":", with: "x"))")
        }
        let speed = app.sliders["studioSpeedSlider"]
        let zoom = app.sliders["studioZoomSlider"]
        for slider in [speed, zoom] {
            reveal(slider, in: app)
            let before = slider.value as? String
            slider.adjust(toNormalizedSliderPosition: 0.7)
            XCTAssertNotEqual(slider.value as? String, before)
        }
        let date = app.switches["Tarih damgası"]
        reveal(date, in: app)
        date.tap()
        XCTAssertTrue(app.staticTexts["Tarih konumu"].waitForExistence(timeout: 5))
        let note = app.textFields["Not ekle…"]
        reveal(note, in: app)
        note.tap()
        note.typeText("QA\n")
        XCTAssertFalse(app.buttons["Notu uygula"].exists)
    }

    func testStudioManualRhythmApplyAndReset() throws {
        try requireSeed()
        let app = openStudio(project: "QA Beat Render", pro: true)
        let music = app.buttons["Kapalı"].firstMatch
        reveal(music, in: app)
        music.tap()
        let track = app.staticTexts["Sakin"]
        XCTAssertTrue(track.waitForExistence(timeout: 6))
        track.tap()
        let timeline = app.buttons["Ritim zaman çizelgesi"]
        reveal(timeline, in: app)
        timeline.tap()
        let shift = app.buttons["Geçişi bir video karesi sonraya al"]
        XCTAssertTrue(shift.waitForExistence(timeout: 12))
        reveal(shift, in: app)
        shift.tap()
        let offset = app.sliders["rhythmSoundtrackOffset"]
        reveal(offset, in: app)
        let before = offset.value as? String
        offset.adjust(toNormalizedSliderPosition: 0.15)
        XCTAssertNotEqual(offset.value as? String, before)
        capture(XCUIScreen.main.screenshot(), "studio-manual-rhythm-adjusted")
        app.buttons["Uygula"].tap()
        let reset = app.buttons["Manuel senkronu sıfırla"]
        XCTAssertTrue(reset.waitForExistence(timeout: 8))
        reveal(reset, in: app)
        reset.tap()
        XCTAssertTrue(reset.waitForNonExistence(timeout: 5))
    }

    func testBatchDateAndLocationActionsRemainReachable() throws {
        try requireSeed()
        let app = launch(pro: true, theme: "fjord")
        openProject("QA Batch Metadata", in: app)
        let select = app.buttons["timelineSelectButton"]
        reveal(select, in: app)
        select.tap()
        let all = app.buttons["timelineSelectAllButton"]
        let date = app.buttons["batchDateButton"]
        let location = app.buttons["batchLocationButton"]
        XCTAssertTrue(all.waitForExistence(timeout: 5))
        XCTAssertFalse(date.isEnabled)
        XCTAssertFalse(location.isEnabled)
        all.tap()
        XCTAssertTrue(date.isHittable && date.isEnabled)
        XCTAssertTrue(location.isHittable && location.isEnabled)
        XCTAssertFalse(app.buttons["projectsTab"].isHittable)
        capture(XCUIScreen.main.screenshot(), "timeline-batch-selection")
        date.tap()
        let apply = app.buttons["Uygula"]
        XCTAssertTrue(app.navigationBars["Tarihi Düzenle"].waitForExistence(timeout: 5))
        apply.tap()
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
        reveal(select, in: app)
        select.tap()
        all.tap()
        location.tap()
        let remove = app.buttons["Konumu Kaldır"]
        XCTAssertTrue(remove.waitForExistence(timeout: 6))
        remove.tap()
        XCTAssertTrue(remove.waitForNonExistence(timeout: 6))
        XCTAssertTrue(select.waitForExistence(timeout: 5))
    }

    func testProjectArchiveFormatsSaveToSystemDestination() throws {
        try requireSeed()
        let app = launch(pro: true, theme: "film_negative")
        openProject("QA Beat Render", in: app)
        let share = app.buttons["Projeyi paylaş"]
        for (label, evidence) in [("Klasör Olarak", "folder"), ("Tek Dosya Olarak", "single-file")] {
            XCTAssertTrue(share.waitForExistence(timeout: 8))
            share.tap()
            let format = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
            reveal(format, in: app)
            format.tap()
            let save = app.buttons.matching(NSPredicate(format: "label IN %@", ["Kaydet", "Save", "Kopyala", "Copy"])).firstMatch
            XCTAssertTrue(save.waitForExistence(timeout: 15))
            XCTAssertFalse(app.alerts["Arşiv oluşturulamadı"].exists)
            capture(XCUIScreen.main.screenshot(), "archive-destination-\(evidence)")
            XCTAssertTrue(save.isHittable)
            save.tap()
            XCTAssertTrue(save.waitForNonExistence(timeout: 12))
            XCTAssertTrue(share.isHittable)
            XCTAssertFalse(app.alerts["Arşiv oluşturulamadı"].exists)
        }
    }

    private func requireSeed() throws {
        guard ProcessInfo.processInfo.environment["FLAPSE_QA_MEDIA_UI"] == "1" else {
            throw XCTSkip("Use an isolated simulator with QA projects and external audio staged in Files.")
        }
        continueAfterFailure = false
    }

    private func openStudio(project title: String, pro: Bool) -> XCUIApplication {
        let app = launch(pro: pro, theme: pro ? "fjord" : "paper")
        openProject(title, in: app)
        let export = app.buttons["exportButton"]
        reveal(export, in: app)
        export.tap()
        XCTAssertTrue(app.buttons["Timelapse Oluştur"].waitForExistence(timeout: 10))
        return app
    }

    private func launch(pro: Bool, theme: String, inMemory: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR", "-hasSeenWelcome", "YES", "-appTheme", theme, "-debug.store.proOverride", pro ? "YES" : "NO"]
        if inMemory { app.launchArguments.append("--uitests") }
        app.launch()
        return app
    }

    private func openProject(_ title: String, in app: XCUIApplication) {
        let projects = app.buttons["projectsTab"]
        XCTAssertTrue(projects.waitForExistence(timeout: 12))
        projects.tap()
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in projects.isSelected }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 4), .completed)
        let card = app.buttons["projectCard-\(title)"]
        reveal(card, in: app)
        card.tap()
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<7 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable, "Could not reach \(element)")
    }

    private func capture(_ screenshot: XCUIScreenshot, _ name: String) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
