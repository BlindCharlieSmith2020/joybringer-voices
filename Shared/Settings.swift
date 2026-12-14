// JoyBringer Voices
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation

/// Settings shared between the app and the VoiceOver voice extension through an App Group.
/// Sideloadly does not register App Groups, so when there is no App Group the settings are
/// mirrored through the shared keychain instead (the same fallback Studio voices use), and
/// the extension reads them from there. AltStore installs keep using the App Group.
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

/// How "Pronounce every letter" speaks. Charlie asked for letter *sounds*
/// ("cuh a tuh") instead of letter names, switchable between literal and
/// natural; names stay available for anyone who prefers the old behaviour.
public enum LetterMode: String, CaseIterable, Identifiable {
    case off
    case soundsEveryLetter
    case soundsNatural
    case silentLettersPronounced
    case names
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .off: return "Off"
        case .soundsEveryLetter: return "Letter sounds, every letter"
        case .soundsNatural: return "Letter sounds, natural"
        case .silentLettersPronounced: return "Silent letters pronounced"
        case .names: return "Letter names"
        }
    }
    public var hint: String {
        switch self {
        case .off: return "Words are spoken normally"
        case .soundsEveryLetter: return "Every letter is sounded separately, including silent letters, so cake becomes cuh a kuh eh"
        case .soundsNatural: return "Letter groups that make one sound stay together and silent letters stay quiet, so cake becomes cuh ay kuh and ship becomes shuh ih puh"
        case .silentLettersPronounced: return "Words stay whole but silent letters are sounded, so knight becomes kuhnyguht, doubt becomes dowbuht and cough becomes cowguh"
        case .names: return "Every letter is spoken by name, including letters that are normally silent, so knight becomes kay en eye gee aitch tee"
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
        static let letterMode = "letterMode"
    }

    /// The settings the extension needs, as one keychain item.
    private struct Snapshot: Codable {
        var maoriPronunciation: Bool?
        var letterMode: String?
        var spoonerbotEnabled: Bool?
        var backwardsSoundMode: String?
    }

    private var keychainSnapshot: Snapshot? {
        guard !usingAppGroup, let data = StudioKeychain.read("settings") else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    /// True when settings can reach the extension: App Group, or keychain fallback.
    public var sharingAvailable: Bool { usingAppGroup || StudioKeychain.isAvailable }

    private func mirrorToKeychain() {
        guard !usingAppGroup, StudioKeychain.isAvailable else { return }
        let snap = Snapshot(maoriPronunciation: defaults.bool(forKey: Keys.maoriPronunciation),
                            letterMode: defaults.string(forKey: Keys.letterMode),
                            spoonerbotEnabled: defaults.bool(forKey: Keys.spoonerbotEnabled),
                            backwardsSoundMode: defaults.string(forKey: Keys.backwardsSoundMode))
        if let data = try? JSONEncoder().encode(snap) { StudioKeychain.write("settings", data) }
    }

    /// Speak Māori words with Māori pronunciation (eSpeak NG mi rules). Default on.
    public var maoriPronunciation: Bool {
        get { keychainSnapshot?.maoriPronunciation ?? (defaults.object(forKey: Keys.maoriPronunciation) == nil ? true : defaults.bool(forKey: Keys.maoriPronunciation)) }
        set { defaults.set(newValue, forKey: Keys.maoriPronunciation); mirrorToKeychain() }
    }

    /// Speak every Latin letter by name, including letters silent in normal words.
    /// Legacy switch, kept for migration; `letterMode` is the real setting now.
    public var spellEveryLetter: Bool {
        get { defaults.bool(forKey: Keys.spellEveryLetter) }
        set { defaults.set(newValue, forKey: Keys.spellEveryLetter) }
    }

    /// Pronounce-every-letter mode. Migrates the old on/off switch to letter
    /// names, which is what it used to do.
    public var letterMode: LetterMode {
        get {
            if let raw = keychainSnapshot?.letterMode ?? defaults.string(forKey: Keys.letterMode), let mode = LetterMode(rawValue: raw) {
                return mode
            }
            return defaults.bool(forKey: Keys.spellEveryLetter) ? .names : .off
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.letterMode); mirrorToKeychain() }
    }

    public var spoonerbotEnabled: Bool {
        get { keychainSnapshot?.spoonerbotEnabled ?? defaults.bool(forKey: Keys.spoonerbotEnabled) }
        set { defaults.set(newValue, forKey: Keys.spoonerbotEnabled); mirrorToKeychain() }
    }

    public var backwardsSoundMode: BackwardsSoundMode {
        get { BackwardsSoundMode(rawValue: keychainSnapshot?.backwardsSoundMode ?? defaults.string(forKey: Keys.backwardsSoundMode) ?? "") ?? .phrase }
        set { defaults.set(newValue.rawValue, forKey: Keys.backwardsSoundMode); mirrorToKeychain() }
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
