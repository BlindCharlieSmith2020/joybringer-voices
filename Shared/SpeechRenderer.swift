// JoyBringer Voices
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import AVFoundation
import Foundation
import JBVEngine

/// Turns text into 22,050 Hz mono Float32 samples for any JoyBringer voice.
/// The C engines are not thread-safe, so every call goes through one lock.
public final class SpeechRenderer {
    public static let shared = SpeechRenderer()
    public static let sampleRate: Double = 22050

    private let lock = NSLock()
    private var espeakReady = false

    private init() {}

    private func ensureEspeak() -> Bool {
        if espeakReady { return true }
        guard let parent = EngineResources.dataParentURL else { return false }
        espeakReady = parent.path.withCString { jbv_espeak_init($0) } == 0
        return espeakReady
    }

    /// Apply the voice's text trick (Spoonerbot, Backwards Spelled).
    public func transformText(_ text: String, for voice: JBVVoice, settings: JBVSettings = .shared) -> String {
        switch voice.trick {
        case .spoonerbot:
            guard settings.spoonerbotEnabled else { return text }
            return cString(text, jbv_spoonerise)
        case .backwardsSpelled:
            return cString(text, jbv_reverse_words)
        default:
            return text
        }
    }

    private func cString(_ text: String, _ fn: (UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?) -> String {
        let result: String? = text.withCString { p in
            guard let out = fn(p) else { return nil }
            defer { jbv_free(out) }
            return String(cString: out)
        }
        return result ?? text
    }

    /// Render one piece of text. rate and pitch are multipliers (1.0 = normal).
    public func render(_ text: String, voice: JBVVoice, rate: Double = 1.0, pitch: Double = 1.0,
                       settings: JBVSettings = .shared) -> [Float] {
        let spoken = transformText(text, for: voice, settings: settings)
        guard !spoken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        if voice.trick == .backwardsSound {
            switch settings.backwardsSoundMode {
            case .phrase:
                return synthesize(spoken, voice: voice, rate: rate, pitch: pitch).reversed()
            case .word:
                var out: [Float] = []
                let gap = [Float](repeating: 0, count: Int(Self.sampleRate * 0.07))
                for word in spoken.split(whereSeparator: { $0.isWhitespace }) {
                    let samples = Self.trimSilence(synthesize(String(word), voice: voice, rate: rate, pitch: pitch))
                    if samples.isEmpty { continue }
                    if !out.isEmpty { out += gap }
                    out += samples.reversed()
                }
                return out
            }
        }
        return synthesize(spoken, voice: voice, rate: rate, pitch: pitch)
    }

    /// Silence helper for SSML breaks.
    public static func silence(ms: Int) -> [Float] {
        [Float](repeating: 0, count: max(0, Int(sampleRate * Double(ms) / 1000)))
    }

    private func synthesize(_ text: String, voice: JBVVoice, rate: Double, pitch: Double) -> [Float] {
        lock.lock()
        defer { lock.unlock() }
        var audio = jbv_audio(samples: nil, count: 0, sample_rate: 0)
        let speed = max(0.25, min(4.0, rate * voice.rate))
        var status: Int32 = -1
        switch voice.engine {
        case .espeak(let name):
            guard ensureEspeak() else { return [] }
            let wpm = Int32(max(80, min(450, 175.0 * speed)))
            let p = Int32(max(0, min(100, Double(voice.pitch) + (pitch - 1.0) * 100)))
            status = name.withCString { n in
                text.withCString { t in
                    jbv_espeak_synth(n, t, wpm, p, Int32(voice.range), Int32(voice.wordGap), &audio)
                }
            }
        case .flite(let name):
            status = name.withCString { n in
                text.withCString { t in
                    jbv_flite_synth(n, t, Float(speed), Float(pitch), &audio)
                }
            }
        }
        defer { jbv_audio_free(&audio) }
        guard status == 0, let samples = audio.samples, audio.count > 0 else { return [] }
        var floats = [Float](repeating: 0, count: Int(audio.count))
        for i in 0..<Int(audio.count) { floats[i] = Float(samples[i]) / 32768.0 }
        let srcRate = Double(audio.sample_rate)
        return srcRate == Self.sampleRate ? floats : Self.resample(floats, from: srcRate, to: Self.sampleRate)
    }

    static func trimSilence(_ s: [Float], threshold: Float = 0.01) -> [Float] {
        guard let first = s.firstIndex(where: { abs($0) > threshold }),
              let last = s.lastIndex(where: { abs($0) > threshold }) else { return [] }
        let pad = 200
        return Array(s[max(0, first - pad)...min(s.count - 1, last + pad)])
    }

    static func resample(_ input: [Float], from src: Double, to dst: Double) -> [Float] {
        guard !input.isEmpty,
              let inFmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: src, channels: 1, interleaved: false),
              let outFmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: dst, channels: 1, interleaved: false),
              let conv = AVAudioConverter(from: inFmt, to: outFmt),
              let inBuf = AVAudioPCMBuffer(pcmFormat: inFmt, frameCapacity: AVAudioFrameCount(input.count))
        else { return input }
        inBuf.frameLength = AVAudioFrameCount(input.count)
        input.withUnsafeBufferPointer { p in
            inBuf.floatChannelData![0].update(from: p.baseAddress!, count: input.count)
        }
        let cap = AVAudioFrameCount(Double(input.count) * dst / src) + 1024
        guard let outBuf = AVAudioPCMBuffer(pcmFormat: outFmt, frameCapacity: cap) else { return input }
        var fed = false
        var err: NSError?
        let status = conv.convert(to: outBuf, error: &err) { _, outStatus in
            if fed {
                outStatus.pointee = .endOfStream
                return nil
            }
            fed = true
            outStatus.pointee = .haveData
            return inBuf
        }
        if status == .error { return input }
        return Array(UnsafeBufferPointer(start: outBuf.floatChannelData![0], count: Int(outBuf.frameLength)))
    }

    /// Split long text into sentence-sized chunks so speech can start quickly.
    public static func chunks(_ text: String, maxLength: Int = 220) -> [String] {
        var out: [String] = []
        var current = ""
        for ch in text {
            current.append(ch)
            let end = ".!?;\n".contains(ch)
            if (end && current.count > 40) || (current.count >= maxLength && ch == " ") {
                let t = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty { out.append(t) }
                current = ""
            }
        }
        let t = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { out.append(t) }
        return out
    }
}
