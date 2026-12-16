// JoyBringer Voices
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation

public enum VoiceEngine: Equatable {
    /// eSpeak NG voice name, for example "en-NZ+klatt6".
    case espeak(String)
    /// Built-in Flite voice: kal, kal16, awb, rms, slt.
    case flite(String)
    /// Kokoro-82M neural voice: style file name, and the eSpeak NG voice used to make phonemes.
    case kokoro(String, String)
    /// RHVoice voice name.
    case rhvoice(String)
    /// Piper-format VITS voice (en_GB-vctk-medium): speaker id and eSpeak voice for phonemes.
    case piper(Int, String)
    /// Consent-gated tone-colour conversion. The associated Piper voice is the safe fallback
    /// until a licensed converter model is bundled and validated on the target device.
    case neural(NeuralVoiceProfile, Int, String)
    /// Native Software Automatic Mouth preset.
    case sam(String)
    /// SVOX Pico language code, for example "en-GB".
    case pico(String)
}

public enum VoiceTrick: Equatable {
    case none
    case spoonerbot
    case backwardsSpelled
    case backwardsSound
}

public enum VoiceGroup: String, CaseIterable {
    case studio = "Voice Studio voices"
    case featured = "JoyBringer voices"
    case kiwi = "Kiwi human-sounding voices"
    case retro = "BoopBot retro robot voices"
    case sam = "SAM voices"
    case neural = "Kokoro neural voices"
    case rhvoice = "RHVoice voices"
    case flite = "Flite voices"
    case accents = "eSpeak NG English accents"
    case variants = "eSpeak NG voice variants"
    /// Added in 1.4.2 after every older group, so nothing before it moves.
    case studioPresets = "Voice Studio presets"
    /// Added in 1.4.3 after every older group, so nothing before it moves.
    case feelings = "Feelings"
    /// Added after every older group, so nothing before it moves.
    case pico = "Pico voices"
}

public struct JBVVoice: Identifiable, Equatable {
    public let id: String
    public let name: String
    public let engine: VoiceEngine
    public var trick: VoiceTrick = .none
    public var group: VoiceGroup
    public var isFemale = false
    public var languages: [String] = VoiceCatalog.englishNZ
    /// Speed multiplier applied on top of VoiceOver's rate.
    public var rate: Double = 1.0
    /// eSpeak pitch 0...100 (50 = the voice's own pitch).
    public var pitch: Int = 50
    /// eSpeak pitch range 0...100.
    public var range: Int = 50
    /// eSpeak gap between words, in 10 ms units.
    public var wordGap: Int = 0
    public var summary: String = ""
    /// Retro effect: sample-and-hold rate in Hz (0 = off), bit depth (0 = off) and gain percent.
    public var crushHz: Int = 0
    public var crushBits: Int = 0
    public var crushGain: Int = 100
    /// Set for Voice Studio voices: the saved effects mix.
    public var studio: StudioVoice? = nil
}

public enum VoiceCatalog {
    public static let prefix = "nz.charlie.joybringervoices.voice."
    public static let nvspNZ = prefix + "nvsp-nz"
    public static let englishNZ = ["en-NZ", "en-AU", "en-GB", "en-US", "en-IE", "en-ZA", "en-IN", "en"]
    public static let englishUS = ["en-US", "en-NZ", "en-AU", "en-GB", "en"]

    public static let all: [JBVVoice] = build()
    private static let byID: [String: JBVVoice] = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

    /// Any voice, including saved Voice Studio voices.
    public static func voice(id: String) -> JBVVoice {
        if StudioStore.isStudioID(id), let s = StudioSource.voice(id: id) { return resolve(s) }
        return builtIn(id: id)
    }

    /// Built-in voices only (Studio voices never use another Studio voice as a base).
    /// "None" gives the plain voice below.
    public static func builtIn(id: String) -> JBVVoice {
        if id == StudioVoice.noBase { return plainBase }
        return byID[id] ?? all[0]
    }

    /// True for built-in voices and for "None", the choices a Studio voice can be based on.
    public static func isBuiltIn(_ id: String) -> Bool { id == StudioVoice.noBase || byID[id] != nil }

