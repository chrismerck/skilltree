import XCTest
@testable import Interviewer

final class SkillTreeTests: XCTestCase {
    private func tree() throws -> SkillTree { try SkillTree(data: MiniTree.data) }

    func testValidSlugsIncludeEveryLevel() throws {
        let t = try tree()
        XCTAssertTrue(t.validSlugs.contains("cs"))                    // domain
        XCTAssertTrue(t.validSlugs.contains("cs.algorithms"))         // subdomain
        XCTAssertTrue(t.validSlugs.contains("cs.algorithms.dp"))      // leaf
        XCTAssertFalse(t.validSlugs.contains("cs.nonsense"))
        XCTAssertEqual(t.validSlugs.count, 2 + 3 + 4) // 2 domains + 3 subs + 4 leaves
    }

    func testSubdomainLeavesReturnsLeavesForSubdomainOnly() throws {
        let t = try tree()
        let leaves = try XCTUnwrap(t.subdomainLeaves("cs.algorithms"))
        XCTAssertEqual(leaves.map(\.id), ["cs.algorithms.dp", "cs.algorithms.greedy"])
        XCTAssertNil(t.subdomainLeaves("cs"))                 // domain, not a subdomain
        XCTAssertNil(t.subdomainLeaves("cs.algorithms.dp"))  // leaf, not a subdomain
        XCTAssertNil(t.subdomainLeaves("nope"))
    }

    func testPromptMapListsDomainsAndSubdomains() throws {
        let map = try tree().promptMap()
        XCTAssertTrue(map.contains("# Computer Science (cs)"))
        XCTAssertTrue(map.contains("cs.algorithms — Algorithms"))
        XCTAssertTrue(map.contains("math.analysis — Analysis"))
        XCTAssertFalse(map.contains("cs.algorithms.dp")) // leaves are NOT in the map
    }

    func testLoadBundledSucceedsAndIsLarge() throws {
        let t = try SkillTree.loadBundled()           // reads the app's bundled skilltree.json
        XCTAssertTrue(t.validSlugs.count > 1500)
    }
}
