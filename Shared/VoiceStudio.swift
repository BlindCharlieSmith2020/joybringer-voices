// JoyBringer Voices: Voice Studio model (effects settings, presets, saved voices).
// Foundation only, so it can be tested on its own (tests/studio_model_test).
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation

public enum FXSection: String, CaseIterable, Identifiable {
    case shape = "Voice shape"
    case space = "Space"
    case movement = "Movement"
    case grit = "Grit and robots"
    case tone = "Tone"
    public var id: String { rawValue }
}

/// Every Voice Studio control. Values are stored exactly as the sliders show them.
public enum FXParam: String, CaseIterable, Identifiable, Codable {
    case pitch, size, speed
    case reverbRoom, reverbMix, echoMix, echoDelay, echoFeedback
    case chorus, flanger, phaser, tremoloRate, tremoloDepth
    case distortion, ringHz, ringMix, crushBits, crushRate, filter
    case eqBass, eqLowMid, eqMid, eqPresence, eqTreble, volume

    public var id: String { rawValue }

    public struct Spec {
        public let label: String
        public let hint: String
        public let range: ClosedRange<Double>
        public let step: Double
        public let defaultValue: Double
        public let section: FXSection
    }

    public static let roomNames = ["Off", "Small room", "Bathroom", "Hall", "Cave", "Stadium", "Cathedral"]
    public static let filterNames = ["Off", "Telephone", "Old radio", "Walkie-talkie", "Muffled, behind a door", "Megaphone"]

    public var spec: Spec {
        switch self {
        case .pitch: return Spec(label: "Pitch", hint: "Higher or lower, in semitones. The voice keeps its shape.", range: -12...12, step: 0.5, defaultValue: 0, section: .shape)
        case .size: return Spec(label: "Size", hint: "Bigger sounds like a larger person or creature, smaller like a tiny one. Pitch stays the same.", range: -100...100, step: 5, defaultValue: 0, section: .shape)
        case .speed: return Spec(label: "Speed", hint: "Talking speed on top of the VoiceOver rate.", range: 50...200, step: 5, defaultValue: 100, section: .shape)
        case .reverbRoom: return Spec(label: "Reverb room", hint: "The kind of space the voice is in.", range: 0...6, step: 1, defaultValue: 0, section: .space)
        case .reverbMix: return Spec(label: "Reverb amount", hint: "How much of the room you hear.", range: 0...100, step: 5, defaultValue: 35, section: .space)
        case .echoMix: return Spec(label: "Echo", hint: "Loudness of the repeats. Zero turns echo off.", range: 0...100, step: 5, defaultValue: 0, section: .space)
        case .echoDelay: return Spec(label: "Echo delay", hint: "Time between repeats.", range: 50...1000, step: 25, defaultValue: 300, section: .space)
        case .echoFeedback: return Spec(label: "Echo repeats", hint: "Higher keeps the echo going longer.", range: 0...90, step: 5, defaultValue: 35, section: .space)
        case .chorus: return Spec(label: "Chorus", hint: "Sounds like several voices at once. Zero is off.", range: 0...100, step: 5, defaultValue: 0, section: .movement)
        case .flanger: return Spec(label: "Flanger", hint: "A sweeping jet-plane whoosh. Zero is off.", range: 0...100, step: 5, defaultValue: 0, section: .movement)
        case .phaser: return Spec(label: "Phaser", hint: "A swirly, watery sweep. Zero is off.", range: 0...100, step: 5, defaultValue: 0, section: .movement)
        case .tremoloRate: return Spec(label: "Tremolo speed", hint: "How fast the volume wobbles. Zero is off.", range: 0...15, step: 0.5, defaultValue: 0, section: .movement)
        case .tremoloDepth: return Spec(label: "Tremolo depth", hint: "How strong the wobble is.", range: 0...100, step: 5, defaultValue: 50, section: .movement)
        case .distortion: return Spec(label: "Distortion", hint: "Crunch and growl. Zero is off.", range: 0...100, step: 5, defaultValue: 0, section: .grit)
        case .ringHz: return Spec(label: "Robot ring", hint: "Ring modulator frequency for a metallic robot sound. Zero is off. Try 50 to 150.", range: 0...600, step: 10, defaultValue: 0, section: .grit)
        case .ringMix: return Spec(label: "Robot ring amount", hint: "How much of the robot ring you hear.", range: 0...100, step: 5, defaultValue: 100, section: .grit)
        case .crushBits: return Spec(label: "Bit-crusher bits", hint: "Fewer bits sound crunchier. Zero is off.", range: 0...16, step: 1, defaultValue: 0, section: .grit)
        case .crushRate: return Spec(label: "Bit-crusher sample rate", hint: "Lower sounds more like an old computer. Zero is off.", range: 0...16000, step: 500, defaultValue: 0, section: .grit)
        case .filter: return Spec(label: "Filter", hint: "Telephone, radio and other speaker sounds.", range: 0...5, step: 1, defaultValue: 0, section: .grit)
        case .eqBass: return Spec(label: "Bass", hint: "Around 150 hertz.", range: -12...12, step: 1, defaultValue: 0, section: .tone)
        case .eqLowMid: return Spec(label: "Low middle", hint: "Around 450 hertz. Warmth or boxiness.", range: -12...12, step: 1, defaultValue: 0, section: .tone)
        case .eqMid: return Spec(label: "Middle", hint: "Around 1200 hertz. Nasal or honky.", range: -12...12, step: 1, defaultValue: 0, section: .tone)
        case .eqPresence: return Spec(label: "Presence", hint: "Around 3000 hertz. Clarity.", range: -12...12, step: 1, defaultValue: 0, section: .tone)
        case .eqTreble: return Spec(label: "Treble", hint: "Above 6500 hertz. Air and hiss.", range: -12...12, step: 1, defaultValue: 0, section: .tone)
        case .volume: return Spec(label: "Volume", hint: "Overall loudness. A limiter stops clipping.", range: -12...12, step: 1, defaultValue: 0, section: .tone)
        }
    }

