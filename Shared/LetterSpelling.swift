// JoyBringer Voices
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation

/// Expands letters into spoken English letter names for the deliberately
/// over-literal pronunciation mode. Non-letter characters remain in place.
public enum LetterSpelling {
    private static let names: [Character: String] = [
        "A": "ay", "B": "bee", "C": "see", "D": "dee", "E": "ee",
        "F": "ef", "G": "gee", "H": "aitch", "I": "eye", "J": "jay",
        "K": "kay", "L": "el", "M": "em", "N": "en", "O": "oh",
        "P": "pee", "Q": "cue", "R": "ar", "S": "ess", "T": "tee",
        "U": "you", "V": "vee", "W": "double you", "X": "ex", "Y": "why",
        "Z": "zee"
    ]

    /// Spell every Latin letter in `text`, including letters that would be
    /// silent under ordinary pronunciation. Accents are reduced to their base
    /// Latin letter (for example, ā becomes "ay"). Punctuation, digits and
    /// whitespace are retained, with spaces inserted between spoken letters.
    public static func expand(_ text: String) -> String {
        var result = ""

        for character in text {
            let string = String(character)
            let folded = string.folding(options: [.diacriticInsensitive, .widthInsensitive],
                                        locale: Locale(identifier: "en_US_POSIX"))
            let upper = folded.uppercased()
            if let base = upper.first, let name = names[base], upper.count == 1 {
                if !result.isEmpty && !result.hasSuffix(" ") {
                    result.append(" ")
                }
                result.append(name)
            } else if character.isWhitespace {
                result = result.trimmingCharacters(in: .whitespaces)
                result.append(string)
            } else if character.isNumber {
                if !result.isEmpty && !result.hasSuffix(" ") {
                    result.append(" ")
                }
                result.append(string)
            } else {
                result = result.trimmingCharacters(in: .whitespaces)
                result.append(string)
            }
        }

        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Expands letters into their *sounds* rather than their names, so "cat"
/// becomes "cuh a tuh". Two flavours, switchable in Settings:
///
/// - every letter: each letter gets its own sound, including silent ones
///   ("cake" → "cuh a kuh eh", "ship" → "suh huh ih puh").
/// - natural: letter groups that make one sound stay together and silent
///   letters stay quiet ("cake" → "cuh ay kuh", "ship" → "shih ih puh"
///   rendered as "shuh ih puh" so engines voice the digraph).
///
/// The output is respelled English, so every JoyBringer engine (eSpeak NG,
/// Flite, RHVoice, Piper, SAM…) can speak it without phoneme input.
public enum LetterSounds {
    /// Short letter sounds, respelled so a TTS engine voices them.
    private static let sounds: [Character: String] = [
        "A": "a", "B": "buh", "C": "cuh", "D": "duh", "E": "eh",
        "F": "fuh", "G": "guh", "H": "huh", "I": "ih", "J": "juh",
        "K": "kuh", "L": "luh", "M": "muh", "N": "nuh", "O": "o",
        "P": "puh", "Q": "kwuh", "R": "ruh", "S": "suh", "T": "tuh",
        "U": "uh", "V": "vuh", "W": "wuh", "X": "ks", "Y": "yuh",
        "Z": "zuh"
    ]

    private static let longVowels: [Character: String] = [
        "A": "ay", "E": "ee", "I": "eye", "O": "oh", "U": "yoo"
    ]

    /// Two-letter groups that make one sound in natural mode.
    private static let digraphs: [String: String] = [
        "SH": "shuh", "CH": "chuh", "TH": "thuh", "PH": "fuh",
        "WH": "wuh", "CK": "kuh", "NG": "ng", "QU": "kwuh",
        "EE": "ee", "EA": "ee", "AI": "ay", "AY": "ay", "OA": "oh",
        "OO": "oo", "OU": "ow", "OI": "oy", "OY": "oy", "AU": "aw",
        "AW": "aw", "EW": "yoo", "UE": "yoo", "EI": "ay", "EY": "ay",
        "AR": "ar", "ER": "er", "IR": "er", "UR": "er", "OR": "or",
        "OW": "ow", "IE": "ee", "IGH": "eye", "KN": "nuh", "WR": "ruh",
        "GN": "nuh", "GH": "guh", "MB": "muh", "TCH": "chuh", "DGE": "juh"
    ]

    public static func expand(_ text: String, natural: Bool) -> String {
        var result = ""
        var word: [Character] = []

        func flushWord() {
            guard !word.isEmpty else { return }
            let spoken = natural ? naturalSounds(word) : word.compactMap { sounds[$0] }
            if !result.isEmpty && !result.hasSuffix(" ") { result.append(" ") }
            result += spoken.joined(separator: " ")
            word = []
        }

        for character in text {
            let folded = String(character).folding(
                options: [.diacriticInsensitive, .widthInsensitive],
                locale: Locale(identifier: "en_US_POSIX")).uppercased()
            if folded.count == 1, let base = folded.first, sounds[base] != nil {
                word.append(base)
            } else if character.isWhitespace {
                flushWord()
                result = result.trimmingCharacters(in: .whitespaces)
                result.append(character)
            } else if character.isNumber {
                flushWord()
                if !result.isEmpty && !result.hasSuffix(" ") { result.append(" ") }
                result.append(character)
            } else {
                flushWord()
                result = result.trimmingCharacters(in: .whitespaces)
                result.append(character)
            }
        }
        flushWord()
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isVowel(_ c: Character) -> Bool { "AEIOU".contains(c) }

    /// Phonics-style sounds for one word (already folded to A–Z).
    private static func naturalSounds(_ word: [Character]) -> [String] {
        var letters = word
        var longVowelIndex: Int? = nil

        // Silent final e lengthens the vowel before the consonant: cake, bike.
        if letters.count > 2, letters.last == "E",
           !isVowel(letters[letters.count - 2]),
           letters.dropLast(2).contains(where: isVowel) {
            longVowelIndex = letters.count - 3
            letters.removeLast()
        }

        var out: [String] = []
        var i = 0
        while i < letters.count {
            // Longest group first: igh, tch, dge, then two-letter groups.
            var matched = false
            for length in [3, 2] where i + length <= letters.count {
                let group = String(letters[i..<(i + length)])
                if let sound = digraphs[group] {
                    // "gh" is silent inside words like knight/night (igh is
                    // matched first); keep it only at the start (ghost).
                    if group == "GH" && i > 0 {
                        i += length
                    } else {
                        out.append(sound)
                        i += length
                    }
                    matched = true
                    break
                }
            }
            if matched { continue }

            let c = letters[i]
            let next: Character? = i + 1 < letters.count ? letters[i + 1] : nil
            if i == longVowelIndex, let long = longVowels[c] {
                out.append(long)
            } else if c == "C", let next, "EIY".contains(next) {
                out.append("suh")            // soft c: city, cent
            } else if c == "G", let next, "EIY".contains(next) {
                out.append("juh")            // soft g: giant, gym
            } else if c == "Y" {
                if i == 0 { out.append("yuh") }
                else if i == letters.count - 1 { out.append("ee") }  // happy
                else { out.append("ih") }                            // gym
            } else if let sound = sounds[c] {
                out.append(sound)
            }
            i += 1
        }
        return out
    }
}

/// Respells whole words so that letters which are normally silent are
/// pronounced, while the word stays one recognisable word. Charlie's
/// examples (2026-12-15): "kknight", "doubbt", "kknocckk", "cowgh" — the
/// silent k, b and gh sounded, doubled letters sounded twice.
///
/// Interpretation implemented here (Charlie's ears are the final judge):
/// a silent consonant is voiced with a small "uh" where a cluster would
/// otherwise be unpronounceable, doubled consonants are sounded twice
/// ("hello" → "heluhlo"), and the respelling is a single pseudo-word the
/// engine reads as one word, not letter-by-letter:
///   knight → kuhnyguht   doubt → dowbuht
///   knock  → kuhnokkuh   cough → cowguh
///   cake   → caykeh      lamb  → lambuh
///
/// This is a rule-based respelling, not a pronunciation dictionary: common
/// silent-letter patterns are handled (kn/gn/wr/pn/ps, gh, -mb, -bt, -mn,
/// -stle/-sten, tch, dge, ck, wh, sc, silent final e, silent l in
/// walk/calm, and friends) plus a small exception list. Engines will
/// still differ in how they read the respellings, and unusual words may
/// come out oddly — that is inherent to respelling English.
public enum SilentLetters {
    /// Whole-word exceptions where the rules would mislead.
    private static let exceptions: [String: String] = [
        "THE": "thuh eh", "WHO": "wuh hoo", "WHOM": "wuh hoom",
        "WHOSE": "wuh hooz", "WHOLE": "wuh hole",
        "HOUR": "howuhr", "HONEST": "honuhest", "HEIR": "hayuhr",
        "COULD": "cowulduh", "WOULD": "woodulduh", "SHOULD": "shoodulduh",
        "THROUGH": "throoguh", "THOROUGH": "thuruhguh",
        "ISLAND": "yslanduh", "AISLE": "ysleh", "DEBRIS": "dehbrees",
        "WEDNESDAY": "weduhnesday", "ANSWER": "ansuwer",
        "SWORD": "suhword", "TWO": "tuhwoo", "QUEUE": "kyooeh",
        "TONGUE": "tungyooeh", "RECEIPT": "reseeptuh",
        "CHRISTMAS": "christuhmas", "HANDSOME": "handuhsomeh",
        "MUSCLE": "muskuhl", "SCIENCE": "suhsyenceh",
        "CONSCIENCE": "consuhsyenceh", "BUSINESS": "busuhynessuhs",
        // Charlie's spelling: "please would even sound funny, it should
        // be spelled pleez".
        "PLEASE": "pleez",
    ]

    public static func expand(_ text: String) -> String {
        var result = ""
        var word: [Character] = []
        var capitalised = false

        func flushWord() {
            guard !word.isEmpty else { return }
            var spoken = respell(word)
            if capitalised, let first = spoken.first {
                spoken = String(first).uppercased() + spoken.dropFirst()
            }
            if !result.isEmpty && !result.hasSuffix(" ") { result.append(" ") }
            result += spoken
            word = []
            capitalised = false
        }

        for character in text {
            let folded = String(character).folding(
                options: [.diacriticInsensitive, .widthInsensitive],
                locale: Locale(identifier: "en_US_POSIX")).uppercased()
            if folded.count == 1, let base = folded.first, base.isLetter, base.isASCII {
                if word.isEmpty { capitalised = character.isUppercase }
                word.append(base)
            } else if character.isWhitespace {
                flushWord()
                result = result.trimmingCharacters(in: .whitespaces)
                result.append(character)
            } else if character.isNumber {
                flushWord()
                if !result.isEmpty && !result.hasSuffix(" ") { result.append(" ") }
                result.append(character)
            } else {
                flushWord()
                result = result.trimmingCharacters(in: .whitespaces)
                result.append(character)
            }
        }
        flushWord()
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isVowel(_ c: Character) -> Bool { "AEIOU".contains(c) }

    /// Respell one word (already folded to A–Z).
    static func respell(_ word: [Character]) -> String {
        let original = String(word)
        if let exception = exceptions[original] { return exception }
        guard word.count > 1 else { return original.lowercased() }

        var letters = word
        // Silent final e: sounded as "eh", and the vowel before the
        // consonant keeps its long sound (cake → caykeh, write → wuhryteh).
        var longVowelIndex: Int? = nil
        var finalEh = false
        // …but not when the e belongs to a -le/-dge ending (table, castle,
        // judge), which the pattern rules below claim whole.
        let claimsFinalE = original.hasSuffix("DGE")
            || (original.hasSuffix("LE") && letters.count > 2
                && !isVowel(letters[letters.count - 3]))
        if letters.count > 2, letters.last == "E", !claimsFinalE,
           !isVowel(letters[letters.count - 2]),
           letters.dropLast(2).contains(where: isVowel) {
            longVowelIndex = letters.count - 3
            letters.removeLast()
            finalEh = true
        }
        let hasVowel = letters.contains(where: isVowel)

        var out = ""
        var i = 0
        func peek(_ offset: Int) -> Character? {
            i + offset < letters.count ? letters[i + offset] : nil
        }
        func group(_ length: Int) -> String {
            guard i + length <= letters.count else { return "" }
            return String(letters[i..<(i + length)])
        }
        let atEnd: (Int) -> Bool = { length in i + length == letters.count }

        while i < letters.count {
            let c = letters[i]

            // Doubled consonants are sounded twice (hello → heluhlo),
            // except where a digraph rule below claims the pair (ck, gh…).
            if i > 0, c == letters[i - 1], !isVowel(c), c != "C" {
                out += "uh" + String(c).lowercased()
                i += 1
                continue
            }

            // Longest patterns first.
            switch group(4) {
            case "OUGH": out += "owguh"; i += 4; continue
            case "AUGH": out += "awguh"; i += 4; continue
            case "EIGH": out += "ayguh"; i += 4; continue
            case "STLE" where atEnd(4): out += "suhtuhl"; i += 4; continue
            default: break
            }
            switch group(3) {
            case "IGH": out += "yguh"; i += 3; continue
            case "TCH": out += "tuhch"; i += 3; continue
            case "DGE": out += "duhj"; i += 3; continue
            case "OUB" where peek(3) == "T": out += "owbuh"; i += 3; continue
            case "ALK": out += "awlk"; i += 3; continue
            case "ALM": out += "ahlm"; i += 3; continue
            case "ALF": out += "ahlf"; i += 3; continue
            case "OLK": out += "owlk"; i += 3; continue
            default: break
            }
            if group(4) == "STEN" { out += "suhten"; i += 4; continue }
            if group(4) == "FTEN" { out += "fuhten"; i += 4; continue }

            // Initial silent clusters.
            if i == 0 {
                switch group(2) {
                case "KN": out += "kuhn"; i += 2; continue
                case "GN": out += "guhn"; i += 2; continue
                case "WR": out += "wuhr"; i += 2; continue
                case "PN": out += "puhn"; i += 2; continue
                case "PS": out += "puhs"; i += 2; continue
                case "PT": out += "puht"; i += 2; continue
                case "MN": out += "muhn"; i += 2; continue
                case "CN": out += "kuhn"; i += 2; continue
                case "WH": out += "whuh"; i += 2; continue
                default: break
                }
            }

            switch group(2) {
            case "GH": out += "guh"; i += 2; continue
            case "CK": out += "kkuh"; i += 2; continue
            case "BT": out += "buht"; i += 2; continue
            case "MB" where atEnd(2): out += "mbuh"; i += 2; continue
            case "MN" where atEnd(2): out += "mnuh"; i += 2; continue
            case "GN" where atEnd(2): out += "gnuh"; i += 2; continue
            case "SC" where peek(2).map({ "EIY".contains($0) }) == true:
                out += "suhs"; i += 2; continue
            case "GU" where peek(2).map(isVowel) == true:
                out += "guh"; i += 2; continue
            case "LE" where atEnd(2) && i > 0 && !isVowel(letters[i - 1]):
                out += "uhl"; i += 2; continue
            default: break
            }

            // Single letters, with vowel lengthening before a silent e.
            if i == longVowelIndex {
                switch c {
                case "A": out += "ay"
                case "E": out += "ee"
                case "I": out += "y"
                case "O": out += "oh"
                case "U": out += "yoo"
                default: out += String(c).lowercased()
                }
            } else if c == "Y", !hasVowel {
                out += "i"                       // hymn → himnuh, gym → gim
            } else if c == "C", let next = peek(1), "EIY".contains(next) {
                out += "s"                       // soft c stays soft: city
            } else if c == "G", let next = peek(1), "EIY".contains(next), i > 0 {
                out += "j"                       // soft g: giant (initial g in
                                                 // gnome/gnaw handled above)
            } else {
                out += String(c).lowercased()
            }
            i += 1
        }
        if finalEh { out += "eh" }
        return out
    }
}
