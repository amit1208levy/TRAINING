import XCTest

final class UICheck: XCTestCase {
    private let app = XCUIApplication()
    private var step = 0

    private func shot(_ name: String) {
        step += 1
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "\(step)-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func choose(_ index: Int) {
        let photos = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info' OR label BEGINSWITH 'Screenshot' OR label BEGINSWITH 'Photo'"))
        if !photos.element(boundBy: index).waitForExistence(timeout: 40) { print("PICKER TREE\n" + app.debugDescription) }
        sleep(1)
        shot("picker")
        print("PHOTOS", (0..<min(photos.count, 12)).map { photos.element(boundBy: $0).label })
        photos.element(boundBy: index).tap()
    }

    func testAddWorkouts() {
        continueAfterFailure = true
        app.launch()
        XCTAssertTrue(app.buttons["אימון חדש"].waitForExistence(timeout: 30))
        shot("home")
        for index in [0, 1] {
            app.buttons["אימון חדש"].tap()
            choose(index)
            XCTAssertTrue(app.buttons["הוספת האימון"].waitForExistence(timeout: 40))
            sleep(1)
            shot("review")
            print("REVIEW", app.staticTexts.allElementsBoundByIndex.map(\.label))
            app.buttons["הוספת האימון"].tap()
            XCTAssertTrue(app.buttons["אימון חדש"].waitForExistence(timeout: 10))
            sleep(1)
            shot("home")
            print("HOME", app.staticTexts.allElementsBoundByIndex.map(\.label))
        }
        app.buttons["אימון חדש"].tap()
        choose(0)
        XCTAssertTrue(app.staticTexts["האימון הזה כבר נספר."].waitForExistence(timeout: 40))
        sleep(1)
        shot("again")
    }
}