    /// Room and filter are named choices, not sliders.
    public var isChoice: Bool { self == .reverbRoom || self == .filter }
    public var choices: [String] { self == .reverbRoom ? Self.roomNames : (self == .filter ? Self.filterNames : []) }

    public static func params(in section: FXSection) -> [FXParam] { allCases.filter { $0.spec.section == section } }

    /// Snap to the slider step, clamp, and fix values the engine cannot use.
    public func normalize(_ value: Double) -> Double {
        let s = spec
        guard value.isFinite else { return s.defaultValue }
        var v = min(max(value, s.range.lowerBound), s.range.upperBound)
        v = (v / s.step).rounded() * s.step
        v = min(max(v, s.range.lowerBound), s.range.upperBound)
        switch self {
        case .crushBits: if v > 0 && v < 2 { v = 2 }
        case .crushRate: if v > 0 && v < 1000 { v = 1000 }
        default: break
        }
        return v
    }

    /// What VoiceOver says for a value.
    public func spoken(_ raw: Double) -> String {
        let v = normalize(raw)
        func num(_ x: Double) -> String {
            x == x.rounded() ? String(Int(x)) : String(format: "%.1f", x)
        }
        switch self {
        case .pitch:
            if v == 0 { return "No change" }
            return "\(v > 0 ? "Up" : "Down") \(num(abs(v))) semitone\(abs(v) == 1 ? "" : "s")"
        case .size:
            if v == 0 { return "Normal size" }
            return "\(num(abs(v))) percent \(v > 0 ? "bigger" : "smaller")"
        case .speed: return v == 100 ? "Normal speed" : "\(num(v)) percent speed"
        case .reverbRoom, .filter:
            let names = choices
            return names[min(max(Int(v), 0), names.count - 1)]
        case .echoMix, .chorus, .flanger, .phaser, .distortion:
            return v == 0 ? "Off" : "\(num(v)) percent"
        case .reverbMix, .echoFeedback, .tremoloDepth, .ringMix: return "\(num(v)) percent"
        case .echoDelay: return "\(num(v)) milliseconds"
        case .tremoloRate: return v == 0 ? "Off" : "\(num(v)) times a second"
        case .ringHz: return v == 0 ? "Off" : "\(num(v)) hertz"
        case .crushBits: return v == 0 ? "Off" : "\(num(v)) bits"
        case .crushRate: return v == 0 ? "Off" : "\(num(v)) hertz"
        case .eqBass, .eqLowMid, .eqMid, .eqPresence, .eqTreble, .volume:
            if v == 0 { return "Flat" }
            return "\(v > 0 ? "Plus" : "Minus") \(num(abs(v))) decibels"
        }
    }
}