    /// "None" as a base: plain eSpeak NG New Zealand English with no character of its own
    /// (no trick, no preset pitch, range or speed), so the effects are all you hear.
    /// It is not listed anywhere; only Studio voices use it.
    public static let plainBase = JBVVoice(id: StudioVoice.noBase, name: "None (plain speech, effects only)",
                                           engine: .espeak("en-NZ"), group: .studio,
                                           summary: "No base voice: plain built-in speech with only your effects.")

    public static func voices(in group: VoiceGroup) -> [JBVVoice] {
        group == .studio ? studioVoices : all.filter { $0.group == group }
    }

    private static func build() -> [JBVVoice] {
        var list: [JBVVoice] = [
            JBVVoice(id: nvspNZ, name: "NV Speech Player New Zealand",
                     engine: .espeak("en-NZ+jbv-nvsp-nz"), group: .featured,
                     summary: "NV Speech Player Klatt synthesiser driven by eSpeak NG New Zealand English."),
            JBVVoice(id: prefix + "espeak-nz", name: "eSpeak NG New Zealand",
                     engine: .espeak("en-NZ"), group: .featured,
                     summary: "eSpeak NG with Kiwi vowels and te reo Māori place names."),
            JBVVoice(id: prefix + "starship-captain", name: "Starship Captain",
                     engine: .espeak("en-NZ+jbv-captain"), group: .featured,
                     rate: 0.92, range: 40, wordGap: 1,
                     summary: "An original calm, low command voice. It does not imitate any real actor."),
            JBVVoice(id: prefix + "goldnote", name: "GoldNote (original eSpeak NG design)",
                     engine: .espeak("en-GB-x-rp+klatt6"), group: .featured,
                     rate: 1.03, pitch: 45, range: 34, wordGap: 1,
                     summary: "An original clear, bright, commercial-synth voice design around eSpeak NG Klatt synthesis. Inspired by the requested KeyNote Gold character, but it does not contain or imitate proprietary KeyNote Gold voice data."),
            JBVVoice(id: prefix + "klingon", name: "Klingon Warrior",
                     engine: .espeak("piqd+jbv-klingon"), group: .featured,
                     rate: 0.95, range: 70,
                     summary: "eSpeak NG Klingon pronunciation rules with an original gruff preset."),
            JBVVoice(id: prefix + "spoonerbot", name: "Spoonerbot",
                     engine: .espeak("en-NZ+jbv-spoonerbot"), trick: .spoonerbot, group: .featured,
                     summary: "Swaps the first sounds of word pairs: Settings heading becomes Hettings seading. Turn it on or off in the app."),
            JBVVoice(id: prefix + "backwards-spelled", name: "Backwards Spelled",
                     engine: .espeak("en-NZ"), trick: .backwardsSpelled, group: .featured,
                     summary: "Reads every word with its letters reversed: Charlie becomes eilrahc."),
            JBVVoice(id: prefix + "backwards-sound", name: "Backwards Sound",
                     engine: .espeak("en-NZ"), trick: .backwardsSound, group: .featured,
                     summary: "Speaks, then plays the sound in reverse, by phrase or by word."),
        ]

        list += kiwiVoices()

        list += [
            JBVVoice(id: prefix + "boopbot-retro-robot", name: "BoopBot Retro Robot",
                     engine: .espeak("en-NZ+jbv-retro-robot"), group: .retro,
                     rate: 0.95, wordGap: 1,
                     summary: "An original 1980s-style monotone robot. Flat pitch, crunchy 8-bit sound.",
                     crushHz: 11025, crushBits: 8, crushGain: 130),
            JBVVoice(id: prefix + "boopbot-arcade-announcer", name: "BoopBot Arcade Announcer",
                     engine: .espeak("en-NZ+jbv-retro-arcade"), group: .retro,
                     rate: 1.0,
                     summary: "An original punchy arcade-cabinet announcer with a little echo.",
                     crushHz: 8000, crushBits: 7, crushGain: 150),
            JBVVoice(id: prefix + "boopbot-pocket-computer", name: "BoopBot Pocket Computer",
                     engine: .espeak("en-NZ+jbv-retro-pocket"), group: .retro,
                     rate: 1.05,
                     summary: "An original small, high, beepy home-computer voice. Very low-fi.",
                     crushHz: 6000, crushBits: 5, crushGain: 120),
        ]

        list += samVoices()
        list += picoVoices()
        list += kokoroVoices()
        list += rhvoiceVoices()

        list += [
            JBVVoice(id: prefix + "flite-kal16", name: "Flite Kal", engine: .flite("kal16"), group: .flite,
                     languages: englishUS, summary: "American male diphone voice, 16 kHz."),
            JBVVoice(id: prefix + "flite-kal", name: "Flite Kal Classic", engine: .flite("kal"), group: .flite,
                     languages: englishUS, summary: "American male diphone voice, 8 kHz, the original Festival kal voice."),
            JBVVoice(id: prefix + "flite-awb", name: "Flite AWB", engine: .flite("awb"), group: .flite,
                     languages: englishUS, summary: "Scottish male voice from the CMU ARCTIC database."),
            JBVVoice(id: prefix + "flite-rms", name: "Flite RMS", engine: .flite("rms"), group: .flite,
                     languages: englishUS, summary: "American male voice from the CMU ARCTIC database."),
            JBVVoice(id: prefix + "flite-slt", name: "Flite SLT", engine: .flite("slt"), group: .flite,
                     isFemale: true, languages: englishUS, summary: "American female voice from the CMU ARCTIC database."),
        ]

        let accents: [(String, String)] = [
            ("en", "British English"), ("en-GB-x-rp", "Received Pronunciation"),
            ("en-GB-scotland", "Scottish"), ("en-GB-x-gbclan", "Lancashire"),
            ("en-GB-x-gbcwmd", "West Midlands"), ("en-US", "American"),
            ("en-US-nyc", "New York City"), ("en-029", "Caribbean"),
        ]
        for (code, label) in accents {
            list.append(JBVVoice(id: prefix + "accent-" + safe(code), name: "eSpeak NG \(label)",
                                 engine: .espeak(code), group: .accents,
                                 summary: "eSpeak NG English, \(label) accent."))
        }

        for v in variantFiles() {
            list.append(JBVVoice(id: prefix + "variant-" + safe(v.file), name: "eSpeak NG \(v.name)",
                                 engine: .espeak("en-NZ+" + v.file), group: .variants,
                                 isFemale: v.female,
                                 summary: "eSpeak NG variant \(v.file), New Zealand English."))
        }
        list += studioPresetVoices(from: list)
        list += feelingVoices(from: list)
        return list
    }

