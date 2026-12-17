import XCTest

final class FlowTests: XCTestCase {
    func testLibraryFiltersDoNotOpenAnExercise() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--screen-library"]
        app.launch()
        XCTAssertTrue(app.buttons["program.mobility"].waitForExistence(timeout: 10))

        // Tap screen coordinates so oversized image hit areas cannot be hidden
        // by accessibility-based activation of the category buttons.
        let selections = [("mobility", "march"), ("balance", "weight-shift"), ("strength", "mini-squat"),
                          ("all", "march")]
        for (category, exercise) in selections {
            let filter = app.buttons["program.\(category)"]
            XCTAssertTrue(filter.isHittable)
            for point in [CGVector(dx: 0.5, dy: 0.5), CGVector(dx: 0.9, dy: 0.85)] {
                filter.coordinate(withNormalizedOffset: point).tap()
                XCTAssertFalse(app.buttons["instruction.next"].exists, "Tapping \(category) must only filter the library")
                XCTAssertTrue(filter.isSelected, "\(category) should become selected")
                XCTAssertTrue(app.buttons["technique.\(exercise)"].waitForExistence(timeout: 5))
            }
        }

        app.buttons["technique.march"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
        XCTAssertTrue(app.buttons["instruction.next"].waitForExistence(timeout: 5), "The visible photo must still open its exercise")
    }