/// A full effects mix. Stored as a dictionary so new controls never break saved voices.
public struct FXSettings: Codable, Equatable {
    public var values: [String: Double]

    public init(_ values: [FXParam: Double] = [:]) {
        self.values = [:]
        for (k, v) in values { self[k] = v }
    }

    public subscript(_ p: FXParam) -> Double {
        get { p.normalize(values[p.rawValue] ?? p.spec.defaultValue) }
        set {
            let v = p.normalize(newValue)
            if v == p.spec.defaultValue { values.removeValue(forKey: p.rawValue) } else { values[p.rawValue] = v }
        }
    }

    public static func == (a: FXSettings, b: FXSettings) -> Bool {
        FXParam.allCases.allSatisfy { a[$0] == b[$0] }
    }

    /// Effects that are switched on, for summaries ("Pitch up 3 semitones, Reverb room cave").
    public var summary: String {
        var parts: [String] = []
        for p in FXParam.allCases where self[p] != p.spec.defaultValue {
            switch p {
            case .reverbMix where self[.reverbRoom] == 0, .echoDelay where self[.echoMix] == 0,
                 .echoFeedback where self[.echoMix] == 0, .tremoloDepth where self[.tremoloRate] == 0,
                 .ringMix where self[.ringHz] == 0:
                continue
            default:
                parts.append("\(p.spec.label) \(p.spoken(self[p]).lowercased())")
            }
        }
        return parts.isEmpty ? "No effects" : parts.joined(separator: ", ")
    }
}

public struct StudioPreset: Identifiable {
    public let name: String
    public let summary: String
    public let fx: FXSettings
    public var id: String { name }

    public static let all: [StudioPreset] = [
        StudioPreset(name: "Cave", summary: "Deep, dark cave with long echoes.",
                     fx: FXSettings([.reverbRoom: 4, .reverbMix: 55, .echoMix: 25, .echoDelay: 350, .echoFeedback: 30, .eqTreble: -3])),
        StudioPreset(name: "Stadium", summary: "Huge open stadium with a late slap-back.",
                     fx: FXSettings([.reverbRoom: 5, .reverbMix: 50, .echoMix: 30, .echoDelay: 450, .echoFeedback: 25, .eqPresence: 3])),
        StudioPreset(name: "Robot", summary: "Metallic ring-modulated robot.",
                     fx: FXSettings([.ringHz: 90, .ringMix: 70, .crushBits: 10, .flanger: 25, .pitch: -2, .speed: 95])),
        StudioPreset(name: "Chipmunk", summary: "Tiny, high and quick.",
                     fx: FXSettings([.pitch: 9, .size: -60, .speed: 110])),
        StudioPreset(name: "Giant", summary: "Huge, slow and booming.",
                     fx: FXSettings([.pitch: -8, .size: 70, .speed: 88, .reverbRoom: 3, .reverbMix: 25, .eqBass: 4])),
        StudioPreset(name: "Ghost", summary: "Airy, wobbly and far away in a big empty space.",
                     fx: FXSettings([.pitch: 2, .chorus: 60, .flanger: 20, .reverbRoom: 6, .reverbMix: 50,
                                     .tremoloRate: 4.5, .tremoloDepth: 40, .eqBass: -6, .volume: -2])),
        StudioPreset(name: "Old Radio", summary: "Crackly old valve radio.",
                     fx: FXSettings([.filter: 2, .distortion: 15, .crushRate: 11000, .eqMid: 3])),
        StudioPreset(name: "Alien", summary: "Swirly, metallic visitor from another planet.",
                     fx: FXSettings([.pitch: 4, .size: -30, .ringHz: 220, .ringMix: 45, .phaser: 60, .chorus: 30,
                                     .tremoloRate: 7, .tremoloDepth: 30])),
    ]

