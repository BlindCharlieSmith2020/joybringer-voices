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
