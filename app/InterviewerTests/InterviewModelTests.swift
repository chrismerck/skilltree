import XCTest
@testable import Interviewer

@MainActor
final class InterviewModelTests: XCTestCase {
    func testHandleFunctionCallMutatesArtifactAndReturnsOutput() throws {
        let model = InterviewModel()
        model.tree = try SkillTree(data: MiniTree.data)

        let output = model.handleFunctionCallForTesting(
            name: "set_interest",
            argumentsJSON: #"{"slug":"cs.algorithms","tier":1,"note":"loves DP"}"#)

        let obj = try JSONSerialization.jsonObject(with: Data(output.utf8)) as! [String: Any]
        XCTAssertEqual(obj["ok"] as? Bool, true)
        XCTAssertEqual(model.artifact.interests.first?.slug, "cs.algorithms")
    }

    func testTranscriptAppendsTurns() {
        let model = InterviewModel()
        model.appendUserTranscriptForTesting("hello")
        model.appendAssistantTranscriptForTesting("hi there")
        XCTAssertEqual(model.transcript.count, 2)
        XCTAssertEqual(model.transcript[0].role, .user)
        XCTAssertEqual(model.transcript[1].role, .assistant)
    }

    func testTranscriptTextLabelsAndOrdersTurns() {
        let model = InterviewModel()
        model.appendUserTranscriptForTesting("hello")
        model.appendAssistantTranscriptForTesting("hi there")
        let text = model.transcriptText()
        XCTAssertTrue(text.contains("Interviewee: hello"), text)
        XCTAssertTrue(text.contains("Interviewer: hi there"), text)
        // ordering preserved
        XCTAssertLessThan(text.range(of: "Interviewee: hello")!.lowerBound,
                          text.range(of: "Interviewer: hi there")!.lowerBound)
    }
}