    /// Built-in Feelings voices (1.4.3): listed in their own "Feelings" group.
    /// Kept light so VoiceOver stays clear and the effects add no long tail.
    public static let feelings: [StudioPreset] = [
        StudioPreset(name: "Hungry", summary: "Slightly slower, weary and low-energy, with a touch of lower pitch.",
                     fx: FXSettings([.pitch: -1.5, .speed: 90, .volume: -2, .eqPresence: -2, .eqTreble: -3, .eqLowMid: 1])),
        StudioPreset(name: "Angry", summary: "Faster and harsher, with a clipped edge and an upper-middle boost.",
                     fx: FXSettings([.speed: 115, .volume: -3, .distortion: 15, .eqMid: 3, .eqPresence: 4, .eqBass: -3, .pitch: 1])),
        StudioPreset(name: "Happy", summary: "Higher, brighter and a bit faster, with a light chorus.",
                     fx: FXSettings([.pitch: 3, .speed: 110, .chorus: 20, .eqTreble: 3, .eqPresence: 2])),
        StudioPreset(name: "Sad", summary: "Lower, slower and softer, with a darker tone and a touch of small-room reverb.",
                     fx: FXSettings([.pitch: -3, .speed: 80, .volume: -3, .eqTreble: -5, .eqPresence: -3, .eqBass: 2,
                                     .reverbRoom: 1, .reverbMix: 20])),
        StudioPreset(name: "Uncomfortable", summary: "Slightly uneven and wavering, at a normal pace.",
                     fx: FXSettings([.tremoloRate: 3.5, .tremoloDepth: 30, .speed: 95, .eqMid: 1])),
        StudioPreset(name: "In Pain", summary: "Strained and tense, with a slight shake, slower and a little higher in pitch.",
                     fx: FXSettings([.pitch: 2, .speed: 85, .tremoloRate: 7, .tremoloDepth: 40, .eqMid: 3, .eqPresence: 2,
                                     .distortion: 8, .size: -10])),
        StudioPreset(name: "Clean", summary: "Crisp, clear and bright, with a sparkly top end and very little effect.",
                     fx: FXSettings([.eqBass: -2, .eqPresence: 3, .eqTreble: 5])),
        StudioPreset(name: "Spiritual", summary: "Calm, slower and warm, with a gentle hall reverb and a soft chorus.",
                     fx: FXSettings([.speed: 85, .reverbRoom: 3, .reverbMix: 20, .chorus: 20, .eqLowMid: 3, .eqBass: 2,
                                     .eqTreble: -1])),
    ]
}

/// What a "voice from a recording" was made from. The audio itself is not kept.
public struct RecordingMatchInfo: Codable, Equatable {
    public var source: String          // "Recorded in the app" or the imported file name
    public var seconds: Double
    public var pitchHz: Double
    public var brightnessHz: Double
    public var consentConfirmed: Bool
    public var consentDate: Date

    public init(source: String, seconds: Double, pitchHz: Double, brightnessHz: Double,
                consentConfirmed: Bool, consentDate: Date) {
        self.source = source; self.seconds = seconds; self.pitchHz = pitchHz
        self.brightnessHz = brightnessHz; self.consentConfirmed = consentConfirmed; self.consentDate = consentDate
    }
}

public struct StudioVoice: Codable, Equatable, Identifiable {
    public enum Kind: String, Codable { case effects, recording, neural }

    /// baseVoiceID for "None": no base voice, effects on plain built-in speech.
    public static let noBase = "none"

    public var id: String
    public var name: String
    public var baseVoiceID: String
    public var fx: FXSettings
    public var kind: Kind
    public var recording: RecordingMatchInfo?
    /// Consent-gated tone profile. The profile is optional so old Studio JSON remains valid.
    public var neuralProfile: NeuralVoiceProfile?
    public var created: Date
    public var modified: Date

