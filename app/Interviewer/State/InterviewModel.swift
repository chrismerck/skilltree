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
    private let defaults = UserDefaults.standard
    private var client: RealtimeClient?
    private let audio = AudioEngine()
    private var pacingTask: Task<Void, Never>?

    private static let voiceKey = "interview.voice"
    private static let durationKey = "interview.durationMinutes"
    /// How often the pacing reminder is injected into the live session.
    private let pacingIntervalSeconds: UInt64 = 90

    private var voice: String {
        get { defaults.string(forKey: Self.voiceKey) ?? "marin" }
        set { defaults.set(newValue, forKey: Self.voiceKey) }
    }
    /// Interview length in minutes; configurable in Settings, default 10. Persisted.
    var durationMinutes: Int {
        get { let v = defaults.integer(forKey: Self.durationKey); return v == 0 ? 10 : v }
        set { defaults.set(newValue, forKey: Self.durationKey) }
    }

    // MARK: API key

    var apiKey: String {
        get { keychain.read() ?? "" }
        set { newValue.isEmpty ? keychain.delete() : keychain.save(newValue) }
    }

    func setVoice(_ v: String) { voice = v }
    var currentVoice: String { voice }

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
        stopPacing()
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
                self?.stopPacing()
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
        startPacing()
    }

    // MARK: Pacing — periodically inject a [TIME UPDATE] note so the model runs a deep,
    // time-aware interview instead of wrapping up early. Never forces a response (no interrupt).

    private func startPacing() {
        let total = TimeInterval(durationMinutes * 60)
        let started = Date()
        let interval = pacingIntervalSeconds * 1_000_000_000
        pacingTask?.cancel()
        pacingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: interval)
                guard !Task.isCancelled, let self else { return }
                let elapsed = Date().timeIntervalSince(started)
                let note = PacingReminder.build(elapsed: elapsed, total: total, artifact: self.artifact)
                self.client?.send(OutgoingEvent.contextMessage(note))
                if elapsed >= total { return }   // final wrap-up reminder sent; stop.
            }
        }
    }

    private func stopPacing() {
        pacingTask?.cancel()
        pacingTask = nil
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

    /// The full conversation as plain text, for the Copy transcript button.
    func transcriptText() -> String {
        transcript
            .map { "\($0.role == .user ? "Interviewee" : "Interviewer"): \($0.text)" }
            .joined(separator: "\n\n")
    }

    // MARK: Test seams
    #if DEBUG
    func handleFunctionCallForTesting(name: String, argumentsJSON: String) -> String {
        handleFunctionCall(name: name, argumentsJSON: argumentsJSON)
    }
    func appendUserTranscriptForTesting(_ t: String) { transcript.append(TranscriptTurn(role: .user, text: t)) }
    func appendAssistantTranscriptForTesting(_ t: String) { transcript.append(TranscriptTurn(role: .assistant, text: t)) }
    #endif
}
