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
