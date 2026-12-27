import XCTest

/// Walks through every screen of a fresh install and keeps a screenshot of each,
/// so the current interface can be seen without an iPhone (see docs/ui/README.md).
/// It only looks: nothing here checks money rules, those live in Core/.
final class ScreenshotTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = true
        app.launchArguments += ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]
    }

    func testEveryScreen() {
        app.launch()

        // First launch: choosing goals.
        let start = app.buttons["התחלה"]
        XCTAssertTrue(start.waitForExistence(timeout: 20), "The setup screen did not appear")
        shot("01-setup")
        app.swipeUp()
        sleep(1)
        shot("09-setup-scrolled")
        start.tap()

        tab("השבוע")
        shot("02-week")
        app.swipeUp()
        shot("03-week-scrolled")

        tab("הוצאות")
        shot("04-expenses")

        tab("הגדרות")
        shot("05-settings")
        app.swipeUp()
        shot("06-settings-scrolled")

        // New workout: the system photo picker opens over the screen right away.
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

        let add = app.buttons["אימון חדש"]
        XCTAssertTrue(add.waitForExistence(timeout: 20), "The week screen did not appear")
        sleep(3)
        shot("11-week-data")
        app.swipeUp()
        sleep(1)
        shot("12-week-data-scrolled")
        app.swipeUp()
        sleep(1)
        shot("13-week-data-end")

        tab("הגדרות")
        sleep(1)
        shot("14-settings-data")
        budget()

        tab("הוצאות")
        sleep(2)
        shot("15-expenses-data")
        app.swipeUp()
        sleep(1)
        shot("16-expenses-data-scrolled")
        // Last, because the keyboard stays open over the bar: the payment that
        // arrived without an amount opens a field for it.
        let missing = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "המאפייה")).firstMatch
        if missing.waitForExistence(timeout: 5) {
            missing.tap()
            sleep(2)
            shot("17-expenses-data-amount")
        }
    }

    /// From the settings to the budget screen, dividing the budget in another way, and back.
    private func budget() {
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "לשבוע")).firstMatch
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

    private func tab(_ title: String) {
        let button = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        if button.waitForExistence(timeout: 5) { button.tap() }
        sleep(1)
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
