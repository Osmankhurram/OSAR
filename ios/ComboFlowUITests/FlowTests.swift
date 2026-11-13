import XCTest

final class FlowTests: XCTestCase {
    func testGuestCanSelectTechniqueAndReviewSafety() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["home.train"].waitForExistence(timeout: 10))
        app.buttons["home.train"].tap()
        XCTAssertTrue(app.buttons["technique.jab"].waitForExistence(timeout: 5))
        app.buttons["technique.jab"].tap()
        let ready = app.buttons["training.ready"]
        for _ in 0..<3 where !ready.isHittable { app.swipeUp() }
        XCTAssertTrue(ready.exists)
        XCTAssertFalse(ready.isEnabled, "Recording must require the clear-space acknowledgement")
        let consent = app.switches.matching(NSPredicate(format: "label CONTAINS 'clear space'")).firstMatch
        XCTAssertTrue(consent.exists)
        consent.tap()
        XCTAssertTrue(ready.isEnabled)
    }

    func testPaywallDisclosesRecurringWeeklyPlan() {
        let app = XCUIApplication()
        app.launchArguments = ["--screen-paywall"]
        app.launch()
        XCTAssertTrue(app.staticTexts["1 week cap"].waitForExistence(timeout: 10))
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
}
