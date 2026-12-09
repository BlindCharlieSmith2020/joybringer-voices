// JoyBringer Voices: the VoiceOver / Spoken Content voice provider.
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import AVFoundation
import Foundation

public final class JoyBringerAudioUnit: AVSpeechSynthesisProviderAudioUnit {
    private var outputBus: AUAudioUnitBus
    private var busArray: AUAudioUnitBusArray!

    // Audio waiting to be played. Guarded by `stateLock`.
    private let stateLock = NSLock()
    private var pending: [Float] = []
    private var readIndex = 0
    private var finished = true
    private var generation = 0
    private var requestCount = 0

    private let workQueue = DispatchQueue(label: "nz.charlie.joybringervoices.synth", qos: .userInitiated)

    @objc public override init(componentDescription: AudioComponentDescription,
                               options: AudioComponentInstantiationOptions = []) throws {
        let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: SpeechRenderer.sampleRate,
                                   channels: 1, interleaved: false)!
        outputBus = try AUAudioUnitBus(format: format)
        try super.init(componentDescription: componentDescription, options: options)
        busArray = AUAudioUnitBusArray(audioUnit: self, busType: .output, busses: [outputBus])
    }

    public override var outputBusses: AUAudioUnitBusArray { busArray }

    // MARK: Voices

    private var lastListingNote = Date.distantPast

    public override var speechVoices: [AVSpeechSynthesisProviderVoice] {
        get {
            // Built-in voices, exactly as before, then the voices saved in Voice Studio after them.
            let studio = VoiceCatalog.studioVoices
            if Date().timeIntervalSince(lastListingNote) > 2 {
                lastListingNote = Date()
                StudioStore.shared.updateDiagnostics { d in
                    d.listedAt = Date()
                    d.listedBuiltIn = VoiceCatalog.all.count
                    d.listedStudio = studio.count
                    d.listedStudioNames = studio.map { $0.name }
                }
            }
            return (VoiceCatalog.all + studio).map { v in
                let voice = AVSpeechSynthesisProviderVoice(name: v.name, identifier: v.id,
                                                           primaryLanguages: [v.languages[0]],
                                                           supportedLanguages: v.languages)
                voice.gender = v.isFemale ? .female : .male
                voice.version = "1.0.0"
                return voice
            }
        }
        set {}
    }

    // MARK: Synthesis

    public override func synthesizeSpeechRequest(_ speechRequest: AVSpeechSynthesisProviderRequest) {
        let requestedID = speechRequest.voice.identifier
        let voice = VoiceCatalog.voice(id: requestedID)
        if StudioStore.isStudioID(requestedID) {
            let found = StudioStore.shared.voice(id: requestedID) != nil
            let effects = voice.studio.map { !$0.fx.isNeutralAudio } ?? false
            let baseName = voice.studio.map { VoiceCatalog.builtIn(id: $0.baseVoiceID).name }
            StudioStore.shared.updateDiagnostics { d in
                d.spokeAt = Date()
                d.spokeVoiceName = voice.name
                d.spokeIsStudio = true
                d.spokeFoundInStore = found
                d.spokeBase = baseName
                d.spokeEffectsOn = effects
                d.spokeNote = found ? nil : "VoiceOver asked for a Studio voice this extension could not find, so a default voice spoke instead."
            }
        }
        let ssml = SSMLText(speechRequest.ssmlRepresentation)

        stateLock.lock()
        generation += 1
        let myGeneration = generation
        requestCount += 1
        let isFirstRequest = requestCount == 1
        pending.removeAll(keepingCapacity: true)
        readIndex = 0
        finished = false
        stateLock.unlock()

        // Build a work list of (text, pause) pieces, chunked by sentence.
        var pieces: [SpeechSegment] = []
        for seg in ssml.segments {
            let parts = SpeechRenderer.chunks(seg.text)
            for (i, p) in parts.enumerated() {
                pieces.append(SpeechSegment(text: p, pauseMs: i == parts.count - 1 ? seg.pauseMs : 0))
            }
            if parts.isEmpty && seg.pauseMs > 0 { pieces.append(SpeechSegment(text: "", pauseMs: seg.pauseMs)) }
        }
        if pieces.allSatisfy({ $0.text.isEmpty }) && isFirstRequest {
            // The Settings app previews a voice with an empty request.
            pieces = [SpeechSegment(text: "Kia ora! This is \(voice.name), from JoyBringer Voices.", pauseMs: 0)]
        }

        let rate = ssml.rate
        let pitch = ssml.pitch
        // Voice Studio voices: one effect chain per request, run on the synthesis side
        // (never on the real-time render thread), so echo and reverb carry across sentences.
        let chain: StudioFXChain? = voice.studio.flatMap { StudioFXChain(settings: $0.fx) }
        let render: (SpeechSegment, Bool) -> [Float] = { piece, isLast in
            let speech = piece.text.isEmpty ? [] : SpeechRenderer.shared.render(piece.text, voice: voice, rate: rate, pitch: pitch)
            let pause = piece.pauseMs > 0 ? SpeechRenderer.silence(ms: piece.pauseMs).count : 0
            guard let chain else { return speech + [Float](repeating: 0, count: pause) }
            var out = chain.process(speech: speech, pauseSamples: pause)
            if isLast { out += chain.tail() }
            return out
        }

        // Render the first piece right away so speech starts without a gap,
        // then stream the rest from a background queue.
        guard let first = pieces.first else {
            append(SpeechRenderer.silence(ms: 10), generation: myGeneration, done: true)
            return
        }
        let firstAudio = render(first, pieces.count == 1)
        append(firstAudio.isEmpty ? SpeechRenderer.silence(ms: 10) : firstAudio,
               generation: myGeneration, done: pieces.count == 1)
        if pieces.count > 1 {
            let rest = Array(pieces.dropFirst())
            workQueue.async { [weak self] in
                for (i, piece) in rest.enumerated() {
                    guard let self, self.isCurrent(myGeneration) else { return }
                    self.append(render(piece, i == rest.count - 1), generation: myGeneration, done: i == rest.count - 1)
                }
            }
        }
    }

    private func isCurrent(_ g: Int) -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return g == generation
    }

    private func append(_ samples: [Float], generation g: Int, done: Bool) {
        stateLock.lock()
        if g == generation {
            pending += samples
            if done { finished = true }
        }
        stateLock.unlock()
    }

    public override func cancelSpeechRequest() {
        stateLock.lock()
        generation += 1
        pending.removeAll(keepingCapacity: true)
        readIndex = 0
        finished = true
        stateLock.unlock()
    }

    // MARK: Rendering

    public override var internalRenderBlock: AUInternalRenderBlock {
        return { [unowned self] actionFlags, _, frameCount, _, outputData, _, _ in
            let buffers = UnsafeMutableAudioBufferListPointer(outputData)
            guard let raw = buffers[0].mData else { return noErr }
            let out = raw.assumingMemoryBound(to: Float.self)
            let frames = Int(frameCount)

            self.stateLock.lock()
            let available = self.pending.count - self.readIndex
            let n = min(available, frames)
            if n > 0 {
                self.pending.withUnsafeBufferPointer { p in
                    out.update(from: p.baseAddress! + self.readIndex, count: n)
                }
                self.readIndex += n
            }
            let drained = self.readIndex >= self.pending.count
            if drained && self.finished {
                buffers[0].mDataByteSize = UInt32(n * MemoryLayout<Float>.size)
                actionFlags.pointee = .offlineUnitRenderAction_Complete
                self.pending.removeAll(keepingCapacity: true)
                self.readIndex = 0
            } else {
                // Still synthesising: pad with silence and keep going.
                if n < frames { (out + n).update(repeating: 0, count: frames - n) }
                buffers[0].mDataByteSize = UInt32(frames * MemoryLayout<Float>.size)
            }
            self.stateLock.unlock()
            return noErr
        }
    }
}
