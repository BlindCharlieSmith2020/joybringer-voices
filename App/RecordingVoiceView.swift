// JoyBringer Voices: make a voice from a recording (matched voice, on-device).
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import AudioToolbox
import AVFoundation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Records up to a minute of speech to a temporary file, with haptic ticks every 10 seconds.
final class VoiceRecorder: NSObject, ObservableObject, AVAudioRecorderDelegate {
    enum Phase: Equatable { case idle, countingDown, recording }
    @Published var state: Phase = .idle
    @Published var elapsed = 0
    let maxSeconds = 60
    var onStopped: ((Double, Bool) -> Void)?   // seconds recorded, hit the time limit

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var countdown: DispatchWorkItem?
    private let haptic = UIImpactFeedbackGenerator(style: .medium)
    let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("jbv-studio-recording.wav")

    func requestPermission(_ done: @escaping (Bool) -> Void) {
        if #available(iOS 17.0, *) {
            AVAudioApplication.requestRecordPermission { ok in DispatchQueue.main.async { done(ok) } }
        } else {
            AVAudioSession.sharedInstance().requestRecordPermission { ok in DispatchQueue.main.async { done(ok) } }
        }
    }

    /// Wait for the spoken cue to finish, play the start tone, then record.
    func start(after delay: Double) {
        state = .countingDown
        let work = DispatchWorkItem { [weak self] in self?.beginRecording() }
        countdown = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func cancelCountdown() {
        countdown?.cancel()
        countdown = nil
        state = .idle
    }

    private func beginRecording() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            try? FileManager.default.removeItem(at: fileURL)
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatLinearPCM),
                AVSampleRateKey: 22050,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
            ]
            let r = try AVAudioRecorder(url: fileURL, settings: settings)
            r.delegate = self
            AudioServicesPlaySystemSound(1113)   // begin-recording tone
            haptic.impactOccurred()
            guard r.record(forDuration: TimeInterval(maxSeconds)) else { throw RecordingError.couldNotStart }
            recorder = r
            elapsed = 0
            state = .recording
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        } catch {
            state = .idle
            Announce.say("Couldn't start recording: \(error.localizedDescription)")
        }
    }

    private func tick() {
        guard let r = recorder, r.isRecording else { return }
        elapsed = Int(r.currentTime.rounded())
        if elapsed > 0 && elapsed % 10 == 0 { haptic.impactOccurred() }
    }

    func stop() {
        recorder?.stop()
    }

    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        DispatchQueue.main.async {
            self.timer?.invalidate()
            self.timer = nil
            AudioServicesPlaySystemSound(1114)   // end-recording tone
            self.haptic.impactOccurred()
            let seconds = (try? AVAudioFile(forReading: self.fileURL)).map { Double($0.length) / $0.fileFormat.sampleRate } ?? 0
            let hitLimit = seconds >= Double(self.maxSeconds) - 0.5
            self.state = .idle
            self.recorder = nil
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            self.onStopped?(seconds, hitLimit)
        }
    }

    enum RecordingError: LocalizedError {
        case couldNotStart
        var errorDescription: String? { "the microphone didn't start" }
    }
}

enum VoiceMatcher {
    enum MatchError: LocalizedError {
        case unreadable, noSpeech, tooShort(Double)
        var errorDescription: String? {
            switch self {
            case .unreadable: return "I couldn't read that audio file."
            case .noSpeech: return "I couldn't hear clear speech in it. Try a quieter room, closer to the microphone."
            case .tooShort(let s): return "There was only about \(Int(s.rounded())) seconds of speech. Please use at least 5 seconds of talking."
            }
        }
    }

