import Foundation
import AVFoundation

/// Captures microphone audio as 24 kHz mono PCM16 (base64 chunks via onAudioChunk) and plays
/// back 24 kHz mono PCM16 audio deltas. All Apple frameworks; no third-party code.
final class AudioEngine {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    // Capture: mic is converted to 24 kHz mono PCM16 (interleaved) for the realtime API.
    private let targetFormat = AVAudioFormat(commonFormat: .pcmFormatInt16,
                                             sampleRate: 24_000, channels: 1, interleaved: true)!
    // Playback: the engine graph runs in float32 — the mixer cannot accept an Int16 interleaved
    // connection format (connecting the player with one hangs graph reconfiguration), so playback
    // uses float32 and we convert incoming PCM16 deltas to float before scheduling.
    private let playbackFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                               sampleRate: 24_000, channels: 1, interleaved: false)!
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
        engine.connect(player, to: engine.mainMixerNode, format: playbackFormat)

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
        guard let buffer = Self.floatBuffer(fromPCM16: pcm16, format: playbackFormat) else { return }
        onPlaybackActiveChanged?(true)
        if !player.isPlaying { player.play() }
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

    /// Decode little-endian PCM16 bytes (as the realtime API sends them) into a float32 buffer
    /// the mixer can play.
    private static func floatBuffer(fromPCM16 pcm16: Data, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let sampleCount = pcm16.count / MemoryLayout<Int16>.size
        guard sampleCount > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format,
                                            frameCapacity: AVAudioFrameCount(sampleCount)),
              let channel = buffer.floatChannelData else { return nil }
        buffer.frameLength = AVAudioFrameCount(sampleCount)
        pcm16.withUnsafeBytes { raw in
            let src = raw.bindMemory(to: Int16.self)
            let dst = channel[0]
            for i in 0..<sampleCount {
                dst[i] = Float(Int16(littleEndian: src[i])) / 32768.0
            }
        }
        return buffer
    }
}
