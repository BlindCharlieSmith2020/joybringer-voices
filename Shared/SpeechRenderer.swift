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

    /// Apply the voice's text trick (Spoonerbot, Backwards Spelled), followed
    /// by the optional deliberately literal letter-by-letter mode.
    public func transformText(_ text: String, for voice: JBVVoice, settings: JBVSettings = .shared) -> String {
        let transformed: String
        switch voice.trick {
        case .spoonerbot:
            transformed = settings.spoonerbotEnabled ? cString(text, jbv_spoonerise) : text
        case .backwardsSpelled:
            transformed = cString(text, jbv_reverse_words)
        default:
            transformed = text
        }
        return settings.spellEveryLetter ? LetterSpelling.expand(transformed) : transformed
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
        let maori = JBVSettings.shared.maoriPronunciation
        // Flite and RHVoice cannot take eSpeak phonemes, so Māori words are respelled.
        var respelled: String {
            guard maori else { return text }
            return cString(text, jbv_maori_respell)
        }
        switch voice.engine {
        case .espeak(let name):
            status = synthEspeak(name, text, voice: voice, speed: speed, pitch: pitch, audio: &audio)
        case .flite(let name):
            let fliteText = respelled
            status = name.withCString { n in
                fliteText.withCString { t in
                    jbv_flite_synth(n, t, Float(speed), Float(pitch), &audio)
                }
            }
        case .kokoro(let file, let phonemeVoice):
            status = synthKokoro(file, phonemeVoice, text, speed: speed, audio: &audio)
            if status != 0 {
                // Model missing or not enough memory: fall back so speech never goes silent.
                jbv_audio_free(&audio)
                audio = jbv_audio(samples: nil, count: 0, sample_rate: 0)
                let fallback = phonemeVoice.hasPrefix("en-GB") ? "en-GB-x-rp" : "en-US"
                status = synthEspeak(fallback, text, voice: voice, speed: speed, pitch: pitch, audio: &audio)
            }
        case .piper(let speaker, let phonemeVoice):
            status = synthPiper(speaker, phonemeVoice, text, speed: speed, maori: maori, audio: &audio)
            if status != 0 {
                jbv_audio_free(&audio)
                audio = jbv_audio(samples: nil, count: 0, sample_rate: 0)
                status = synthEspeak("en-NZ", text, voice: voice, speed: speed, pitch: pitch, audio: &audio)
            }
        case .neural(_, let fallbackSpeaker, let fallbackPhonemeVoice):
            // NeuralVoiceRuntime intentionally reports no bundled model in this phase. Keeping
            // the fallback here guarantees VoiceOver never becomes silent on unsupported devices.
            status = synthPiper(fallbackSpeaker, fallbackPhonemeVoice, text, speed: speed,
                                maori: maori, audio: &audio)
            if status != 0 {
                jbv_audio_free(&audio)
                audio = jbv_audio(samples: nil, count: 0, sample_rate: 0)
                status = synthEspeak("en-NZ", text, voice: voice, speed: speed, pitch: pitch, audio: &audio)
            }
        case .sam(let preset):
            status = synthSAM(preset, text, speed: speed, pitch: pitch, audio: &audio)
            if status != 0 {
                jbv_audio_free(&audio)
                audio = jbv_audio(samples: nil, count: 0, sample_rate: 0)
                status = synthEspeak("en-US", text, voice: voice, speed: speed, pitch: pitch, audio: &audio)
            }
        case .pico(let lang):
            status = synthPico(lang, respelled, speed: speed, pitch: pitch, audio: &audio)
            if status != 0 {
                jbv_audio_free(&audio)
                audio = jbv_audio(samples: nil, count: 0, sample_rate: 0)
                status = synthEspeak("en-GB", text, voice: voice, speed: speed, pitch: pitch, audio: &audio)
            }
        case .rhvoice(let name):
            status = synthRHVoice(name, respelled, speed: speed, pitch: pitch, audio: &audio)
            if status != 0 {
                jbv_audio_free(&audio)
                audio = jbv_audio(samples: nil, count: 0, sample_rate: 0)
                status = synthEspeak("en-US", text, voice: voice, speed: speed, pitch: pitch, audio: &audio)
            }
        }
        if status == 0, let samples = audio.samples, audio.count > 0, voice.crushHz > 0 || voice.crushBits > 0 {
            jbv_retro_crush(samples, audio.count, audio.sample_rate,
                            Int32(voice.crushHz), Int32(voice.crushBits), Int32(voice.crushGain))
        }
        defer { jbv_audio_free(&audio) }
        guard status == 0, let samples = audio.samples, audio.count > 0 else { return [] }
        var floats = [Float](repeating: 0, count: Int(audio.count))
        for i in 0..<Int(audio.count) { floats[i] = Float(samples[i]) / 32768.0 }
        let srcRate = Double(audio.sample_rate)
        return srcRate == Self.sampleRate ? floats : Self.resample(floats, from: srcRate, to: Self.sampleRate)
    }

    private func synthEspeak(_ name: String, _ text: String, voice: JBVVoice, speed: Double, pitch: Double,
                             audio: inout jbv_audio) -> Int32 {
        guard ensureEspeak() else { return -1 }
        let wpm = Int32(max(80, min(450, 175.0 * speed)))
        let p = Int32(max(0, min(100, Double(voice.pitch) + (pitch - 1.0) * 100)))
        return name.withCString { n in
            text.withCString { t in
                jbv_espeak_synth_mixed(n, t, wpm, p, Int32(voice.range), Int32(voice.wordGap),
                                       JBVSettings.shared.maoriPronunciation ? 1 : 0, &audio)
            }
        }
    }

    private var kokoroReady = false

    private func synthSAM(_ preset: String, _ text: String, speed: Double, pitch: Double,
                          audio: inout jbv_audio) -> Int32 {
        let values: (Int32, Int32, Int32, Int32)
        switch preset {
        case "elf": values = (64, 72, 110, 160)
        case "little_robot": values = (60, 92, 190, 190)
        case "stuffy_guy": values = (72, 82, 110, 105)
        case "little_old_lady": values = (32, 72, 145, 145)
        case "extra_terrestrial": values = (64, 100, 150, 200)
        default: values = (64, 72, 128, 128)
        }
        // SAM's original speed=72 is a C64-era timing value and sounds much
        // slower than JoyBringer's modern 1.0x rate. Use approximately 2/3 of
        // the historical frame-repeat count at 1.0x, then invert it because
        // larger SAM speed values are slower. This keeps 0.5x..2.5x useful.
        let samSpeed = Int32(max(1, min(255, (Double(values.1) * 0.67) / max(0.25, speed))))
        let samPitch = Int32(max(0, min(255, Double(values.0) / max(0.5, pitch))))
        return text.withCString { t in
            jbv_sam_synth(t, samPitch, samSpeed, values.2, values.3, 0, 50, &audio)
        }
    }

    private func synthKokoro(_ file: String, _ phonemeVoice: String, _ text: String, speed: Double,
                             audio: inout jbv_audio) -> Int32 {
        guard ensureEspeak(), let model = EngineResources.kokoroModelURL,
              let voices = EngineResources.kokoroVoicesURL else { return -1 }
        if !kokoroReady {
            let r = model.path.withCString { m in voices.path.withCString { v in jbv_kokoro_init(m, v) } }
            guard r == 0 else { return -1 }
            kokoroReady = true
        }
        let maoriFlag: Int32 = JBVSettings.shared.maoriPronunciation ? 1 : 0
        guard let ipa = phonemeVoice.withCString({ v in text.withCString { t in jbv_espeak_ipa_mixed(v, t, maoriFlag) } }) else { return -2 }
        defer { jbv_free(ipa) }
        return file.withCString { f in jbv_kokoro_synth(f, ipa, Float(speed), &audio) }
    }

    private var piperReady = false

    /// Kiwi voices: eSpeak NG phonemes (Māori words in mi rules) into the VITS model.
    private func synthPiper(_ speaker: Int, _ phonemeVoice: String, _ text: String, speed: Double, maori: Bool,
                            audio: inout jbv_audio) -> Int32 {
        guard ensureEspeak(), let model = EngineResources.piperModelURL else { return -1 }
        if !piperReady {
            guard model.path.withCString({ jbv_piper_init($0) }) == 0 else { return -1 }
            piperReady = true
        }
        guard let ipa = phonemeVoice.withCString({ v in text.withCString { t in jbv_espeak_ipa_mixed(v, t, maori ? 1 : 0) } }) else { return -2 }
        defer { jbv_free(ipa) }
        // Model card defaults: noise_scale 0.333, noise_w 0.5. Speed maps to length_scale.
        return jbv_piper_synth(ipa, Int32(speaker), Float(1.0 / max(0.4, min(2.5, speed))), 0.333, 0.5, &audio)
    }

    private var rhvoiceReady = false

    private func synthRHVoice(_ name: String, _ text: String, speed: Double, pitch: Double,
                              audio: inout jbv_audio) -> Int32 {
        guard let dir = EngineResources.rhvoiceDataURL else { return -1 }
        if !rhvoiceReady {
            guard dir.path.withCString({ jbv_rhvoice_init($0) }) == 0 else { return -1 }
            rhvoiceReady = true
        }
        return name.withCString { n in
            text.withCString { t in jbv_rhvoice_synth(n, t, Float(speed), Float(pitch), &audio) }
        }
    }

    private var picoReady = false

    private func synthPico(_ lang: String, _ text: String, speed: Double, pitch: Double,
                           audio: inout jbv_audio) -> Int32 {
        guard let dir = EngineResources.picoDataURL else { return -1 }
        if !picoReady {
            guard dir.path.withCString({ jbv_pico_init($0) }) == 0 else { return -1 }
            picoReady = true
        }
        return lang.withCString { l in
            text.withCString { t in jbv_pico_synth(l, t, Float(speed), Float(pitch), &audio) }
        }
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
