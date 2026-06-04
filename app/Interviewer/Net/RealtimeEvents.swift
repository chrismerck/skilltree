import Foundation

/// Decoded subset of realtime server events we act on. Anything else maps to .other.
enum ServerEvent {
    case sessionCreated
    case userTranscriptDelta(String)
    case userTranscriptDone(String)
    case assistantTranscriptDelta(String)
    case assistantTranscriptDone(String)
    case audioDelta(Data)
    case functionCall(callId: String, name: String, argumentsJSON: String)
    case responseDone
    case error(String)
    case other(String)

    static func parse(_ data: Data) -> ServerEvent {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let type = obj["type"] as? String else { return .other("malformed") }

        switch type {
        case "session.created", "session.updated":
            return .sessionCreated
        case "conversation.item.input_audio_transcription.delta":
            return .userTranscriptDelta(obj["delta"] as? String ?? "")
        case "conversation.item.input_audio_transcription.completed":
            return .userTranscriptDone(obj["transcript"] as? String ?? "")
        case "response.audio_transcript.delta":
            return .assistantTranscriptDelta(obj["delta"] as? String ?? "")
        case "response.audio_transcript.done":
            return .assistantTranscriptDone(obj["transcript"] as? String ?? "")
        case "response.audio.delta":
            let b64 = obj["delta"] as? String ?? ""
            return .audioDelta(Data(base64Encoded: b64) ?? Data())
        case "response.function_call_arguments.done":
            return .functionCall(callId: obj["call_id"] as? String ?? "",
                                 name: obj["name"] as? String ?? "",
                                 argumentsJSON: obj["arguments"] as? String ?? "{}")
        case "response.done":
            return .responseDone
        case "error":
            let msg = (obj["error"] as? [String: Any])?["message"] as? String ?? "unknown error"
            return .error(msg)
        default:
            return .other(type)
        }
    }
}

/// Builders for the client→server events we send. Each returns ready-to-send JSON Data.
enum OutgoingEvent {
    static func sessionUpdate(instructions: String, voice: String,
                              tools: [[String: Any]]) -> Data {
        // NOTE: confirm field nesting against the current realtime docs at build time; if the
        // server returns an `error` event on connect, adjust this payload (e.g. audio nesting).
        let session: [String: Any] = [
            "type": "realtime",
            "instructions": instructions,
            "voice": voice,
            "input_audio_format": "pcm16",
            "output_audio_format": "pcm16",
            "turn_detection": ["type": "server_vad"],
            "input_audio_transcription": ["model": "gpt-4o-mini-transcribe"],
            "tools": tools,
            "tool_choice": "auto",
            "reasoning": ["effort": "low"]
        ]
        return encode(["type": "session.update", "session": session])
    }

    static func audioAppend(base64: String) -> Data {
        encode(["type": "input_audio_buffer.append", "audio": base64])
    }

    static func functionOutput(callId: String, outputJSON: String) -> Data {
        encode([
            "type": "conversation.item.create",
            "item": ["type": "function_call_output", "call_id": callId, "output": outputJSON]
        ])
    }

    static func responseCreate() -> Data {
        encode(["type": "response.create"])
    }

    private static func encode(_ dict: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: dict)) ?? Data()
    }
}