    private static func samVoices() -> [JBVVoice] {
        let presets: [(String, String, String)] = [
            ("sam", "SAM Classic", "The classic Software Automatic Mouth preset."),
            ("elf", "SAM Elf", "A brighter, lighter SAM preset."),
            ("little_robot", "SAM Little Robot", "A slower, heavier robotic SAM preset."),
            ("stuffy_guy", "SAM Stuffy Guy", "A compact, nasal SAM preset."),
            ("little_old_lady", "SAM Little Old Lady", "A higher, older-character SAM preset."),
            ("extra_terrestrial", "SAM Extra-Terrestrial", "An unusual alien-like SAM preset."),
        ]
        return presets.map { tag, name, summary in
            JBVVoice(id: prefix + "sam-" + tag, name: name, engine: .sam(tag), group: .sam,
                     languages: englishUS, summary: summary + " Native 22050 Hz SAM renderer; not a VoiceOver replacement.")
        }
    }

    /// SVOX Pico voices (Apache-2.0). Listed only when lingware is bundled.
    static func picoVoices() -> [JBVVoice] {
        guard EngineResources.picoDataURL != nil else { return [] }
        let table: [(String, String, [String])] = [
            ("en-GB", "British English", britishEnglish),
            ("en-US", "American English", englishUS),
            ("de-DE", "German", ["de-DE", "de"]),
            ("es-ES", "Spanish", ["es-ES", "es"]),
            ("fr-FR", "French", ["fr-FR", "fr"]),
            ("it-IT", "Italian", ["it-IT", "it"]),
        ]
        return table.map { (code, label, langs) in
            JBVVoice(id: prefix + "pico-" + code.lowercased(), name: "Pico \(label)",
                     engine: .pico(code), group: .pico, languages: langs,
                     summary: "SVOX Pico \(label), the classic early-Android voice. Clear, instant, slightly monotone.")
        }
    }

