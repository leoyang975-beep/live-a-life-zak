import XCTest

final class LiveALifeUITests: XCTestCase {
    func testHomeShowsDeclarationAndBeginButton() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.staticTexts["I was here.\nI lived."].waitForExistence(timeout: 5)
            || app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'I was here'")).firstMatch.exists)
        XCTAssertTrue(app.buttons["Begin a new page"].exists)
    }
}