    public init(id: String = StudioStore.newID(), name: String, baseVoiceID: String, fx: FXSettings = FXSettings(),
                kind: Kind = .effects, recording: RecordingMatchInfo? = nil,
                neuralProfile: NeuralVoiceProfile? = nil, created: Date = Date()) {
        self.id = id; self.name = name; self.baseVoiceID = baseVoiceID; self.fx = fx
        self.kind = kind; self.recording = recording; self.neuralProfile = neuralProfile
        self.created = created; self.modified = created
    }

    enum CodingKeys: String, CodingKey { case id, name, baseVoiceID, fx, kind, recording, neuralProfile, created, modified }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Studio voice"
        let base = try c.decodeIfPresent(String.self, forKey: .baseVoiceID) ?? ""
        baseVoiceID = base.isEmpty ? StudioVoice.noBase : base
        fx = (try? c.decodeIfPresent(FXSettings.self, forKey: .fx)) ?? FXSettings()
        kind = (try? c.decodeIfPresent(Kind.self, forKey: .kind)) ?? .effects
        recording = try? c.decodeIfPresent(RecordingMatchInfo.self, forKey: .recording)
        neuralProfile = try? c.decodeIfPresent(NeuralVoiceProfile.self, forKey: .neuralProfile)
        created = (try? c.decodeIfPresent(Date.self, forKey: .created)) ?? Date(timeIntervalSince1970: 0)
        modified = (try? c.decodeIfPresent(Date.self, forKey: .modified)) ?? created
    }
}

/// Saved Voice Studio voices, in one JSON file shared with the VoiceOver extension
/// through the App Group (falls back to the app's own folder if the group is missing).
public final class StudioStore {
    public static let idPrefix = "nz.charlie.joybringervoices.voice.studio-"
    public static let appGroup = "group.nz.charlie.joybringervoices"

    /// The folder used when no App Group is available (only this process can see it).
    public static var privateDirectory: URL {
        let fm = FileManager.default
        return (fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory)
            .appendingPathComponent("VoiceStudio")
    }

    /// The App Group's id, when the app and the VoiceOver extension really share storage.
    public static let sharedGroupID: String? = AppGroup.current?.id

    public static let shared: StudioStore = {
        if let group = AppGroup.current {
            return StudioStore(directory: group.url.appendingPathComponent("VoiceStudio"), shared: true)
        }
        return StudioStore(directory: privateDirectory, shared: false)
    }()

    /// Voices saved by 1.4.0 in the app's private folder (used when the shared group could not be
    /// found) are merged into the shared store, so nothing the user made is lost. Voices already
    /// in the shared store win. Returns how many voices were moved over.
    @discardableResult
    public func migrateLegacy(from directory: URL = StudioStore.privateDirectory) -> Int {
        guard usingSharedContainer else { return 0 }
        let legacy = StudioStore(directory: directory, shared: false)
        guard legacy.fileURL != fileURL else { return 0 }
        let old = legacy.load()
        guard !old.isEmpty else { return 0 }
        var all = load()
        let known = Set(all.map { $0.id })
        var moved = 0
        for v in old where !known.contains(v.id) {
            var v = v
            v.name = uniqueName(v.name, reserved: Set(all.map { $0.name }))
            all.append(v)
            moved += 1
        }
        if moved > 0, (try? save(all)) == nil { return 0 }
        return moved
    }

    public let fileURL: URL
    /// True when VoiceOver (the extension) can see these voices.
    public let usingSharedContainer: Bool
    private let lock = NSLock()
    private var cache: [StudioVoice] = []
    private var cacheDate: Date?

    public let statusURL: URL

    public init(directory: URL, shared: Bool = true) {
        fileURL = directory.appendingPathComponent("voices.json")
        statusURL = directory.appendingPathComponent("extension-status.json")
        usingSharedContainer = shared
    }

    public static func newID() -> String { idPrefix + UUID().uuidString.lowercased() }
    public static func isStudioID(_ id: String) -> Bool { id.hasPrefix(idPrefix) }

