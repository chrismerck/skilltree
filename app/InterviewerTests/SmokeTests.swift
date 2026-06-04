import XCTest
@testable import Interviewer

final class SmokeTests: XCTestCase {
    func testHostBundleLoads() {
        XCTAssertNotNil(Bundle.main.bundleIdentifier)
    }
}
