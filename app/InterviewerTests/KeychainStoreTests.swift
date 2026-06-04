import XCTest
@testable import Interviewer

final class KeychainStoreTests: XCTestCase {
    func testRoundTrip() {
        let store = KeychainStore(account: "unit-test-account")
        store.delete()
        XCTAssertNil(store.read())
        store.save("sk-test-123")
        XCTAssertEqual(store.read(), "sk-test-123")
        store.save("sk-test-456")            // overwrite
        XCTAssertEqual(store.read(), "sk-test-456")
        store.delete()
        XCTAssertNil(store.read())
    }
}
