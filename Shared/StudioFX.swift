// JoyBringer Voices: Voice Studio bridge to the C effects engine (jbv_fx).
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation
import JBVEngine

extension FXSettings {
    /// The engine's parameter block. Values are already in the engine's units.
    public var cParams: jbv_fx_params {
        var p = jbv_fx_params()
        jbv_fx_defaults(&p)
        p.pitch_semitones = Float(self[.pitch])
        p.size_percent = Float(self[.size])
        p.echo_mix = Float(self[.echoMix])
        p.echo_delay_ms = Float(self[.echoDelay])
        p.echo_feedback = Float(self[.echoFeedback])
        p.reverb_room = Int32(self[.reverbRoom])
        p.reverb_mix = Float(self[.reverbMix])
        p.chorus = Float(self[.chorus])
        p.flanger = Float(self[.flanger])
        p.phaser = Float(self[.phaser])
        p.distortion = Float(self[.distortion])
        p.ring_hz = Float(self[.ringHz])
        p.ring_mix = Float(self[.ringMix])
        p.crush_bits = Float(self[.crushBits])
        p.crush_hz = Float(self[.crushRate])
        p.filter = Int32(self[.filter])
        p.tremolo_hz = Float(self[.tremoloRate])
        p.tremolo_depth = Float(self[.tremoloDepth])
        p.eq_db = (Float(self[.eqBass]), Float(self[.eqLowMid]), Float(self[.eqMid]),
                   Float(self[.eqPresence]), Float(self[.eqTreble]))
        p.volume_db = Float(self[.volume])
        jbv_fx_clamp(&p)
        return p
    }

    /// Speed is done by the speech engine itself (it sounds better than stretching).
    public var speedMultiplier: Double { self[.speed] / 100.0 }

    /// True when the audio path has nothing to do (speed alone is handled by the engine).
    public var isNeutralAudio: Bool {
        var p = cParams
        return jbv_fx_is_neutral(&p) != 0
    }

    /// Rough CPU estimate. At 14 or more the app warns that VoiceOver may feel slower.
    public var costEstimate: Double {
        var p = cParams
        return Double(jbv_fx_cost(&p))
    }

    public static let heavyCost = 14.0

    /// Copy the matched pitch, size and EQ from the engine block.
    mutating func applyMatch(_ p: jbv_fx_params) {
        self[.pitch] = Double(p.pitch_semitones)
        self[.size] = Double(p.size_percent)
        self[.eqBass] = Double(p.eq_db.0)
        self[.eqLowMid] = Double(p.eq_db.1)
        self[.eqMid] = Double(p.eq_db.2)
        self[.eqPresence] = Double(p.eq_db.3)
        self[.eqTreble] = Double(p.eq_db.4)
    }
}

/// One request's effect chain. Keeps echo and reverb running across sentences.
/// Not thread-safe: use it from one queue at a time (the voice renders sentences in order).
public final class StudioFXChain {
    private let params: jbv_fx_params
    private let fx: OpaquePointer?
    private let sampleRate: Int32
    private let needsShift: Bool
    /// Seconds spent processing, and seconds of audio produced (for the CPU check).
    public private(set) var processingSeconds: Double = 0
    public private(set) var audioSeconds: Double = 0

    public init?(settings: FXSettings, sampleRate: Double = SpeechRenderer.sampleRate) {
        guard !settings.isNeutralAudio else { return nil }
        var p = settings.cParams
        params = p
        self.sampleRate = Int32(sampleRate)
        needsShift = abs(p.pitch_semitones) > 0.01 || abs(p.size_percent) > 0.5
        fx = jbv_fx_new(&p, Int32(sampleRate))
        if fx == nil { return nil }
    }

    deinit { jbv_fx_free(fx) }

    /// Process one sentence of speech followed by an optional pause.
    public func process(speech: [Float], pauseSamples: Int = 0) -> [Float] {
        let start = ProcessInfo.processInfo.systemUptime
        var out = speech
        if needsShift && !speech.isEmpty {
            var p = params
            var shifted: UnsafeMutablePointer<Float>?
            var count: Int32 = 0
            let r = speech.withUnsafeBufferPointer { buf in
                jbv_fx_shift(&p, buf.baseAddress, Int32(buf.count), sampleRate, &shifted, &count)
            }
            if r == 0, let shifted, count > 0 {
                out = Array(UnsafeBufferPointer(start: shifted, count: Int(count)))
            }
            jbv_fx_free_buffer(shifted)
        }
        if pauseSamples > 0 { out += [Float](repeating: 0, count: pauseSamples) }
        out.withUnsafeMutableBufferPointer { buf in
            jbv_fx_process(fx, buf.baseAddress, Int32(buf.count))
        }
        processingSeconds += ProcessInfo.processInfo.systemUptime - start
        audioSeconds += Double(out.count) / Double(sampleRate)
        return out
    }

