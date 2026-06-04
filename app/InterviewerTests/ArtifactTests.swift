import XCTest
@testable import Interviewer

final class ArtifactTests: XCTestCase {
    func testSetCompetencyIsIdempotentBySlug() {
        var a = Artifact(createdAt: "2026-06-04T00:00:00Z")
        a.setCompetency(slug: "cs.algorithms", level: .competent, evidence: "first", source: "interview")
        a.setCompetency(slug: "cs.algorithms", level: .not_competent, evidence: "second", source: "interview")
        XCTAssertEqual(a.assessments.count, 1)
        XCTAssertEqual(a.assessments[0].level, .not_competent)
        XCTAssertEqual(a.assessments[0].evidence, "second")
    }

    func testSetInterestIsIdempotentBySlug() {
        var a = Artifact(createdAt: "t")
        a.setInterest(slug: "ai.deep-learning", tier: 1, note: "infra")
        a.setInterest(slug: "ai.deep-learning", tier: 2, note: "later")
        XCTAssertEqual(a.interests.count, 1)
        XCTAssertEqual(a.interests[0].tier, 2)
    }

    func testSetBackgroundOverwrites() {
        var a = Artifact(createdAt: "t")
        a.setBackground(name: "Ada", summary: "EE grad", degrees: ["BS EE"])
        XCTAssertEqual(a.interviewee.name, "Ada")
        XCTAssertEqual(a.interviewee.degrees, ["BS EE"])
    }

    func testToJSONRoundTrips() throws {
        var a = Artifact(createdAt: "2026-06-04T00:00:00Z")
        a.setBackground(name: "Ada", summary: "EE grad", degrees: ["BS EE"])
        a.setCompetency(slug: "phys", level: .presumed, evidence: "BS", source: "degree")
        a.setInterest(slug: "ai", tier: 1, note: "")
        let json = try a.toJSON()
        let back = try JSONDecoder().decode(Artifact.self, from: json.data(using: .utf8)!)
        XCTAssertEqual(back.interviewee.name, "Ada")
        XCTAssertEqual(back.assessments[0].level, .presumed)
        XCTAssertEqual(back.interests[0].slug, "ai")
        XCTAssertEqual(back.version, 1)
    }
}
