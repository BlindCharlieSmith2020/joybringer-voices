// JoyBringer Voices
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation

/// Settings shared between the app and the VoiceOver voice extension through an App Group.
/// If the App Group is not available (for example after some sideloading tools strip it),
/// each side falls back to its own defaults and the built-in defaults below.
public enum BackwardsSoundMode: String, CaseIterable, Identifiable {
    case phrase
    case word
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .phrase: return "Each phrase"
        case .word: return "Each word"
        }
    }
}

public final class JBVSettings {
    public static let appGroup = "group.nz.charlie.joybringervoices"
    public static let shared = JBVSettings()

    private let defaults: UserDefaults
    public let usingAppGroup: Bool

    private init() {
        if let group = AppGroup.current, let d = UserDefaults(suiteName: group.id) {
            defaults = d
            usingAppGroup = true
        } else {
            defaults = .standard
            usingAppGroup = false
        }
        defaults.register(defaults: [
            Keys.spoonerbotEnabled: true,
            Keys.backwardsSoundMode: BackwardsSoundMode.phrase.rawValue,
            Keys.previewRate: 1.0,
            Keys.maoriPronunciation: true,
            Keys.spellEveryLetter: false,
            Keys.previewVoice: VoiceCatalog.nvspNZ,
        ])
    }

    enum Keys {
        static let spoonerbotEnabled = "spoonerbotEnabled"
        static let backwardsSoundMode = "backwardsSoundMode"
        static let previewRate = "previewRate"
        static let previewVoice = "previewVoice"
        static let maoriPronunciation = "maoriPronunciation"
        static let spellEveryLetter = "spellEveryLetter"
    }

    /// Speak Māori words with Māori pronunciation (eSpeak NG mi rules). Default on.
    public var maoriPronunciation: Bool {
        get { defaults.object(forKey: Keys.maoriPronunciation) == nil ? true : defaults.bool(forKey: Keys.maoriPronunciation) }
        set { defaults.set(newValue, forKey: Keys.maoriPronunciation) }
    }

    /// Speak every Latin letter by name, including letters silent in normal words.
    public var spellEveryLetter: Bool {
        get { defaults.bool(forKey: Keys.spellEveryLetter) }
        set { defaults.set(newValue, forKey: Keys.spellEveryLetter) }
    }

    public var spoonerbotEnabled: Bool {
        get { defaults.bool(forKey: Keys.spoonerbotEnabled) }
        set { defaults.set(newValue, forKey: Keys.spoonerbotEnabled) }
    }

    public var backwardsSoundMode: BackwardsSoundMode {
        get { BackwardsSoundMode(rawValue: defaults.string(forKey: Keys.backwardsSoundMode) ?? "") ?? .phrase }
        set { defaults.set(newValue.rawValue, forKey: Keys.backwardsSoundMode) }
    }

    public var previewRate: Double {
        get { defaults.double(forKey: Keys.previewRate) }
        set { defaults.set(newValue, forKey: Keys.previewRate) }
    }

    public var previewVoice: String {
        get { defaults.string(forKey: Keys.previewVoice) ?? VoiceCatalog.nvspNZ }
        set { defaults.set(newValue, forKey: Keys.previewVoice) }
    }
}
