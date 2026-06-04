import XCTest
@testable import Interviewer

final class ToolDispatcherTests: XCTestCase {
    private func tree() throws -> SkillTree { try SkillTree(data: MiniTree.data) }

    private func parse(_ s: String) -> [String: Any] {
        try! JSONSerialization.jsonObject(with: s.data(using: .utf8)!) as! [String: Any]
    }

    func testGetSubdomainReturnsLeaves() throws {
        var a = Artifact(createdAt: "t")
        let out = ToolDispatcher.dispatch(
            name: "get_subdomain",
            argumentsJSON: #"{"slug":"cs.algorithms"}"#,
            tree: try tree(), artifact: &a)
        let obj = parse(out)
        XCTAssertEqual(obj["ok"] as? Bool, true)
        let leaves = obj["leaves"] as! [[String: Any]]
        XCTAssertEqual(leaves.count, 2)
        XCTAssertEqual(leaves[0]["id"] as? String, "cs.algorithms.dp")
    }

    func testGetSubdomainRejectsNonSubdomain() throws {
        var a = Artifact(createdAt: "t")
        let out = ToolDispatcher.dispatch(
            name: "get_subdomain", argumentsJSON: #"{"slug":"cs"}"#,
            tree: try tree(), artifact: &a)
        XCTAssertEqual(parse(out)["ok"] as? Bool, false)
    }

    func testSetCompetencyValidatesSlugAndMutatesArtifact() throws {
        var a = Artifact(createdAt: "t")
        let ok = ToolDispatcher.dispatch(
            name: "set_competency",
            argumentsJSON: #"{"slug":"cs.algorithms.dp","level":"competent","evidence":"explained it"}"#,
            tree: try tree(), artifact: &a)
        XCTAssertEqual(parse(ok)["ok"] as? Bool, true)
        XCTAssertEqual(a.assessments.count, 1)
        XCTAssertEqual(a.assessments[0].source, "interview")

        let bad = ToolDispatcher.dispatch(
            name: "set_competency",
            argumentsJSON: #"{"slug":"cs.bogus","level":"competent","evidence":"x"}"#,
            tree: try tree(), artifact: &a)
        XCTAssertEqual(parse(bad)["ok"] as? Bool, false)
        XCTAssertEqual(a.assessments.count, 1) // unchanged
    }

    func testSetCompetencyRejectsBadLevel() throws {
        var a = Artifact(createdAt: "t")
        let out = ToolDispatcher.dispatch(
            name: "set_competency",
            argumentsJSON: #"{"slug":"cs","level":"wizard","evidence":"x"}"#,
            tree: try tree(), artifact: &a)
        XCTAssertEqual(parse(out)["ok"] as? Bool, false)
    }

    func testSetInterestValidatesTier() throws {
        var a = Artifact(createdAt: "t")
        let good = ToolDispatcher.dispatch(
            name: "set_interest", argumentsJSON: #"{"slug":"math","tier":1,"note":"fun"}"#,
            tree: try tree(), artifact: &a)
        XCTAssertEqual(parse(good)["ok"] as? Bool, true)
        XCTAssertEqual(a.interests[0].tier, 1)

        let bad = ToolDispatcher.dispatch(
            name: "set_interest", argumentsJSON: #"{"slug":"math","tier":7,"note":"x"}"#,
            tree: try tree(), artifact: &a)
        XCTAssertEqual(parse(bad)["ok"] as? Bool, false)
    }

    func testSetBackground() throws {
        var a = Artifact(createdAt: "t")
        let out = ToolDispatcher.dispatch(
            name: "set_background",
            argumentsJSON: #"{"name":"Ada","summary":"EE","degrees":["BS EE"]}"#,
            tree: try tree(), artifact: &a)
        XCTAssertEqual(parse(out)["ok"] as? Bool, true)
        XCTAssertEqual(a.interviewee.name, "Ada")
    }

    func testUnknownToolReturnsError() throws {
        var a = Artifact(createdAt: "t")
        let out = ToolDispatcher.dispatch(
            name: "frobnicate", argumentsJSON: "{}", tree: try tree(), artifact: &a)
        XCTAssertEqual(parse(out)["ok"] as? Bool, false)
    }
}
