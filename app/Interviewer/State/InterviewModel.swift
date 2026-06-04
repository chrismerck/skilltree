import Foundation
import SwiftUI

struct TranscriptTurn: Identifiable, Equatable {
    enum Role { case user, assistant }
    let id = UUID()
    let role: Role
    var text: String
}

enum ConnectionState: Equatable { case idle, connecting, live, error(String) }

@MainActor
final class InterviewModel: ObservableObject {
    @Published var transcript: [TranscriptTurn] = []
    @Published var connection: ConnectionState = .idle
    @Published var artifact = Artifact(createdAt: ISO8601DateFormatter().string(from: Date()))
    @Published var inputLevel: Float = 0

    var tree: SkillTree?
    private let keychain = KeychainStore()
    private var client: RealtimeClient?
    private let audio = AudioEngine()
    private var voice = "marin"

    // MARK: API key

    var apiKey: String {
        get { keychain.read() ?? "" }
        set { newValue.isEmpty ? keychain.delete() : keychain.save(newValue) }
    }

    func setVoice(_ v: String) { voice = v }

    // MARK: Lifecycle

    func start() {
        guard connection == .idle || isErrorState else { return }
        let key = keychain.read() ?? ""
        guard !key.isEmpty else { connection = .error("Paste your OpenAI API key in Settings."); return }
        do {
            if tree == nil { tree = try SkillTree.loadBundled() }
        } catch {
            connection = .error("Skill tree resource missing."); return
        }
        connection = .connecting

        let client = RealtimeClient(apiKey: key)
        self.client = client
        wire(client)
        client.connect()
    }

    func stop() {
        audio.stop()
        client?.disconnect()
        client = nil
        connection = .idle
    }

    private var isErrorState: Bool { if case .error = connection { return true }; return false }

    // MARK: Wiring

    private func wire(_ client: RealtimeClient) {
        client.onConnected = { [weak self] in
            Task { @MainActor in self?.onConnected() }
        }
        client.onDisconnected = { [weak self] error in
            Task { @MainActor in
                self?.connection = error == nil ? .idle : .error(error!.localizedDescription)
                self?.audio.stop()
            }
        }
        client.onEvent = { [weak self] event in
            Task { @MainActor in self?.handle(event) }
        }
        audio.onAudioChunk = { [weak self] b64 in
            self?.client?.send(OutgoingEvent.audioAppend(base64: b64))
        }
    }

    private func onConnected() {
        guard let tree else { return }
        let prompt = SystemPrompt.build(map: tree.promptMap())
        client?.send(OutgoingEvent.sessionUpdate(instructions: prompt, voice: voice,
                                                 tools: SystemPrompt.toolSchemas))
        do { try audio.start() } catch {
            connection = .error("Microphone unavailable: \(error.localizedDescription)"); return
        }
        connection = .live
    }

    // MARK: Event handling

    private func handle(_ event: ServerEvent) {
        switch event {
        case .userTranscriptDelta(let t): appendUser(t)
        case .userTranscriptDone(let t): if !t.isEmpty { replaceLastUser(t) }
        case .assistantTranscriptDelta(let t): appendAssistant(t)
        case .assistantTranscriptDone: break
        case .audioDelta(let pcm): audio.enqueuePlayback(pcm16: pcm)
        case .functionCall(let callId, let name, let args):
            let output = handleFunctionCall(name: name, argumentsJSON: args)
            client?.send(OutgoingEvent.functionOutput(callId: callId, outputJSON: output))
            client?.send(OutgoingEvent.responseCreate())
        case .error(let msg): connection = .error(msg)
        case .sessionCreated, .responseDone, .other: break
        }
    }

    private func handleFunctionCall(name: String, argumentsJSON: String) -> String {
        guard let tree else { return #"{"ok":false,"error":"tree not loaded"}"# }
        return ToolDispatcher.dispatch(name: name, argumentsJSON: argumentsJSON,
                                       tree: tree, artifact: &artifact)
    }

    // MARK: Transcript helpers (append into the current turn, or start a new one)

    private func appendUser(_ text: String) {
        if let last = transcript.last, last.role == .user {
            transcript[transcript.count - 1].text += text
        } else {
            transcript.append(TranscriptTurn(role: .user, text: text))
        }
    }
    private func replaceLastUser(_ text: String) {
        if let last = transcript.last, last.role == .user {
            transcript[transcript.count - 1].text = text
        } else {
            transcript.append(TranscriptTurn(role: .user, text: text))
        }
    }
    private func appendAssistant(_ text: String) {
        if let last = transcript.last, last.role == .assistant {
            transcript[transcript.count - 1].text += text
        } else {
            transcript.append(TranscriptTurn(role: .assistant, text: text))
        }
    }

    // MARK: Export

    func artifactJSON() -> String { (try? artifact.toJSON()) ?? "{}" }

    // MARK: Test seams
    #if DEBUG
    func handleFunctionCallForTesting(name: String, argumentsJSON: String) -> String {
        handleFunctionCall(name: name, argumentsJSON: argumentsJSON)
    }
    func appendUserTranscriptForTesting(_ t: String) { transcript.append(TranscriptTurn(role: .user, text: t)) }
    func appendAssistantTranscriptForTesting(_ t: String) { transcript.append(TranscriptTurn(role: .assistant, text: t)) }
    #endif
}