    /// Prefix for the ready-made Studio preset voices. Unlike saved Studio voices ("studio-<uuid>"),
    /// everything about them is in the app itself, so VoiceOver can use them in any install,
    /// even without shared storage.
    public static let presetPrefix = prefix + "studiopreset-"

    static func presetID(_ preset: StudioPreset, baseTag: String) -> String {
        presetPrefix + preset.name.lowercased().replacingOccurrences(of: " ", with: "-") + "-" + baseTag
    }

    /// Every Voice Studio preset on the Kiwi female and Kiwi Bloke voices
    /// (NV Speech Player New Zealand if the Kiwi voices aren't in this build).
    private static func studioPresetVoices(from list: [JBVVoice]) -> [JBVVoice] {
        let wanted: [(id: String, tag: String, label: String)] = [
            (kiwiFemale, "kiwi", "Kiwi"),
            (prefix + "kiwi-bloke-p374", "kiwi-bloke", "Kiwi Bloke"),
        ]
        var bases = wanted.compactMap { w in list.first { $0.id == w.id }.map { (voice: $0, tag: w.tag, label: w.label) } }
        if bases.isEmpty, let nv = list.first(where: { $0.id == nvspNZ }) { bases = [(nv, "nvsp", "NV Speech Player")] }
        var out: [JBVVoice] = []
        for b in bases {
            for p in StudioPreset.all {
                let id = presetID(p, baseTag: b.tag)
                let name = "Studio \(p.name) (\(b.label))"
                let s = StudioVoice(id: id, name: name, baseVoiceID: b.voice.id, fx: p.fx)
                let base = b.voice
                out.append(JBVVoice(id: id, name: name, engine: base.engine, trick: base.trick, group: .studioPresets,
                                    isFemale: base.isFemale, languages: base.languages,
                                    rate: base.rate * p.fx.speedMultiplier, pitch: base.pitch, range: base.range,
                                    wordGap: base.wordGap,
                                    summary: "Ready-made Voice Studio preset on \(base.name). \(p.summary) Works in VoiceOver in every install.",
                                    crushHz: base.crushHz, crushBits: base.crushBits, crushGain: base.crushGain,
                                    studio: s))
            }
        }
        return out
    }

    public static let kiwiFemale = prefix + "kiwi-p335"

