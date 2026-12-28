import XCTest

/// Walks through every screen and keeps a screenshot of each, so the current
/// interface can be seen without an iPhone (see docs/ui/README.md).
/// It only looks: nothing here checks money rules, those live in Core/.
final class ScreenshotTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = true
        // The light in the pictures follows the clock, so it is set here.
        // -offline: the simulator has no iCloud, so the friends are made up (App/SampleData.swift).
        // The light stays last: testEveryLight replaces it.
        app.launchArguments += ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL", "-offline", "-light", "evening"]
    }

    /// A fresh install, with nothing in it yet.
    func testEveryScreen() {
        app.launch()

        // First launch: choosing goals.
        let start = app.buttons["התחלה"]
        XCTAssertTrue(start.waitForExistence(timeout: 20), "The setup screen did not appear")
        sleep(2)
        shot("01-setup")
        app.swipeUp()
        sleep(1)
        shot("09-setup-scrolled")
        start.tap()

        sleep(3)
        shot("02-week")
        app.swipeUp()
        sleep(1)
        shot("03-week-scrolled")

        tab("הוצאות")
        shot("04-expenses")

        tab("חברים")
        shot("37-friends-empty")
        tab("הוצאות")

        openSettings()
        shot("05-settings")
        app.swipeUp()
        sleep(1)
        shot("06-settings-scrolled")
        let guide = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "חיבור ל-Apple Pay")).firstMatch
        if guide.waitForExistence(timeout: 5) {
            guide.tap()
            sleep(2)
            shot("10-apple-pay")
            app.navigationBars.buttons.firstMatch.tap()
            sleep(1)
        }
        closeSettings()

        // New workout: the system photo picker opens over the window right away.
        tab("השבוע")
        let add = app.buttons["אימון חדש"]
        if add.waitForExistence(timeout: 5) {
            add.tap()
            sleep(3)
            shot("07-new-workout-picker")
            let photos = XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow")
            for label in ["Cancel", "ביטול"] {
                let cancel = app.buttons[label].exists ? app.buttons[label] : photos.buttons[label]
                if cancel.exists { cancel.tap(); break }
            }
            sleep(2)
            shot("08-new-workout")
        }
    }

    /// The same screens with made-up workouts and payments in them (App/SampleData.swift).
    func testScreensWithData() {
        app.launchArguments.append("-sampleData")
        app.launch()
        waitForWeek()
        shot("11-week-data")
        // Halfway, where the cards are over the bright part of the picture.
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -240)), withVelocity: .slow, thenHoldForDuration: 0.3)
        sleep(1)
        shot("12-week-data-halfway")
        app.swipeUp()
        sleep(1)
        shot("13-week-data-scrolled")
        chart("monthsChart", "31-chart-months")
        app.swipeDown()
        app.swipeDown()
        sleep(1)
        chart("weeksChart", "30-chart-weeks")

        openSettings()
        shot("14-settings-data")
        app.swipeUp()
        sleep(1)
        shot("32-settings-alerts")
        app.swipeDown()
        sleep(1)
        budget()
        closeSettings()

        // The friends' tab, before the payments: one of them mentions friends too.
        let friends = app.buttons["חברים"]
        if friends.waitForExistence(timeout: 5) {
            friends.tap()
            sleep(3)
            shot("35-friends")
            app.swipeUp()
            sleep(1)
            shot("36-friends-scrolled")
            app.buttons["השבוע"].tap()
            sleep(2)
        }

        tab("הוצאות")
        shot("15-expenses-data")
        app.swipeUp()
        sleep(1)
        shot("16-expenses-data-scrolled")
        let add = app.buttons["הוספת הוצאה"]
        if add.waitForExistence(timeout: 5) {
            add.tap()
            sleep(2)
            shot("33-add-expense")
            app.buttons["ביטול"].tap()
            sleep(2)
        }
        let typed = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "פיצה עם חברים")).firstMatch
        if typed.waitForExistence(timeout: 5) {
            typed.tap()
            sleep(2)
            shot("34-edit-expense")
            app.buttons["ביטול"].tap()
            sleep(2)
        }
        // Last, because the keyboard stays open over the bar: the payment that
        // arrived without an amount opens a field for it.
        let missing = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "המאפייה")).firstMatch
        if missing.waitForExistence(timeout: 5) {
            missing.tap()
            sleep(2)
            shot("17-expenses-data-amount")
        }
    }

    /// The week in the light of the other parts of the day.
    func testEveryLight() {
        let arguments = app.launchArguments.dropLast()
        for (name, light) in [("22-week-morning", "morning"), ("23-week-noon", "noon"), ("24-week-night", "night")] {
            app.launchArguments = arguments + [light, "-sampleData"]
            app.launch()
            waitForWeek()
            shot(name)
        }
    }

    /// A run that was read from a screenshot, and the week after it was added.
    func testAddingWorkout() {
        app.launchArguments += ["-sampleData", "-sampleWorkout"]
        app.launch()
        waitForWeek()
        openNewWorkout()
        let add = app.buttons["הוספת האימון"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), "The run was not shown")
        sleep(2)
        shot("25-new-workout-read")
        add.tap()
        sleep(3)
        shot("26-week-goals-met")
    }

    /// A run of last week, which does not count.
    func testRejectedWorkout() {
        app.launchArguments += ["-sampleData", "-sampleOldWorkout"]
        app.launch()
        waitForWeek()
        openNewWorkout()
        sleep(3)
        shot("29-new-workout-rejected")
    }

    /// The week with the text of the largest size that is not an accessibility size, and of one that is.
    func testLargeText() {
        let arguments = app.launchArguments + ["-sampleData", "-UIPreferredContentSizeCategoryName"]
        for (name, size) in [("27-week-large-text", "XXXL"), ("28-week-larger-text", "AccessibilityL")] {
            app.launchArguments = arguments + ["UICTContentSizeCategory\(size)"]
            app.launch()
            waitForWeek()
            shot(name)
        }
    }

    /// From the settings to the budget screen, dividing the budget in another way, and back.
    private func budget() {
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "שינוי התקציב")).firstMatch
        guard card.waitForExistence(timeout: 5) else { return XCTFail("The budget is missing from the settings") }
        card.tap()
        sleep(2)
        shot("18-budget")
        app.swipeUp()
        sleep(1)
        shot("19-budget-suggestions")
        for label in ["ריצה", "סכום אחר"] {
            let button = app.buttons[label]
            guard button.waitForExistence(timeout: 5) else { return XCTFail("\(label) is missing from the budget screen") }
            button.tap()
            sleep(1)
            // The screen is longer now, and its end is behind the bar.
            app.swipeUp()
            sleep(1)
        }
        shot("20-budget-own-amounts")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
        shot("21-settings-new-budget")
    }

    /// The + of the bar. A system alert that comes up at the same moment can
    /// take the first tap, so it is tapped again if the window did not open.
    private func openNewWorkout() {
        let add = app.buttons["אימון חדש"]
        add.tap()
        if !app.buttons["סגירה"].waitForExistence(timeout: 4) { add.tap() }
    }

    /// The settings open over the screens from the ⋯ at their top.
    private func openSettings() {
        let button = app.buttons["הגדרות"]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "The settings button is missing")
        button.tap()
        sleep(2)
    }

    private func closeSettings() {
        let button = app.buttons["סגירה"]
        if button.waitForExistence(timeout: 5) { button.tap() }
        sleep(2)
    }

    /// A card on the week screen that opens charts, and back.
    private func chart(_ identifier: String, _ name: String) {
        let card = app.buttons[identifier].firstMatch
        guard card.waitForExistence(timeout: 5) else { return XCTFail("\(identifier) is missing from the week screen") }
        card.tap()
        sleep(3)
        shot(name)
        app.swipeUp()
        sleep(1)
        shot(name + "-scrolled")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(2)
    }

    private func waitForWeek() {
        XCTAssertTrue(app.buttons["אימון חדש"].waitForExistence(timeout: 20), "The week screen did not appear")
        // The amounts count up and the goals move into place.
        sleep(3)
    }

    private func tab(_ title: String) {
        let button = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        if button.waitForExistence(timeout: 5) { button.tap() }
        sleep(2)
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
