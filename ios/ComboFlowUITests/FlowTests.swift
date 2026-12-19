import XCTest

final class FlowTests: XCTestCase {
    func testLibraryPreviewAndCloseUpPreservePausedInstruction() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--screen-library"]
        app.launch()
        let card = app.buttons["technique.march"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        XCTAssertTrue(card.label.contains("switch legs"))
        let previews = app.buttons["library.previews"]
        if previews.exists {
            previews.tap()
            XCTAssertTrue(previews.label.contains("Play"), previews.label)
            previews.tap()
            XCTAssertTrue(previews.label.contains("Pause"), previews.label)
        }
        card.tap()
        let playback = app.buttons["demonstration.playback"]
        XCTAssertTrue(playback.waitForExistence(timeout: 5))
        if playback.label.contains("Pause") { playback.tap() }
        let zoom = app.buttons["demonstration.zoom"]
        let instruction = app.staticTexts["instruction.text"]
        let setup = instruction.label
        XCTAssertTrue(zoom.label.contains("Close-up"), zoom.label)
        zoom.tap()
        XCTAssertTrue(zoom.label.contains("Full body"), zoom.label)
        XCTAssertEqual(setup, instruction.label)
        XCTAssertTrue(playback.label.contains("Play"))
        zoom.tap()
        switchMode(toFullMovement: true, in: app)
        XCTAssertTrue(zoom.label.contains("Full body"))
        XCTAssertTrue(instruction.label.contains("switch legs"))
        XCTAssertTrue(playback.label.contains("Play"))
        capture("guided-march-preview", in: app)
    }

    func testLibraryFiltersDoNotOpenAnExercise() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--screen-library"]
        app.launch()
        XCTAssertTrue(app.buttons["program.mobility"].waitForExistence(timeout: 10))

