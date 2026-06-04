import XCTest
@testable import Interviewer

final class SystemPromptTests: XCTestCase {
    func testPromptContainsSkeletonSectionsAndMap() {
        let prompt = SystemPrompt.build(map: "# Computer Science (cs)\n  - cs.algorithms — Algorithms")
        for section in ["Role", "Personality", "Context", "Tools", "Conversation Flow"] {
            XCTAssertTrue(prompt.contains(section), "missing section: \(section)")
        }
        XCTAssertTrue(prompt.contains("cs.algorithms — Algorithms")) // map injected
        XCTAssertTrue(prompt.contains("unintelligible"))             // noisy-audio fallback wording
    }

    func testToolSchemasCoverAllFourTools() {
        let names = SystemPrompt.toolSchemas.compactMap { ($0["name"] as? String) }.sorted()
        XCTAssertEqual(names, ["get_subdomain", "set_background", "set_competency", "set_interest"])
    }
}