    func testHomeShortcutsOpenTheSelectedProgram() {
        let programs = [("balance", "weight-shift"), ("strength", "mini-squat"), ("mobility", "march")]
        for (program, exercise) in programs {
            let app = XCUIApplication()
            app.launch()
            let train = app.buttons["home.train"]
            XCTAssertTrue(train.waitForExistence(timeout: 10))
            XCTAssertTrue(train.label.contains("Train Now"))
            let shortcut = app.buttons["home.program.\(program)"]
            XCTAssertTrue(shortcut.isHittable, "\(program) should be visible immediately on Home")
            shortcut.tap()
            XCTAssertTrue(app.buttons["technique.\(exercise)"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["program.\(program)"].isSelected)
            if exercise == "mini-squat" {
                XCTAssertTrue(app.buttons["technique.mini-squat"].label.contains("Quads · Glutes"))
                XCTAssertFalse(app.staticTexts["A gentle way to work your legs."].exists)
            }
            capture("exercise-cards-\(program)", in: app)
            app.swipeUp()
            capture("exercise-cards-\(program)-more", in: app)
            app.terminate()
        }
    }

    func testDemonstrationComesFirstAndPlaybackControlsWork() {
        let app = XCUIApplication()
        app.launchArguments = ["--screen-detail"]
        app.launch()
        let video = app.descendants(matching: .any)["demonstration.video"].firstMatch
        let playback = app.buttons["demonstration.playback"]
        let speed = app.buttons["demonstration.speed"]
        let instruction = app.staticTexts["instruction.text"]
        XCTAssertTrue(playback.waitForExistence(timeout: 10))
        XCTAssertTrue(video.exists)
        XCTAssertTrue(video.isHittable)
        XCTAssertTrue(playback.isHittable)
        XCTAssertTrue(speed.isHittable)
        XCTAssertTrue(instruction.isHittable)
        XCTAssertLessThanOrEqual(video.frame.maxY, playback.frame.minY)
        XCTAssertLessThanOrEqual(playback.frame.maxY, instruction.frame.minY)
        XCTAssertFalse(app.buttons["demonstration.mirror"].exists)

        // Start from the current state so this also works when Reduce Motion is enabled.
        let startedPlaying = playback.label.contains("Pause")
        playback.tap()
        XCTAssertTrue(playback.label.contains(startedPlaying ? "Play" : "Pause"))
        playback.tap()
        XCTAssertTrue(playback.label.contains(startedPlaying ? "Pause" : "Play"))

        XCTAssertEqual(speed.value as? String, "1×")
        speed.tap()
        XCTAssertTrue(app.buttons["demonstration.speed.0.5"].waitForExistence(timeout: 5))
        for rate in ["0.25", "0.5", "0.75", "1", "1.25", "1.5"] {
            XCTAssertTrue(app.buttons["demonstration.speed.\(rate)"].exists)
        }
        app.buttons["demonstration.speed.0.5"].tap()
        XCTAssertEqual(speed.value as? String, "0.5×")
        speed.tap()
        XCTAssertTrue(app.buttons["demonstration.speed.1.5"].waitForExistence(timeout: 5))
        app.buttons["demonstration.speed.1.5"].tap()
        XCTAssertEqual(speed.value as? String, "1.5×")
    }

    func testGuestCanSelectTechniqueAndReviewSafety() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["home.train"].waitForExistence(timeout: 10))
        app.buttons["home.train"].tap()
        XCTAssertTrue(app.buttons["technique.march"].waitForExistence(timeout: 5))
        app.buttons["technique.march"].tap()
        let previous = app.buttons["instruction.previous"]
        let next = app.buttons["instruction.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        XCTAssertFalse(previous.isEnabled)
        XCTAssertEqual(app.staticTexts["instruction.text"].label, "Stand tall near a wall or stable surface for support.")
        next.tap()
        XCTAssertEqual(app.staticTexts["instruction.text"].label, "Lift one knee a little, then place your foot down gently.")
        previous.tap()
        XCTAssertEqual(app.staticTexts["instruction.text"].label, "Stand tall near a wall or stable surface for support.")
        next.tap()
        next.tap()
        XCTAssertEqual(app.staticTexts["instruction.text"].label, "Alternate legs at your own pace. Small steps are enough.")
        next.tap()
        let ready = app.buttons["training.ready"]
        XCTAssertTrue(ready.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Ready to move?"].exists)
        XCTAssertTrue(ready.label.contains("Open camera"))
        XCTAssertTrue(ready.isEnabled)
        XCTAssertTrue(ready.isHittable)
        XCTAssertFalse(app.switches["training.consent"].exists)
        XCTAssertTrue(previous.label.contains("Review steps"))
        XCTAssertTrue(previous.isHittable)
        capture("readiness-default", in: app)
        previous.tap()
        XCTAssertTrue(next.exists)
        XCTAssertEqual(app.staticTexts["instruction.text"].label, "Alternate legs at your own pace. Small steps are enough.")
    }

    func testComplimentaryExerciseOpensCameraForArmRaisesWithoutPurchase() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--screen-arm-raise"]
        app.launch()
        let next = app.buttons["instruction.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        for _ in 0..<3 { next.tap() }
        let offer = app.staticTexts["First exercise free"]
        // Never reset the user's real entitlement just to manufacture test eligibility.
        try XCTSkipUnless(offer.exists, "This simulator's complimentary exercise was already used")
        app.buttons["training.ready"].tap()
        XCTAssertTrue(app.staticTexts["training.title"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Find your frame"].exists)
        XCTAssertFalse(app.staticTexts["Head to feet in frame"].exists)
        XCTAssertFalse(app.staticTexts["paywall.billingTerms"].exists)
        capture("camera-unavailable", in: app)
    }

    func testLargeTextKeepsStepNavigationAvailable() {
        let app = XCUIApplication()
        app.launchArguments = ["--screen-detail", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let next = app.buttons["instruction.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        XCTAssertTrue(next.isHittable)
        let playback = app.buttons["demonstration.playback"]
        let speed = app.buttons["demonstration.speed"]
        let video = app.descendants(matching: .any)["demonstration.video"].firstMatch
        XCTAssertEqual(playback.frame.width, video.frame.width, accuracy: 1)
        XCTAssertEqual(speed.frame.width, video.frame.width, accuracy: 1)
        XCTAssertLessThanOrEqual(playback.frame.maxY, speed.frame.minY)
        next.tap()
        XCTAssertTrue(app.buttons["instruction.previous"].isHittable)
        XCTAssertTrue(app.staticTexts["instruction.text"].exists)
        next.tap()
        next.tap()
        let ready = app.buttons["training.ready"]
        let review = app.buttons["instruction.previous"]
        XCTAssertTrue(ready.waitForExistence(timeout: 5))
        XCTAssertTrue(ready.isEnabled)
        XCTAssertTrue(ready.isHittable)
        XCTAssertTrue(review.label.contains("Review steps"))
        XCTAssertTrue(review.isHittable)
        capture("readiness-largest-text", in: app)
    }

    func testPaywallDisclosesRecurringWeeklyPlan() {
        let app = XCUIApplication()
        app.launchArguments = ["--screen-paywall"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Weekly"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Renews every week"].exists)
        app.swipeUp()
        app.swipeUp()
        let terms = app.staticTexts["paywall.billingTerms"]
        XCTAssertTrue(terms.exists)
        XCTAssertTrue(terms.label.contains("payment begins after the trial"))
        XCTAssertTrue(terms.label.contains("24 hours"))
        XCTAssertTrue(app.staticTexts["Cancel anytime in You → Manage subscription."].exists)
        XCTAssertTrue(app.buttons["Restore purchases"].exists)
        XCTAssertTrue(app.buttons["Privacy"].exists)
        XCTAssertTrue(app.buttons["Terms"].exists)
    }

    private func capture(_ name: String, in app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