    /// Kiwi voices from Piper en_GB-vctk-medium (CC BY 4.0). Listed only when the model is bundled.
    static func kiwiVoices() -> [JBVVoice] {
        guard EngineResources.piperModelURL != nil else { return [] }
        let female = VoiceEngine.piper(42, "en-GB-x-rp")   // VCTK p335, New Zealand English, female
        let male = VoiceEngine.piper(25, "en-GB-x-rp")     // VCTK p374, Australian English, male
        return [
            JBVVoice(id: kiwiFemale, name: "Kiwi (NZ English, female)", engine: female, group: .kiwi,
                     isFemale: true,
                     summary: "A human-sounding New Zealand woman (VCTK speaker p335) from the Piper en_GB-vctk-medium voice, CC BY 4.0. Māori words use Māori pronunciation."),
            JBVVoice(id: prefix + "kiwi-bloke-p374", name: "Kiwi Bloke (male)", engine: male, group: .kiwi,
                     summary: "A human-sounding male voice (VCTK speaker p374, Australian English, the closest male accent in the corpus). Same Piper voice, CC BY 4.0."),
            JBVVoice(id: prefix + "kiwi-spoonerbot-female", name: "Spoonerbot Female (Kiwi)", engine: female,
                     trick: .spoonerbot, group: .kiwi, isFemale: true,
                     summary: "The Kiwi voice swapping first sounds of word pairs: Settings heading becomes Hettings seading. On or off in the app."),
            JBVVoice(id: prefix + "kiwi-spoonerbot-male", name: "Spoonerbot Male (Kiwi Bloke)", engine: male,
                     trick: .spoonerbot, group: .kiwi,
                     summary: "The Kiwi Bloke voice swapping first sounds of word pairs. On or off in the app."),
            JBVVoice(id: prefix + "kiwi-backwards-spelled-female", name: "Backwards Spelled Female (Kiwi)", engine: female,
                     trick: .backwardsSpelled, group: .kiwi, isFemale: true,
                     summary: "The Kiwi voice reading every word with its letters reversed: Charlie becomes eilrahc."),
            JBVVoice(id: prefix + "kiwi-backwards-spelled-male", name: "Backwards Spelled Male (Kiwi Bloke)", engine: male,
                     trick: .backwardsSpelled, group: .kiwi,
                     summary: "The Kiwi Bloke voice reading every word with its letters reversed."),
            JBVVoice(id: prefix + "kiwi-backwards-sound-female", name: "Backwards Sound Female (Kiwi)", engine: female,
                     trick: .backwardsSound, group: .kiwi, isFemale: true,
                     summary: "The Kiwi voice played in reverse, by phrase or by word (setting in the app)."),
            JBVVoice(id: prefix + "kiwi-backwards-sound-male", name: "Backwards Sound Male (Kiwi Bloke)", engine: male,
                     trick: .backwardsSound, group: .kiwi,
                     summary: "The Kiwi Bloke voice played in reverse, by phrase or by word."),
        ]
    }

    static let britishEnglish = ["en-GB", "en-NZ", "en-AU", "en-IE", "en-ZA", "en-IN", "en"]

    /// Kokoro-82M voices (Apache-2.0). Listed only when the model is in the build
    /// (JB_ENABLE_KOKORO=1). The default 1.2.0 IPA does not include the model.
    static func kokoroVoices() -> [JBVVoice] {
        guard EngineResources.kokoroModelURL != nil else { return [] }
        let table: [(String, String, String, Bool)] = [
            ("af_heart", "Heart", "American", true), ("af_alloy", "Alloy", "American", true),
            ("af_aoede", "Aoede", "American", true), ("af_bella", "Bella", "American", true),
            ("af_jessica", "Jessica", "American", true), ("af_kore", "Kore", "American", true),
            ("af_nicole", "Nicole", "American", true), ("af_nova", "Nova", "American", true),
            ("af_river", "River", "American", true), ("af_sarah", "Sarah", "American", true),
            ("af_sky", "Sky", "American", true),
            ("am_adam", "Adam", "American", false), ("am_echo", "Echo", "American", false),
            ("am_eric", "Eric", "American", false), ("am_fenrir", "Fenrir", "American", false),
            ("am_liam", "Liam", "American", false), ("am_michael", "Michael", "American", false),
            ("am_onyx", "Onyx", "American", false), ("am_puck", "Puck", "American", false),
            ("am_santa", "Santa", "American", false),
            ("bf_alice", "Alice", "British", true), ("bf_emma", "Emma", "British", true),
            ("bf_isabella", "Isabella", "British", true), ("bf_lily", "Lily", "British", true),
            ("bm_daniel", "Daniel", "British", false), ("bm_fable", "Fable", "British", false),
            ("bm_george", "George", "British", false), ("bm_lewis", "Lewis", "British", false),
        ]
        return table.map { (file, name, accent, female) in
            let british = accent == "British"
            return JBVVoice(id: prefix + "kokoro-" + file, name: "Kokoro \(name) (\(accent))",
                            engine: .kokoro(file, british ? "en-GB-x-rp" : "en-US"), group: .neural,
                            isFemale: female, languages: british ? britishEnglish : englishUS,
                            summary: "Kokoro-82M neural voice, \(accent) English, \(female ? "female" : "male"). Runs on this device. A little slower to start than the other voices.")
        }
    }