    /// Mono Float32 at the app's 22,050 Hz, at most maxSeconds long.
    static func loadMono(_ url: URL, maxSeconds: Double = 120) throws -> [Float] {
        guard let file = try? AVAudioFile(forReading: url) else { throw MatchError.unreadable }
        let fmt = file.processingFormat
        let frames = AVAudioFrameCount(min(Double(file.length), fmt.sampleRate * maxSeconds))
        guard frames > 0, let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: frames) else { throw MatchError.unreadable }
        try file.read(into: buf, frameCount: frames)
        let n = Int(buf.frameLength), ch = Int(fmt.channelCount)
        guard n > 0, ch > 0, let data = buf.floatChannelData else { throw MatchError.unreadable }
        var mono = [Float](repeating: 0, count: n)
        for c in 0..<ch {
            let p = data[c]
            for i in 0..<n { mono[i] += p[i] / Float(ch) }
        }
        return fmt.sampleRate == SpeechRenderer.sampleRate ? mono
            : SpeechRenderer.resample(mono, from: fmt.sampleRate, to: SpeechRenderer.sampleRate)
    }

    static let referenceText = "Kia ora, how are you going today? I'm reading a few sentences so my voice can be measured. The quick brown fox jumps over the lazy dog, and the weather in Whangārei is lovely."

    /// Measure the recording, pick the closest base voice, and tune pitch, size and EQ toward it.
    static func makeVoice(from url: URL, source: String, consentDate: Date, store: StudioStore) throws -> StudioVoice {
        let samples = try loadMono(url)
        guard let target = VoiceMeasure.analyze(samples) else { throw MatchError.noSpeech }
        guard target.voicedSeconds >= 2.5 else { throw MatchError.tooShort(target.voicedSeconds) }

        var candidates = [VoiceCatalog.kiwiFemale, VoiceCatalog.prefix + "kiwi-bloke-p374"].filter(VoiceCatalog.isBuiltIn)
        if candidates.isEmpty { candidates = [VoiceCatalog.nvspNZ, VoiceCatalog.prefix + "espeak-nz"].filter(VoiceCatalog.isBuiltIn) }
        if candidates.isEmpty { candidates = [VoiceCatalog.all[0].id] }

        var best: (id: String, measure: VoiceMeasure, score: Double)?
        for id in candidates {
            let voice = VoiceCatalog.builtIn(id: id)
            let audio = SpeechRenderer.shared.render(referenceText, voice: voice)
            guard let m = VoiceMeasure.analyze(audio) else { continue }
            let semis = abs(12 * log2(target.pitchHz / m.pitchHz))
            let bright = (target.brightnessHz > 0 && m.brightnessHz > 0) ? abs(log2(target.brightnessHz / m.brightnessHz)) * 6 : 0
            let score = semis + bright
            if best == nil || score < best!.score { best = (id, m, score) }
        }
        guard let chosen = best else { throw MatchError.noSpeech }
        let fx = target.matchSettings(from: chosen.measure, into: FXSettings())
        let info = RecordingMatchInfo(source: source, seconds: Double(samples.count) / SpeechRenderer.sampleRate,
                                      pitchHz: target.pitchHz, brightnessHz: target.brightnessHz,
                                      consentConfirmed: true, consentDate: consentDate)
        let name = store.uniqueName("Matched voice", reserved: Set(VoiceCatalog.all.map { $0.name }))
        return StudioVoice(name: name, baseVoiceID: chosen.id, fx: fx, kind: .recording, recording: info)
    }
}

struct RecordingVoiceView: View {
    @ObservedObject var library: StudioLibrary
    @StateObject private var recorder = VoiceRecorder()
    @State private var sourceURL: URL?
    @State private var sourceName = ""
    @State private var sourceSeconds = 0.0
    @State private var consent = false
    @State private var importing = false
    @State private var working = false
    @State private var status = ""
    @State private var made: StudioVoice?
    @State private var showEditor = false
    @State private var playback: AVAudioPlayer?

    static let consentText = "This is my voice, or I have permission from the person speaking."