    /// The echo and reverb ring-out after the last sentence, trimmed and faded.
    public func tail() -> [Float] {
        let n = Int(jbv_fx_tail_samples(fx))
        guard n > 0 else { return [] }
        var out = [Float](repeating: 0, count: n)
        out.withUnsafeMutableBufferPointer { buf in
            jbv_fx_process(fx, buf.baseAddress, Int32(buf.count))
        }
        guard let last = out.lastIndex(where: { abs($0) > 0.0015 }) else { return [] }
        out.removeSubrange((last + 1)...)
        let fade = min(out.count, Int(sampleRate) / 4)
        for i in 0..<fade {
            out[out.count - fade + i] *= Float(fade - i) / Float(fade)
        }
        audioSeconds += Double(out.count) / Double(sampleRate)
        return out
    }

    /// Processing time as a share of the audio's length (0.05 = 5 percent).
    public var load: Double { audioSeconds > 0 ? processingSeconds / audioSeconds : 0 }
}

/// Pitch and tone measurements of a recording or a voice.
public struct VoiceMeasure {
    public let raw: jbv_fx_analysis
    public var pitchHz: Double { Double(raw.f0_hz) }
    public var brightnessHz: Double { Double(raw.centroid_hz) }
    public var voicedSeconds: Double { Double(raw.voiced_seconds) }

    public static func analyze(_ samples: [Float], sampleRate: Double = SpeechRenderer.sampleRate) -> VoiceMeasure? {
        var a = jbv_fx_analysis()
        let r = samples.withUnsafeBufferPointer { buf in
            jbv_fx_analyze(buf.baseAddress, Int32(buf.count), Int32(sampleRate), &a)
        }
        return r == 0 && a.f0_hz > 0 ? VoiceMeasure(raw: a) : nil
    }

    /// Settings that move "base" toward "self" (pitch, size and EQ).
    public func matchSettings(from base: VoiceMeasure, into fx: FXSettings) -> FXSettings {
        var t = raw, b = base.raw
        var p = fx.cParams
        jbv_fx_match(&t, &b, &p)
        var out = fx
        out.applyMatch(p)
        return out
    }
}

extension VoiceCatalog {
    /// A saved Studio voice as a playable voice: its base voice with the Studio name, speed and effects.
    public static func resolve(_ s: StudioVoice) -> JBVVoice {
        var base = builtIn(id: s.baseVoiceID)
        let baseText = s.baseVoiceID == StudioVoice.noBase ? "No base voice, plain speech" : "Based on \(base.name)"
        let engine: VoiceEngine
        if s.kind == .neural, let profile = s.neuralProfile, profile.isUsable {
            // Kiwi is currently the validated local fallback. The converter adapter will replace
            // this path once the separately licensed OpenVoice weights are bundled.
            engine = .neural(profile, 42, "en-GB-x-rp")
        } else {
            engine = base.engine
        }
        base = JBVVoice(id: s.id, name: s.name, engine: engine, trick: base.trick, group: .studio,
                        isFemale: base.isFemale, languages: base.languages, rate: base.rate * s.fx.speedMultiplier,
                        pitch: base.pitch, range: base.range, wordGap: base.wordGap,
                        summary: (s.kind == .recording ? "Matched to a recording. " :
                            s.kind == .neural ? "On-device neural profile; Kiwi fallback until converter weights are available. " : "") +
                            "\(baseText). \(s.fx.summary).",
                        crushHz: base.crushHz, crushBits: base.crushBits, crushGain: base.crushGain,
                        studio: s)
        return base
    }

    /// Saved Studio voices, ready to play.
    /// From the App Group, or in the VoiceOver extension from the shared keychain when there is no App Group.
    public static var studioVoices: [JBVVoice] { StudioSource.voices().map(resolve) }
}
