// JoyBringer Voices
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import AVFoundation
import Foundation

/// Plays voice previews inside the app.
final class PreviewPlayer: ObservableObject {
    @Published var isSpeaking = false

    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: SpeechRenderer.sampleRate,
                                       channels: 1, interleaved: false)!
    private let queue = DispatchQueue(label: "nz.charlie.joybringervoices.preview", qos: .userInitiated)
    private var token = 0

    init() {
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
    }

    func speak(_ text: String, voice: JBVVoice, rate: Double) {
        stop()
        token += 1
        let myToken = token
        isSpeaking = true
        queue.async {
            let pieces = SpeechRenderer.chunks(text)
            var samples: [Float] = []
            for p in pieces {
                samples += SpeechRenderer.shared.render(p, voice: voice, rate: rate)
                samples += SpeechRenderer.silence(ms: 120)
            }
            DispatchQueue.main.async {
                guard myToken == self.token else { return }
                self.play(samples, token: myToken)
            }
        }
    }

    private func play(_ samples: [Float], token myToken: Int) {
        guard !samples.isEmpty,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else {
            isSpeaking = false
            return
        }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { p in
            buffer.floatChannelData![0].update(from: p.baseAddress!, count: samples.count)
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try session.setActive(true)
            if !engine.isRunning { try engine.start() }
        } catch {
            isSpeaking = false
            return
        }
        node.scheduleBuffer(buffer, at: nil, options: [.interrupts]) { [weak self] in
            DispatchQueue.main.async {
                guard let self, myToken == self.token else { return }
                self.isSpeaking = false
            }
        }
        node.play()
    }

    func stop() {
        token += 1
        node.stop()
        isSpeaking = false
    }
}
