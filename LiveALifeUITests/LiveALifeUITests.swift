import XCTest

final class LiveALifeUITests: XCTestCase {
    func testHomeShowsDeclarationAndBeginButton() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.staticTexts["Live it.\nKeep it."].waitForExistence(timeout: 5)
            || app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Live it'")).firstMatch.exists)
        XCTAssertTrue(app.buttons["Begin a new page"].exists)
    }
}
