import XCTest
@testable import MilixCore

final class SmokeTests: XCTestCase {
    func testConstants() {
        XCTAssertEqual(Constants.applicationID, "io.github.milix.Milix")
        XCTAssertEqual(Constants.applicationName, "Milix")
    }
}
