import Foundation
import AVFoundation

/// Captures microphone audio as 24 kHz mono PCM16 (base64 chunks via onAudioChunk) and plays
/// back 24 kHz mono PCM16 audio deltas. All Apple frameworks; no third-party code.
final class AudioEngine {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let targetFormat = AVAudioFormat(commonFormat: .pcmFormatInt16,
                                             sampleRate: 24_000, channels: 1, interleaved: true)!
    private var converter: AVAudioConverter?

    /// Called on a background thread with base64-encoded 24 kHz mono PCM16 mic frames.
    var onAudioChunk: ((String) -> Void)?
    /// Called when local playback starts/stops (for barge-in coordination + UI).
    var onPlaybackActiveChanged: ((Bool) -> Void)?

    private(set) var isRunning = false

    func start() throws {
        guard !isRunning else { return }
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        converter = AVAudioConverter(from: inputFormat, to: targetFormat)

        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: targetFormat)

        input.installTap(onBus: 0, bufferSize: 2_048, format: inputFormat) { [weak self] buffer, _ in
            self?.handleMicBuffer(buffer)
        }

        engine.prepare()
        try engine.start()
        player.play()
        isRunning = true
    }

    func stop() {
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        player.stop()
        engine.stop()
        isRunning = false
    }

    /// Drop any queued playback (used on barge-in when the user starts speaking).
    func interruptPlayback() {
        player.stop()
        player.play()
        onPlaybackActiveChanged?(false)
    }

    func enqueuePlayback(pcm16: Data) {
        guard let buffer = Self.buffer(from: pcm16, format: targetFormat) else { return }
        onPlaybackActiveChanged?(true)
        player.scheduleBuffer(buffer) { [weak self] in
            // Approximate end-of-playback signal; fine for UI/barge-in purposes.
            self?.onPlaybackActiveChanged?(false)
        }
    }

    // MARK: - Mic conversion

    private func handleMicBuffer(_ buffer: AVAudioPCMBuffer) {
        guard let converter else { return }
        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 1
        guard let out = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { return }

        var fed = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if fed { status.pointee = .noDataNow; return nil }
            fed = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, out.frameLength > 0,
              let channel = out.int16ChannelData else { return }

        let byteCount = Int(out.frameLength) * MemoryLayout<Int16>.size
        let data = Data(bytes: channel[0], count: byteCount)
        onAudioChunk?(data.base64EncodedString())
    }

    private static func buffer(from pcm16: Data, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let frameCount = AVAudioFrameCount(pcm16.count / MemoryLayout<Int16>.size)
        guard frameCount > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.int16ChannelData else { return nil }
        buffer.frameLength = frameCount
        pcm16.withUnsafeBytes { raw in
            channel[0].update(from: raw.bindMemory(to: Int16.self).baseAddress!, count: Int(frameCount))
        }
        return buffer
    }
}