    /// RHVoice voices whose licence allows redistribution. Listed only when bundled.
    static func rhvoiceVoices() -> [JBVVoice] {
        guard EngineResources.rhvoiceDataURL != nil else { return [] }
        let table: [(String, String, String, Bool, [String])] = RHVoiceList.voices
        return table.map { (id, name, accent, female, langs) in
            JBVVoice(id: prefix + "rhvoice-" + id.lowercased(), name: "RHVoice \(name) (\(accent))",
                     engine: .rhvoice(name), group: .rhvoice, isFemale: female, languages: langs,
                     summary: "RHVoice \(name), \(accent) English.")
        }
    }

    static func safe(_ s: String) -> String {
        String(s.map { $0.isLetter || $0.isNumber ? $0 : "_" })
    }

    struct VariantFile { let file: String; let name: String; let female: Bool }

    /// Every eSpeak NG variant shipped in espeak-ng-data/voices/!v, except our own presets.
    static func variantFiles() -> [VariantFile] {
        guard let dir = EngineResources.espeakDataURL?.appendingPathComponent("voices/!v"),
              let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return [] }
        var out: [VariantFile] = []
        for file in files where !file.hasPrefix("jbv-") && !file.hasPrefix(".") {
            var name = file
            var female = false
            let url = dir.appendingPathComponent(file)
            if let text = (try? String(contentsOf: url, encoding: .utf8)) ?? (try? String(contentsOf: url, encoding: .isoLatin1)) {
                for line in text.split(whereSeparator: \.isNewline) {
                    let parts = line.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1)
                    guard parts.count == 2 else { continue }
                    if parts[0] == "name" { name = String(parts[1]).trimmingCharacters(in: .whitespaces) }
                    if parts[0] == "gender" { female = parts[1].lowercased().hasPrefix("female") }
                }
            }
            if name.isEmpty { name = file }
            out.append(VariantFile(file: file, name: name, female: female))
        }
        // Make display names unique and sort them.
        var seen: [String: Int] = [:]
        out.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return out.map { v in
            let key = v.name.lowercased()
            seen[key, default: 0] += 1
            return seen[key]! > 1 ? VariantFile(file: v.file, name: "\(v.name) (\(v.file))", female: v.female) : v
        }
    }

    /// Prefix for the built-in Feelings voices (new in 1.4.3). Like the Studio presets,
    /// everything about them is in the app itself, so VoiceOver can use them in any install.
    public static let feelingPrefix = prefix + "feeling-"

    /// The eight Feelings, each on Kiwi and on Kiwi Bloke
    /// (NV Speech Player New Zealand if the Kiwi voices aren't in this build).
    private static func feelingVoices(from list: [JBVVoice]) -> [JBVVoice] {
        let wanted: [(id: String, tag: String, label: String)] = [
            (kiwiFemale, "kiwi", "Kiwi"),
            (prefix + "kiwi-bloke-p374", "kiwi-bloke", "Kiwi Bloke"),
        ]
        var bases = wanted.compactMap { w in list.first { $0.id == w.id }.map { (voice: $0, tag: w.tag, label: w.label) } }
        if bases.isEmpty, let nv = list.first(where: { $0.id == nvspNZ }) { bases = [(nv, "nvsp", "NV Speech Player")] }
        var out: [JBVVoice] = []
        for b in bases {
            for f in StudioPreset.feelings {
                let slug = f.name.lowercased().replacingOccurrences(of: " ", with: "-")
                let id = feelingPrefix + slug + "-" + b.tag
                let name = "Feeling \(f.name) (\(b.label))"
                let s = StudioVoice(id: id, name: name, baseVoiceID: b.voice.id, fx: f.fx)
                let base = b.voice
                out.append(JBVVoice(id: id, name: name, engine: base.engine, trick: base.trick, group: .feelings,
                                    isFemale: base.isFemale, languages: base.languages,
                                    rate: base.rate * f.fx.speedMultiplier, pitch: base.pitch, range: base.range,
                                    wordGap: base.wordGap,
                                    summary: "\(f.summary) On \(base.name). Works in VoiceOver in every install.",
                                    crushHz: base.crushHz, crushBits: base.crushBits, crushGain: base.crushGain,
                                    studio: s))
            }
        }
        return out
    }
}
