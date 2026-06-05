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
        case "response.audio_transcript.delta", "response.output_audio_transcript.delta":
            return .assistantTranscriptDelta(obj["delta"] as? String ?? "")
        case "response.audio_transcript.done", "response.output_audio_transcript.done":
            return .assistantTranscriptDone(obj["transcript"] as? String ?? "")
        case "response.audio.delta", "response.output_audio.delta":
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
        // GA realtime schema: audio config is nested under session.audio.{input,output};
        // voice lives under audio.output; formats are objects ({type,rate}), not "pcm16" strings;
        // modalities is `output_modalities`. (Beta's flat fields are rejected with
        // "Unknown parameter: 'session.voice'".)
        let session: [String: Any] = [
            "type": "realtime",
            "instructions": instructions,
            "output_modalities": ["audio"],
            "audio": [
                "input": [
                    "format": ["type": "audio/pcm", "rate": 24000],
                    "noise_reduction": ["type": "far_field"],
                    // threshold must be a binary-exact value (0.5/0.625/0.75/0.875): JSONSerialization
                    // renders e.g. 0.7 as 0.69999999999999996, which the API rejects (>16 decimals).
                    "turn_detection": [
                        "type": "server_vad",
                        "threshold": 0.75,
                        "prefix_padding_ms": 300,
                        "silence_duration_ms": 800
                    ],
                    "transcription": ["model": "gpt-4o-mini-transcribe"]
                ],
                "output": [
                    "format": ["type": "audio/pcm", "rate": 24000],
                    "voice": voice
                ]
            ],
            "tools": tools,
            "tool_choice": "auto"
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

    /// Injects an out-of-band note (e.g. a pacing reminder) as a system message into the
    /// conversation. Sent WITHOUT a following response.create, so it shapes the model's next
    /// turn but does not interrupt the user.
    static func contextMessage(_ text: String) -> Data {
        encode([
            "type": "conversation.item.create",
            "item": [
                "type": "message",
                "role": "system",
                "content": [["type": "input_text", "text": text]]
            ]
        ])
    }

    private static func encode(_ dict: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: dict)) ?? Data()
    }
}
