import XCTest
@testable import Interviewer

final class PacingReminderTests: XCTestCase {

    // Helper: an artifact with chosen coverage.
    private func artifact(name: String = "",
                          assessmentSlugs: [String] = [],
                          interestTiers: [Int] = []) -> Artifact {
        var a = Artifact(createdAt: "t")
        if !name.isEmpty { a.setBackground(name: name, summary: "", degrees: []) }
        for slug in assessmentSlugs {
            a.setCompetency(slug: slug, level: .competent, evidence: "e", source: "interview")
        }
        for (i, tier) in interestTiers.enumerated() {
            a.setInterest(slug: "ai.x\(i)", tier: tier, note: "")
        }
        return a
    }

    func testEarlyEmptyInterviewKeepGoing() {
        let s = PacingReminder.build(elapsed: 30, total: 600, artifact: artifact())
        XCTAssertTrue(s.contains("[TIME UPDATE"))
        XCTAssertTrue(s.contains("0:30 elapsed of 10:00"), s)
        XCTAssertTrue(s.contains("9:30 left"), s)
        XCTAssertTrue(s.contains("background not yet captured"), s)
        XCTAssertTrue(s.contains("0 competencies recorded"), s)
        XCTAssertTrue(s.contains("no leaf-level skills assessed"), s)
        XCTAssertTrue(s.contains("tier-1 interest not yet set"), s)
        XCTAssertTrue(s.contains("tier-2 interest not yet set"), s)
        XCTAssertTrue(s.contains("0 domains touched"), s)
        XCTAssertTrue(s.contains("Broaden first"), s)        // few domains → push breadth
        XCTAssertTrue(s.contains("Do not wrap up yet"), s)
        XCTAssertFalse(s.contains("WRAP UP NOW"), s)
    }

    func testEnoughBreadthShiftsToDepth() {
        let a = artifact(name: "Ada",
                         assessmentSlugs: ["cs.x", "math.y", "ai.z", "phys.w"]) // 4 domains
        let s = PacingReminder.build(elapsed: 200, total: 600, artifact: a)
        XCTAssertTrue(s.contains("4 domains touched"), s)
        XCTAssertFalse(s.contains("Broaden first"), s)       // breadth satisfied
        XCTAssertTrue(s.contains("Do not wrap up yet"), s)
    }

    func testCoverageReflectsArtifactAndLeafDepth() {
        // cs.algorithms = subdomain (1 dot, not leaf); cs.algorithms.dp = leaf (2 dots).
        let a = artifact(name: "Ada",
                         assessmentSlugs: ["cs.algorithms", "cs.algorithms.dp"],
                         interestTiers: [1])
        let s = PacingReminder.build(elapsed: 120, total: 600, artifact: a)
        XCTAssertTrue(s.contains("background captured"), s)
        XCTAssertTrue(s.contains("2 competencies recorded"), s)
        XCTAssertTrue(s.contains("leaf-level skills assessed"), s)
        XCTAssertFalse(s.contains("no leaf-level skills assessed"), s)
        XCTAssertTrue(s.contains("tier-1 interest set"), s)
        XCTAssertTrue(s.contains("tier-2 interest not yet set"), s)
        XCTAssertTrue(s.contains("2 domains touched"), s)   // cs + ai
    }

    func testDomainBreadthCountsDistinctDomains() {
        let a = artifact(name: "Ada",
                         assessmentSlugs: ["cs.algorithms", "cs.complexity", "embedded.firmware"],
                         interestTiers: [1])   // interest in domain "ai"
        let s = PacingReminder.build(elapsed: 120, total: 600, artifact: a)
        XCTAssertTrue(s.contains("3 domains touched"), s)   // cs, embedded, ai
    }

    func testLeafDetectionRequiresTwoDots() {
        // Only a subdomain-level assessment → not leaf depth.
        let a = artifact(name: "Ada", assessmentSlugs: ["cs.algorithms"])
        let s = PacingReminder.build(elapsed: 120, total: 600, artifact: a)
        XCTAssertTrue(s.contains("no leaf-level skills assessed"), s)
    }

    func testWrapUpWhenUnderNinetySecondsLeft() {
        let a = artifact(name: "Ada", assessmentSlugs: ["x"], interestTiers: [1, 2])
        let s = PacingReminder.build(elapsed: 540, total: 600, artifact: a)
        XCTAssertTrue(s.contains("1:00 left"), s)
        XCTAssertTrue(s.contains("WRAP UP NOW"), s)
        XCTAssertFalse(s.contains("Do not wrap up yet"), s)
    }

    func testWrapUpAtTimeUpClampsRemainingToZero() {
        let s = PacingReminder.build(elapsed: 600, total: 600, artifact: artifact(name: "Ada"))
        XCTAssertTrue(s.contains("0:00 left"), s)
        XCTAssertTrue(s.contains("WRAP UP NOW"), s)
    }

    func testTimeFormattingPadsSeconds() {
        let s = PacingReminder.build(elapsed: 65, total: 600, artifact: artifact())
        XCTAssertTrue(s.contains("1:05 elapsed of 10:00"), s)   // 65s -> 1:05, zero-padded seconds
    }
}
