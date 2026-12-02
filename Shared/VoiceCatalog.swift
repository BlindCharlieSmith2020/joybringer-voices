// JoyBringer Voices
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation

public enum VoiceEngine: Equatable {
    /// eSpeak NG voice name, for example "en-NZ+klatt6".
    case espeak(String)
    /// Built-in Flite voice: kal, kal16, awb, rms, slt.
    case flite(String)
}

public enum VoiceTrick: Equatable {
    case none
    case spoonerbot
    case backwardsSpelled
    case backwardsSound
}

public enum VoiceGroup: String, CaseIterable {
    case featured = "JoyBringer voices"
    case flite = "Flite voices"
    case accents = "eSpeak NG English accents"
    case variants = "eSpeak NG voice variants"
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
}

public enum VoiceCatalog {
    public static let prefix = "nz.charlie.joybringervoices.voice."
    public static let nvspNZ = prefix + "nvsp-nz"
    public static let englishNZ = ["en-NZ", "en-AU", "en-GB", "en-US", "en-IE", "en-ZA", "en-IN", "en"]
    public static let englishUS = ["en-US", "en-NZ", "en-AU", "en-GB", "en"]

    public static let all: [JBVVoice] = build()
    private static let byID: [String: JBVVoice] = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

    public static func voice(id: String) -> JBVVoice {
        byID[id] ?? all[0]
    }

    public static func voices(in group: VoiceGroup) -> [JBVVoice] {
        all.filter { $0.group == group }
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
        return list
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
            if let text = try? String(contentsOf: dir.appendingPathComponent(file), encoding: .utf8)
                ?? String(contentsOf: dir.appendingPathComponent(file), encoding: .isoLatin1) {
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
}