        // Tap screen coordinates so oversized image hit areas cannot be hidden
        // by accessibility-based activation of the category buttons.
        let selections = [("mobility", "march"), ("balance", "weight-shift"), ("strength", "mini-squat"),
                          ("chair", "seated-march"), ("all", "march")]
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
        XCTAssertTrue(app.buttons["instruction.next"].waitForExistence(timeout: 5), "Tapping Flo’s preview must open its exercise")
    }

    func testHomeShortcutsOpenTheSelectedProgram() {
        let programs = [("balance", "weight-shift"), ("strength", "mini-squat"), ("mobility", "march"), ("chair", "seated-march")]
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
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--screen-detail"]
        app.launch()
        let video = app.descendants(matching: .any)["demonstration.video"].firstMatch
        let playback = app.buttons["demonstration.playback"]
        let speed = app.buttons["demonstration.speed"]
        let instruction = app.staticTexts["instruction.text"]
        XCTAssertTrue(playback.waitForExistence(timeout: 10))
        assertControlsOnAnimation(in: app)
        XCTAssertTrue(instruction.isHittable)
        for index in 1...3 {
            let step = app.buttons["instruction.step.\(index)"]
            XCTAssertTrue(step.isHittable)
            XCTAssertLessThanOrEqual(video.frame.maxY, step.frame.minY)
            XCTAssertLessThanOrEqual(step.frame.maxY, instruction.frame.minY)
        }
        XCTAssertFalse(app.buttons["demonstration.mirror"].exists)

        // Tapping Flo leaves the instructions visible and doesn't change playback.
        let action = playback.label
        video.tap()
        XCTAssertFalse(playback.exists)
        XCTAssertFalse(speed.exists)
        XCTAssertFalse(app.buttons["demonstration.zoom"].exists)
        XCTAssertTrue(app.buttons["instruction.step.1"].isSelected)
        XCTAssertTrue(instruction.isHittable)
        video.tap()
        XCTAssertTrue(playback.waitForExistence(timeout: 3))
        XCTAssertEqual(playback.label, action)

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
        XCTAssertTrue(app.buttons["demonstration.speed.1"].label.contains("Real time"))
        capture("playback-settings", in: app)
        app.buttons["demonstration.speed.0.5"].tap()
        XCTAssertEqual(speed.value as? String, "0.5×")
        speed.tap()
        XCTAssertTrue(app.buttons["demonstration.speed.1.5"].waitForExistence(timeout: 5))
        app.buttons["demonstration.speed.1.5"].tap()
        XCTAssertEqual(speed.value as? String, "1.5×")
    }

    func testTutorialPlaysOnlyTheSelectedStepUntilReplayOrNext() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--screen-arm-raise"]
        app.launch()
        let start = app.buttons["instruction.step.1"]
        let lift = app.buttons["instruction.step.2"]
        let lower = app.buttons["instruction.step.3"]
        let playback = app.buttons["demonstration.playback"]
        let replay = app.buttons["Replay"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        XCTAssertTrue(start.isSelected)
        if playback.label.contains("Play") { playback.tap() }
        lift.tap()
        XCTAssertTrue(lift.isSelected)
        XCTAssertFalse(start.isSelected)
        XCTAssertTrue(replay.waitForExistence(timeout: 6))
        XCTAssertTrue(lift.isSelected)
        capture("tutorial-held", in: app)
        playback.tap()
        XCTAssertTrue(playback.label.contains("Pause"))
        XCTAssertTrue(replay.waitForExistence(timeout: 6))
        app.buttons["instruction.next"].tap()
        XCTAssertTrue(lower.isSelected)
        XCTAssertTrue(app.staticTexts["instruction.text"].label.contains("Lower"))
        XCTAssertTrue(replay.waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["training.ready"].exists)
        switchMode(toFullMovement: true, in: app)
        XCTAssertTrue(playback.label.contains("Pause"))
        XCTAssertFalse(lower.exists)
        app.buttons["instruction.next"].tap()
        XCTAssertTrue(app.buttons["training.ready"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["training.title"].exists)
    }

    func testTutorialStepsAndFullMovementKeepPlaybackSettings() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--screen-arm-raise"]
        app.launch()
        let instruction = app.staticTexts["instruction.text"]
        let next = app.buttons["instruction.next"]
        let playback = app.buttons["demonstration.playback"]
        XCTAssertTrue(playback.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["instruction.step.1"].isSelected)
        if playback.label.contains("Pause") { playback.tap() }

        // Wait for each new instruction and its paused pose before capturing the screen.
        func captureStep(_ name: String, containing action: String) {
            XCTAssertTrue(instruction.waitForExistence(timeout: 4))
            XCTAssertTrue(instruction.label.lowercased().contains(action), instruction.label)
            XCTAssertTrue(playback.label.contains("Play"))
            capture(name, in: app)
        }
        captureStep("tutorial-setup", containing: "sides")
        next.tap()
        captureStep("tutorial-raise", containing: "lift")
        next.tap()
        captureStep("tutorial-lower", containing: "lower")
        let lowering = instruction.label

        let speed = app.buttons["demonstration.speed"]
        let angle = app.buttons["demonstration.angle"]
        speed.tap()
        let half = app.buttons["demonstration.speed.0.5"]
        XCTAssertTrue(half.waitForExistence(timeout: 5))
        half.tap()
        angle.tap()
        XCTAssertTrue(app.buttons["Front"].waitForExistence(timeout: 4))
        app.buttons["Front"].tap()

        for full in [true, false] {
            switchMode(toFullMovement: full, in: app)
            XCTAssertTrue(playback.label.contains("Play"))
            XCTAssertEqual(speed.value as? String, "0.5×")
            XCTAssertEqual(angle.value as? String, "Front")
            if full { capture("tutorial-full", in: app) }
        }
        XCTAssertEqual(instruction.label, lowering)
    }

    func testLiveCoachDefaultsOffAndCanDeclineWithoutOpeningCameraOrMicrophone() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--screen-coach-consent"]
        app.launch()
        let choice = app.switches["training.liveCoach"].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 10))
        XCTAssertEqual(choice.value as? String, "0")
        choice.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
        let alert = app.alerts["Share camera and microphone?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts.containing(NSPredicate(format: "label CONTAINS 'OpenAI'")).firstMatch.exists)
        XCTAssertTrue(alert.staticTexts.containing(NSPredicate(format: "label CONTAINS 'GPT-Live-1.2'")).firstMatch.exists)
        XCTAssertTrue(alert.buttons["Share for this set"].exists)
        alert.buttons["Keep on iPhone"].tap()
        XCTAssertEqual(choice.value as? String, "0")
        XCTAssertFalse(app.buttons["training.record"].exists)
    }

    private func openChairExercise(_ id: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launch()
        let chair = app.buttons["home.program.chair"]
        XCTAssertTrue(chair.waitForExistence(timeout: 10))
        chair.tap()
        XCTAssertTrue(app.buttons["technique.seated-march"].waitForExistence(timeout: 5))
        let card = app.buttons["technique.\(id)"]
        for _ in 0..<5 {
            if card.exists && card.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(card.isHittable)
        card.tap()
        XCTAssertTrue(app.buttons["instruction.step.1"].waitForExistence(timeout: 5))
        return app
    }

    func testSeatedRowsCanJumpStraightToPull() {
        continueAfterFailure = false
        let app = openChairExercise("seated-row")
        let playback = app.buttons["demonstration.playback"]
        if playback.label.contains("Play") { playback.tap() }
        let pull = app.buttons["instruction.step.3"]
        XCTAssertTrue(pull.label.contains("Pull"))
        pull.tap()
        XCTAssertTrue(app.buttons["Replay"].waitForExistence(timeout: 6))
        XCTAssertTrue(pull.isSelected)
        XCTAssertTrue(app.staticTexts["instruction.text"].label.contains("Draw your elbows back"))
        capture("seated-rows-pull", in: app)
    }

    func testSeatedReachesShowsStartingPostureThenReachAndLower() {
        continueAfterFailure = false
        let app = openChairExercise("seated-reach")
        let next = app.buttons["instruction.next"]
        let playback = app.buttons["demonstration.playback"]
        let instruction = app.staticTexts["instruction.text"]
        if playback.label.contains("Play") { playback.tap() }
        XCTAssertTrue(app.buttons["instruction.step.1"].isSelected)
        XCTAssertTrue(instruction.label.contains("arms relaxed"))
        capture("tutorial-seated-start", in: app)
        next.tap()
        XCTAssertTrue(app.buttons["instruction.step.2"].isSelected)
        XCTAssertTrue(instruction.label.contains("Reach one arm"))
        XCTAssertTrue(app.buttons["Replay"].waitForExistence(timeout: 5))
        capture("tutorial-seated-reach", in: app)
        next.tap()
        let lower = app.buttons["instruction.step.3"]
        XCTAssertTrue(lower.isSelected)
        XCTAssertTrue(lower.label.contains("Lower"))
        XCTAssertTrue(instruction.label.contains("Lower your arm"))
        XCTAssertTrue(app.buttons["Replay"].waitForExistence(timeout: 5))
        capture("tutorial-seated-finish", in: app)
        switchMode(toFullMovement: true, in: app)
        XCTAssertTrue(instruction.label.contains("switch"))
        playback.tap()
        app.buttons["instruction.previous"].tap()
        XCTAssertTrue(lower.isSelected)
        XCTAssertTrue(playback.label.contains("Play"))
        capture("tutorial-seated-lower", in: app)
    }

    func testChairExerciseCanChangeAngleWhilePaused() {
        continueAfterFailure = false
        let app = openChairExercise("seated-march")
        let playback = app.buttons["demonstration.playback"]
        if playback.label.contains("Pause") { playback.tap() }
        let angle = app.buttons["demonstration.angle"]
        XCTAssertTrue(angle.isHittable)
        angle.tap()
        let side = app.buttons["Side"]
        XCTAssertTrue(side.waitForExistence(timeout: 4))
        side.tap()
        XCTAssertEqual(angle.value as? String, "Side")
        XCTAssertTrue(playback.label.contains("Play"))
        capture("chair-side-view", in: app)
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

    func testLocalPracticeCanReopenCameraWithoutPurchase() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--screen-arm-raise"]
        app.launch()
        let next = app.buttons["instruction.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        for _ in 0..<3 { next.tap() }
        for attempt in 1...2 {
            let ready = app.buttons["training.ready"]
            XCTAssertTrue(ready.waitForExistence(timeout: 5))
            ready.tap()
            XCTAssertTrue(app.staticTexts["training.title"].waitForExistence(timeout: 10))
            XCTAssertFalse(app.staticTexts["paywall.billingTerms"].exists)
            if attempt == 1 { app.buttons["Close"].tap() }
        }
        XCTAssertFalse(app.staticTexts["Find your frame"].exists)
        XCTAssertFalse(app.staticTexts["Head to feet in frame"].exists)
        capture("camera-unavailable", in: app)
    }

    func testCameraCoachOffersProWithoutStartingPracticeOrRequestingMedia() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--screen-detail"]
        app.launch()
        let next = app.buttons["instruction.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        for _ in 0..<3 { next.tap() }
        let plans = app.buttons["training.coachPlans"]
        XCTAssertTrue(plans.waitForExistence(timeout: 5))
        XCTAssertFalse(app.switches["training.liveCoach"].exists)
        if !plans.isHittable { app.swipeUp() }
        plans.tap()
        XCTAssertTrue(app.staticTexts["Camera Coach with Flo"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts["Share camera and microphone?"].exists)
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["training.ready"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["training.title"].exists)
    }

    func testLargeTextKeepsStepNavigationAvailable() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--screen-detail", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let next = app.buttons["instruction.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        assertControlsOnAnimation(in: app)
        capture("tutorial-largest-text", in: app)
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
        XCTAssertTrue(app.staticTexts["Camera Coach with Flo"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Remove ads throughout the app"].exists)
        XCTAssertTrue(app.staticTexts["Exercises, on-device camera review and your progress log stay free."].exists)
        XCTAssertTrue(app.staticTexts["Weekly"].exists)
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

    func testDragDemonstrationAroundFloWhilePausedAndPlaying() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--screen-detail"]
        app.launch()
        let playback = app.buttons["demonstration.playback"]
        XCTAssertTrue(playback.waitForExistence(timeout: 10))
        if playback.label.contains("Pause") { playback.tap() }
        let angle = app.buttons["demonstration.angle"]
        angle.tap()
        XCTAssertTrue(app.buttons["Back"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["Other side"].exists)
        app.buttons["Front"].tap()
        let video = app.descendants(matching: .any)["demonstration.video"].firstMatch
        func point(_ x: CGFloat) -> XCUICoordinate {
            video.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.55))
        }
        point(0.75).press(forDuration: 0.1, thenDragTo: point(0.25))
        XCTAssertTrue((angle.value as? String)?.hasPrefix("Back") == true)
        XCTAssertTrue(playback.label.contains("Play"))
        capture("march-back-view", in: app)
        playback.tap()
        point(0.25).press(forDuration: 0.1, thenDragTo: point(0.50))
        XCTAssertTrue((angle.value as? String)?.hasPrefix("Side") == true)
        XCTAssertTrue(playback.label.contains("Pause"))
    }

    func testRepeatedDragsDuringPlaybackKeepControlsResponsive() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--screen-detail"]
        app.launch()
        let playback = app.buttons["demonstration.playback"]
        XCTAssertTrue(playback.waitForExistence(timeout: 10))
        switchMode(toFullMovement: true, in: app)
        if playback.label.contains("Play") { playback.tap() }

        let video = app.descendants(matching: .any)["demonstration.video"].firstMatch
        let left = video.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.55))
        let right = video.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.55))
        let angle = app.buttons["demonstration.angle"]
        var previous = angle.value as? String
        for _ in 0..<3 {
            for (start, end) in [(right, left), (left, right)] {
                start.press(forDuration: 0.05, thenDragTo: end)
                let current = angle.value as? String
                XCTAssertTrue(current?.hasSuffix("°") == true)
                XCTAssertNotEqual(current, previous)
                previous = current
            }
        }

        XCTAssertTrue(playback.label.contains("Pause"))
        playback.tap()
        XCTAssertTrue(playback.label.contains("Play"))
        playback.tap()
        XCTAssertTrue(playback.label.contains("Pause"))
        XCTAssertEqual(angle.value as? String, previous)
    }

    private func assertControlsOnAnimation(in app: XCUIApplication) {
        let video = app.descendants(matching: .any)["demonstration.video"].firstMatch
        XCTAssertTrue(video.isHittable)
        let bounds = video.frame
        var frames: [CGRect] = []
        for id in [
            "demonstration.playback", "demonstration.speed", "demonstration.angle",
            "demonstration.zoom", "instruction.previous", "instruction.next",
        ] {
            let control = app.buttons[id]
            if id != "instruction.previous" { XCTAssertTrue(control.isHittable, id) }
            let frame = control.frame
            XCTAssertTrue(bounds.contains(frame), "\(id) at \(frame) outside \(bounds)")
            XCTAssertTrue(min(frame.width, frame.height) >= 44, "\(id) too small at \(frame)")
            XCTAssertFalse(frames.contains { !$0.intersection(frame).isEmpty }, "\(id) overlaps another control")
            frames.append(frame)
        }
        XCTAssertFalse(app.buttons["demonstration.steps"].exists)
        XCTAssertFalse(app.buttons["demonstration.full"].exists)
    }

    private func switchMode(toFullMovement full: Bool, in app: XCUIApplication) {
        app.buttons["demonstration.speed"].tap()
        let current = app.buttons[full ? "demonstration.steps" : "demonstration.full"]
        let target = app.buttons[full ? "demonstration.full" : "demonstration.steps"]
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        XCTAssertTrue(current.isSelected)
        XCTAssertFalse(target.isSelected)
        target.tap()
        XCTAssertFalse(target.exists)
        XCTAssertEqual(app.buttons["instruction.step.1"].exists, !full)
    }

    private func capture(_ name: String, in app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
