import XCTest

/// Walks through every screen of a fresh install and keeps a screenshot of each,
/// so the current interface can be seen without an iPhone (see docs/ui/README.md).
/// It only looks: nothing here checks money rules, those live in Core/.
final class ScreenshotTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = true
        app.launchArguments += ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]
        app.launch()
    }

    func testEveryScreen() {
        // First launch: choosing goals.
        let start = app.buttons["התחלה"]
        XCTAssertTrue(start.waitForExistence(timeout: 20), "The setup screen did not appear")
        shot("01-setup")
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
