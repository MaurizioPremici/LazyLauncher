import XCTest

final class ProfileManagementUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testCreatesProfile() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing",
            "--reset-configuration",
            "-ApplePersistenceIgnoreState",
            "YES"
        ]
        app.launch()

        let addProfile = app.buttons["Add Profile"]
        XCTAssertTrue(addProfile.waitForExistence(timeout: 5))
        addProfile.click()
        let field = app.textFields["Profile Name"]
        XCTAssertTrue(field.waitForExistence(timeout: 2))
        field.typeText("Development")
        app.buttons["Create Profile"].click()

        XCTAssertTrue(app.popUpButtons["Active Profile"].waitForExistence(timeout: 2))
    }
}
