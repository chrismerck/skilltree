import XCTest
@testable import Interviewer

final class RealtimeEventsTests: XCTestCase {
    private func parse(_ json: String) -> ServerEvent {
        ServerEvent.parse(Data(json.utf8))
    }

    func testParsesFunctionCall() {
        let ev = parse(#"{"type":"response.function_call_arguments.done","call_id":"c1","name":"set_interest","arguments":"{\"slug\":\"ai\"}"}"#)
        guard case let .functionCall(callId, name, args) = ev else { return XCTFail("not a function call") }
        XCTAssertEqual(callId, "c1")
        XCTAssertEqual(name, "set_interest")
        XCTAssertEqual(args, #"{"slug":"ai"}"#)
    }

    func testParsesAudioDeltaAsDecodedBytes() {
        let raw = Data([0x01, 0x02, 0x03, 0x04])
        let b64 = raw.base64EncodedString()
        let ev = parse(#"{"type":"response.audio.delta","delta":"\#(b64)"}"#)
        guard case let .audioDelta(data) = ev else { return XCTFail("not audio") }
        XCTAssertEqual(data, raw)
    }

    func testParsesTranscripts() {
        if case let .assistantTranscriptDelta(t) = parse(#"{"type":"response.audio_transcript.delta","delta":"hel"}"#) {
            XCTAssertEqual(t, "hel")
        } else { XCTFail("assistant delta") }

        if case let .userTranscriptDone(t) = parse(#"{"type":"conversation.item.input_audio_transcription.completed","transcript":"hello there"}"#) {
            XCTAssertEqual(t, "hello there")
        } else { XCTFail("user done") }
    }

    func testParsesError() {
        if case let .error(msg) = parse(#"{"type":"error","error":{"message":"bad session"}}"#) {
            XCTAssertEqual(msg, "bad session")
        } else { XCTFail("error") }
    }

    func testSessionUpdateContainsInstructionsAndTools() throws {
        let data = OutgoingEvent.sessionUpdate(instructions: "PROMPT", voice: "marin",
                                               tools: SystemPrompt.toolSchemas)
        let obj = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        XCTAssertEqual(obj["type"] as? String, "session.update")
        let session = obj["session"] as! [String: Any]
        XCTAssertEqual(session["instructions"] as? String, "PROMPT")
        let tools = session["tools"] as! [[String: Any]]
        XCTAssertEqual(tools.count, 4)
    }

    func testAudioAppendAndFunctionOutputBuild() throws {
        let append = OutgoingEvent.audioAppend(base64: "AAAA")
        let a = try JSONSerialization.jsonObject(with: append) as! [String: Any]
        XCTAssertEqual(a["type"] as? String, "input_audio_buffer.append")
        XCTAssertEqual(a["audio"] as? String, "AAAA")

        let out = OutgoingEvent.functionOutput(callId: "c1", outputJSON: #"{"ok":true}"#)
        let o = try JSONSerialization.jsonObject(with: out) as! [String: Any]
        XCTAssertEqual(o["type"] as? String, "conversation.item.create")
        let item = o["item"] as! [String: Any]
        XCTAssertEqual(item["type"] as? String, "function_call_output")
        XCTAssertEqual(item["call_id"] as? String, "c1")
    }

    func testContextMessageBuildsSystemTextItem() throws {
        let data = OutgoingEvent.contextMessage("[TIME UPDATE] keep going")
        let o = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        XCTAssertEqual(o["type"] as? String, "conversation.item.create")
        let item = o["item"] as! [String: Any]
        XCTAssertEqual(item["type"] as? String, "message")
        XCTAssertEqual(item["role"] as? String, "system")
        let content = item["content"] as! [[String: Any]]
        XCTAssertEqual(content.count, 1)
        XCTAssertEqual(content[0]["type"] as? String, "input_text")
        XCTAssertEqual(content[0]["text"] as? String, "[TIME UPDATE] keep going")
    }
}
