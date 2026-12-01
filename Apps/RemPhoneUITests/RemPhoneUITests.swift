import XCTest

/// The main actions of the iPhone app, on a new empty store for each test (`REM_STORE`, in
/// the app's own folder). The store has no CloudKit, so the tests do not touch iCloud data.
final class RemPhoneUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["REM_STORE"] = "~/tmp/uitest-\(UUID().uuidString).store"
        app.launch()
    }

    /// Adds an item. `shown` is the title in the row, when it is not the typed text.
    private func add(_ title: String, shown: String? = nil) {
        app.buttons["New Item"].tap()
        let field = app.textFields["Title"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText(title)
        app.navigationBars["New Item"].buttons["Add"].tap()
        XCTAssertTrue(row(shown ?? title).waitForExistence(timeout: 5))
    }

    private func row(_ title: String) -> XCUIElement {
        app.staticTexts[title].firstMatch
    }

    func testAddShowsTheItemInDelegate() {
        add("Buy milk")
        XCTAssertTrue(app.staticTexts["DELEGATE"].exists)
    }

    func testTagsInTheTitleBecomeTags() {
        add("Buy cereal #Groceries", shown: "Buy cereal")
        XCTAssertTrue(app.staticTexts["#groceries"].exists)
    }

    func testCompleteAndOpenAgain() {
        add("Buy milk")
        app.buttons["Complete Buy milk"].tap()
        XCTAssertTrue(app.buttons["Open Buy milk again"].waitForExistence(timeout: 5))
        app.buttons["Open Buy milk again"].tap()
        XCTAssertTrue(app.buttons["Complete Buy milk"].waitForExistence(timeout: 5))
    }

    func testSwipeToDelete() {
        add("Buy milk")
        row("Buy milk").swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["No Items"].waitForExistence(timeout: 5))
    }

    func testSwipeToMoveToAnotherQuadrant() {
        add("Buy milk")
        row("Buy milk").swipeLeft()
        app.buttons["Priority"].tap()
        app.buttons["Move to DO"].tap()
        XCTAssertTrue(app.staticTexts["DO"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["DELEGATE"].exists)
    }

    func testMenuChangesTheRank() {
        add("Buy milk")
        row("Buy milk").press(forDuration: 1)
        app.buttons["Rank"].tap()
        app.buttons["High"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'High'")).firstMatch
            .waitForExistence(timeout: 5))
    }

    func testDetailsChangeTheQuadrant() {
        add("Buy milk")
        row("Buy milk").tap()
        XCTAssertTrue(app.navigationBars["Details"].waitForExistence(timeout: 5))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Quadrant'")).firstMatch.tap()
        app.buttons["PLAN"].tap()
        app.navigationBars["Details"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["PLAN"].waitForExistence(timeout: 5))
    }

    func testSortNewestFirst() {
        add("First")
        add("Second")
        app.buttons["More"].tap()
        app.buttons["Sort By"].tap()
        app.buttons["Newest First"].tap()
        XCTAssertLessThan(row("Second").frame.minY, row("First").frame.minY)
        // One section for an age order: no quadrant header, but each row shows its quadrant.
        XCTAssertEqual(app.staticTexts.matching(identifier: "DELEGATE").count, 2)
    }
}