    struct FileFormat: Codable { var version: Int; var voices: [StudioVoice] }

    /// All saved voices, sorted by name. Re-reads the file only when it changed.
    public func load() -> [StudioVoice] {
        lock.lock(); defer { lock.unlock() }
        let mod = (try? FileManager.default.attributesOfItem(atPath: fileURL.path))?[.modificationDate] as? Date
        if let mod, mod == cacheDate { return cache }
        guard let mod, let data = try? Data(contentsOf: fileURL),
              let file = try? JSONDecoder.studio.decode(FileFormat.self, from: data) else {
            cache = []; cacheDate = mod
            return []
        }
        cache = file.voices.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        cacheDate = mod
        return cache
    }

    public func voice(id: String) -> StudioVoice? { load().first { $0.id == id } }

    public func save(_ voices: [StudioVoice]) throws {
        lock.lock(); defer { lock.unlock() }
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder.studio.encode(FileFormat(version: 2, voices: voices))
        try data.write(to: fileURL, options: .atomic)
        cacheDate = nil
    }

    /// Add or replace a voice (matched by id).
    public func upsert(_ voice: StudioVoice) throws {
        var all = load()
        var v = voice
        v.modified = Date()
        if let i = all.firstIndex(where: { $0.id == v.id }) { all[i] = v } else { all.append(v) }
        try save(all)
    }

    public func delete(id: String) throws {
        try save(load().filter { $0.id != id })
    }

    public func rename(id: String, to name: String) throws {
        guard var v = voice(id: id) else { return }
        v.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        try upsert(v)
    }

    @discardableResult
    public func duplicate(id: String) throws -> StudioVoice? {
        guard let v = voice(id: id) else { return nil }
        var copy = v
        copy.id = Self.newID()
        copy.name = uniqueName("\(v.name) copy")
        copy.created = Date()
        try upsert(copy)
        return copy
    }

    /// "Cave", then "Cave 2", "Cave 3" and so on, ignoring case. A voice may keep its own name (excluding id).
    public func uniqueName(_ wanted: String, excluding id: String? = nil, reserved: Set<String> = []) -> String {
        let trimmed = wanted.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = trimmed.isEmpty ? "Studio voice" : trimmed
        var taken = Set(load().filter { $0.id != id }.map { $0.name.lowercased() })
        taken.formUnion(reserved.map { $0.lowercased() })
        if !taken.contains(base.lowercased()) { return base }
        var n = 2
        while taken.contains("\(base) \(n)".lowercased()) { n += 1 }
        return "\(base) \(n)"
    }
}

/// What the VoiceOver extension last did, written by the extension and shown in the app so
/// "Studio voices don't work" can be told apart from "VoiceOver can't see them".
public struct StudioDiagnostics: Codable, Equatable {
    public var listedAt: Date?
    public var listedBuiltIn = 0
    public var listedStudio = 0
    public var listedStudioNames: [String] = []
    public var spokeAt: Date?
    public var spokeVoiceName: String?
    public var spokeIsStudio = false
    public var spokeFoundInStore = false
    public var spokeBase: String?
    public var spokeEffectsOn = false
    public var spokeNote: String?
    public init() {}
}

extension StudioStore {
    public func diagnostics() -> StudioDiagnostics? {
        guard let data = try? Data(contentsOf: statusURL) else { return nil }
        return try? JSONDecoder.studio.decode(StudioDiagnostics.self, from: data)
    }

    /// Called by the extension. Failures are ignored: diagnostics must never get in the way of speech.
    public func updateDiagnostics(_ change: (inout StudioDiagnostics) -> Void) {
        guard usingSharedContainer else { return }
        var d = diagnostics() ?? StudioDiagnostics()
        change(&d)
        try? FileManager.default.createDirectory(at: statusURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder.studio.encode(d) { try? data.write(to: statusURL, options: .atomic) }
    }
}

extension JSONEncoder {
    static var studio: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }
}

extension JSONDecoder {
    static var studio: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
