import Foundation

/// WebSocket client for the OpenAI realtime API. Sends OutgoingEvent payloads and emits parsed
/// ServerEvents. Native apps authenticate with the key directly — no ephemeral token needed.
final class RealtimeClient: NSObject {
    static let model = "gpt-realtime-2"

    private var task: URLSessionWebSocketTask?
    private lazy var session = URLSession(configuration: .default,
                                          delegate: self, delegateQueue: nil)
    private let apiKey: String

    var onEvent: ((ServerEvent) -> Void)?
    var onConnected: (() -> Void)?
    var onDisconnected: ((Error?) -> Void)?

    init(apiKey: String) { self.apiKey = apiKey }

    func connect() {
        var req = URLRequest(url: URL(string:
            "wss://api.openai.com/v1/realtime?model=\(Self.model)")!)
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        // If the server rejects the connection citing a beta header, uncomment:
        // req.setValue("realtime=v1", forHTTPHeaderField: "OpenAI-Beta")
        let task = session.webSocketTask(with: req)
        self.task = task
        task.resume()
        receiveLoop()
    }

    func disconnect() {
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
    }

    func send(_ data: Data) {
        guard let text = String(data: data, encoding: .utf8) else { return }
        task?.send(.string(text)) { error in
            if let error { print("realtime send error: \(error)") }
        }
    }

    private func receiveLoop() {
        task?.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure(let error):
                self.onDisconnected?(error)
                return
            case .success(let message):
                switch message {
                case .string(let text):
                    self.onEvent?(ServerEvent.parse(Data(text.utf8)))
                case .data(let data):
                    self.onEvent?(ServerEvent.parse(data))
                @unknown default:
                    break
                }
                self.receiveLoop()
            }
        }
    }
}

extension RealtimeClient: URLSessionWebSocketDelegate {
    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask,
                    didOpenWithProtocol proto: String?) {
        onConnected?()
    }
    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask,
                    didCloseWith code: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        onDisconnected?(nil)
    }
}
