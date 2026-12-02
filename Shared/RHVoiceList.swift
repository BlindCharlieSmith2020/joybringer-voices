// JoyBringer Voices
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation

/// RHVoice voices bundled in this build. Only voices whose licence permits
/// redistribution inside a GPL app are listed; see NOTICE.txt for the reasons.
enum RHVoiceList {
    // (id, RHVoice name, accent, female, languages)
    static let voices: [(String, String, String, Bool, [String])] = [
        ("slt", "Slt", "American", true, ["en-US", "en-NZ", "en-AU", "en-GB", "en"]),
        ("bdl", "Bdl", "American", false, ["en-US", "en-NZ", "en-AU", "en-GB", "en"]),
        ("clb", "Clb", "American", true, ["en-US", "en-NZ", "en-AU", "en-GB", "en"]),
        ("alan", "Alan", "Scottish", false, ["en-GB", "en-NZ", "en-AU", "en-IE", "en"]),
        ("ksp", "Ksp", "Indian", false, ["en-IN", "en-NZ", "en-AU", "en-GB", "en"]),
        ("dasha-eng", "Dasha-Eng", "English", true, ["en-US", "en-NZ", "en-AU", "en-GB", "en"]),
    ]
}