    var body: some View {
        Form {
            Section {
                Text("Talk naturally for 10 to 30 seconds, in a quiet room, about 20 centimetres from the microphone. Anything works, such as describing your day. Recording stops by itself after 60 seconds.")
                    .font(.footnote)
                Button {
                    recordButtonTapped()
                } label: {
                    Label(recordLabel, systemImage: recorder.state == .recording ? "stop.circle.fill" : "record.circle")
                }
                .accessibilityValue(recorder.state == .recording ? "\(recorder.elapsed) seconds" : "")
                .accessibilityHint(recordHint)
                .disabled(working)

                Button {
                    importing = true
                } label: {
                    Label("Import an audio file", systemImage: "folder")
                }
                .accessibilityHint("Choose a recording from Files, such as a voice memo")
                .disabled(working || recorder.state != .idle)

                if sourceURL != nil {
                    LabeledContent("Recording", value: "\(sourceName), \(Int(sourceSeconds.rounded())) seconds")
                    Button {
                        playBack()
                    } label: {
                        Label("Play back the recording", systemImage: "play")
                    }
                }
            } header: {
                Text("Step 1: Record or import")
            }

            Section {
                Toggle(Self.consentText, isOn: $consent)
                    .accessibilityHint("Required. Only make voices from people who have said yes.")
            } header: {
                Text("Step 2: Permission")
            }

            Section {
                Button {
                    makeVoice()
                } label: {
                    Label(working ? "Making the voice" : "Make the voice", systemImage: "wand.and.stars")
                }
                .disabled(sourceURL == nil || !consent || working || recorder.state != .idle)
                .accessibilityHint(sourceURL == nil ? "Record or import some speech first"
                                   : (consent ? "Measures the recording and opens the new voice to preview and save"
                                      : "Turn on the permission switch first"))
                if working { ProgressView().accessibilityLabel("Working") }
                if !status.isEmpty { Text(status).font(.footnote) }
            } header: {
                Text("Step 3: Make it")
            } footer: {
                Text("What you get is a matched voice, not a clone. JoyBringer measures the recording's pitch, vocal size and tone, picks the closest built-in voice (Kiwi or Kiwi Bloke), and tunes it with pitch, size and EQ. It moves the voice toward the person but won't sound like them. Everything happens on this device, nothing is uploaded, and the recording is deleted after measuring. You can add effects to it afterwards.")
            }
        }
        .navigationTitle("Voice from a recording")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio], allowsMultipleSelection: false) { result in
            handleImport(result)
        }
        .navigationDestination(isPresented: $showEditor) {
            if let made {
                StudioEditorView(library: library, draft: made, isNew: true)
            }
        }
        .onAppear {
            recorder.onStopped = { seconds, hitLimit in
                sourceURL = recorder.fileURL
                sourceName = "Recorded in the app"
                sourceSeconds = seconds
                consent = false
                var msg = hitLimit ? "Recording stopped at the 60 second limit. " : "Stopped. "
                msg += "\(Int(seconds.rounded())) seconds recorded."
                if seconds < 8 { msg += " That's a bit short. 10 to 30 seconds works best." }
                msg += " Next, confirm permission, then make the voice."
                status = msg
                Announce.say(msg)
            }
        }
        .onDisappear {
            if recorder.state == .recording { recorder.stop() }
            if recorder.state == .countingDown { recorder.cancelCountdown() }
            playback?.stop()
        }
    }

    private var recordLabel: String {
        switch recorder.state {
        case .idle: return sourceURL == nil ? "Start recording" : "Record again"
        case .countingDown: return "Cancel recording"
        case .recording: return "Stop recording"
        }
    }

    private var recordHint: String {
        switch recorder.state {
        case .idle: return "VoiceOver says when to start. Recording begins after the tone."
        case .countingDown: return "Cancels before recording begins"
        case .recording: return "Stops recording"
        }
    }

    private func recordButtonTapped() {
        switch recorder.state {
        case .recording:
            recorder.stop()
        case .countingDown:
            recorder.cancelCountdown()
            Announce.say("Recording cancelled.")
        case .idle:
            playback?.stop()
            recorder.requestPermission { ok in
                guard ok else {
                    status = "Microphone access is off. Turn it on in Settings, JoyBringer Voices, Microphone."
                    Announce.say(status)
                    return
                }
                let voiceOver = UIAccessibility.isVoiceOverRunning
                Announce.say("Recording starts after the tone. Talk for 10 to 30 seconds, then double tap Stop recording. You'll feel a tap every 10 seconds.")
                recorder.start(after: voiceOver ? 5.5 : 0.5)
            }
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            status = "Couldn't import: \(error.localizedDescription)"
            Announce.say(status)
        case .success(let urls):
            guard let url = urls.first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let dest = FileManager.default.temporaryDirectory.appendingPathComponent("jbv-studio-import-" + url.lastPathComponent)
            do {
                try? FileManager.default.removeItem(at: dest)
                try FileManager.default.copyItem(at: url, to: dest)
                let file = try AVAudioFile(forReading: dest)
                sourceSeconds = Double(file.length) / file.fileFormat.sampleRate
                sourceURL = dest
                sourceName = url.deletingPathExtension().lastPathComponent
                consent = false
                status = "Imported \(sourceName), \(Int(sourceSeconds.rounded())) seconds."
                if sourceSeconds > 120 { status += " Only the first 2 minutes will be used." }
                status += " Next, confirm permission, then make the voice."
            } catch {
                status = "Couldn't open that file as audio."
            }
            Announce.say(status)
        }
    }

    private func playBack() {
        guard let url = sourceURL else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            let p = try AVAudioPlayer(contentsOf: url)
            playback = p
            p.play()
        } catch {
            Announce.say("Couldn't play the recording.")
        }
    }

    private func makeVoice() {
        guard consent else {
            Announce.say("Please confirm permission first: " + Self.consentText)
            return
        }
        guard let url = sourceURL else { return }
        playback?.stop()
        working = true
        status = "Making the voice. This takes a few seconds."
        Announce.say(status)
        let source = sourceName
        let store = library.store
        let consentDate = Date()
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try VoiceMatcher.makeVoice(from: url, source: source, consentDate: consentDate, store: store) }
            DispatchQueue.main.async {
                working = false
                switch result {
                case .success(let v):
                    try? FileManager.default.removeItem(at: url)   // the recording is not kept
                    sourceURL = nil
                    made = v
                    let base = VoiceCatalog.builtIn(id: v.baseVoiceID).name
                    status = "Made \(v.name), based on \(base): \(v.fx.summary). The recording was deleted. Preview it, add effects if you like, then save."
                    Announce.say(status)
                    showEditor = true
                case .failure(let error):
                    status = error.localizedDescription
                    Announce.say(status)
                }
            }
        }
    }
}
