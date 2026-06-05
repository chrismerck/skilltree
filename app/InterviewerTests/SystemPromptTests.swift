import XCTest
@testable import Interviewer

final class SystemPromptTests: XCTestCase {
    func testPromptContainsSectionsMapAndPacingContract() {
        let prompt = SystemPrompt.build(map: "# Computer Science (cs)\n  - cs.algorithms — Algorithms")
        for section in ["Role", "Personality", "Context", "Objectives", "Tools", "Pacing"] {
            XCTAssertTrue(prompt.contains(section), "missing section: \(section)")
        }
        XCTAssertTrue(prompt.contains("cs.algorithms — Algorithms")) // map injected
        XCTAssertTrue(prompt.contains("unintelligible"))             // noisy-audio fallback wording
        XCTAssertTrue(prompt.contains("[TIME UPDATE]"))              // pacing-reminder contract
        XCTAssertTrue(prompt.contains("specific"))                   // demands concrete examples (depth)
        XCTAssertTrue(prompt.contains("Do not move on after a single answer")) // anti-shallow
        XCTAssertTrue(prompt.contains("wide net"))                  // breadth across domains
        XCTAssertTrue(prompt.contains("breadth-first"))             // survey before deep drilling
        XCTAssertTrue(prompt.contains("Explore a domain before"))  // explore before you assess it
    }

    func testToolSchemasCoverAllFourTools() {
        let names = SystemPrompt.toolSchemas.compactMap { ($0["name"] as? String) }.sorted()
        XCTAssertEqual(names, ["get_subdomain", "set_background", "set_competency", "set_interest"])
    }
}
