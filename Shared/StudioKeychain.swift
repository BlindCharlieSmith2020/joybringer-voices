// JoyBringer Voices: a second way for Studio voices to reach VoiceOver when there is no App Group.
// Sideloadly does not register App Groups, so the app and the VoiceOver extension get separate
// storage. Keychain items can still be shared between them if the install's signature allows a
// shared keychain access group (free and paid Apple ID profiles usually allow "TEAMID.*").
// We probe for that at run time; nothing here needs an API key or a server.
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation
#if canImport(Security)
import Security
#endif

public enum StudioKeychain {
    public static let service = "nz.charlie.joybringervoices.studio"
    static let groupSuffix = "nz.charlie.joybringervoices.studio"

    /// Keychain groups worth trying, from a profile's entitlements and team prefixes.
    /// "TEAM.*" becomes "TEAM.nz.charlie.joybringervoices.studio"; exact groups are kept as they are.
    public static func candidates(keychainGroups: [String], prefixes: [String]) -> [String] {
        var out: [String] = []
        func add(_ g: String) { if !g.isEmpty && !out.contains(g) { out.append(g) } }
        for g in keychainGroups where g.hasSuffix(".*") { add(String(g.dropLast(1)) + groupSuffix) }
        for p in prefixes { add(p + "." + groupSuffix) }
        for g in keychainGroups where !g.hasSuffix("*") && g.localizedCaseInsensitiveContains("joybringervoices") { add(g) }
        return out
    }

    #if canImport(Security)
    /// The first candidate this process is entitled to, found once per process.
    public static let group: String? = {
        let ents = AppGroup.profile?["Entitlements"] as? [String: Any]
        let kc = ents?["keychain-access-groups"] as? [String] ?? []
        var prefixes = AppGroup.profile?["ApplicationIdentifierPrefix"] as? [String] ?? []
        if let appID = ents?["application-identifier"] as? String, let dot = appID.firstIndex(of: ".") {
            prefixes.append(String(appID[..<dot]))
        }
        for g in candidates(keychainGroups: kc, prefixes: prefixes) {
            // A small write is the only reliable test: it fails with errSecMissingEntitlement
            // unless this process's signature includes the group.
            var add = baseQuery(group: g, account: "probe")
            add[kSecValueData as String] = Data("ok".utf8)
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            let status = SecItemAdd(add as CFDictionary, nil)
            if status == errSecSuccess || status == errSecDuplicateItem { return g }
        }
        return nil
    }()

    public static var isAvailable: Bool { group != nil }

    static func baseQuery(group: String, account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account,
         kSecAttrAccessGroup as String: group]
    }

    public static func read(_ account: String) -> Data? {
        guard let g = group else { return nil }
        var q = baseQuery(group: g, account: account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }

    @discardableResult
    public static func write(_ account: String, _ data: Data) -> Bool {
        guard let g = group else { return false }
        let q = baseQuery(group: g, account: account)
        let attrs: [String: Any] = [kSecValueData as String: data,
                                    kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        var status = SecItemUpdate(q as CFDictionary, attrs as CFDictionary)
        if status == errSecItemNotFound {
            var add = q
            add.merge(attrs) { _, new in new }
            status = SecItemAdd(add as CFDictionary, nil)
        }
        return status == errSecSuccess
    }
    #else
    public static let group: String? = nil
    public static var isAvailable: Bool { false }
    public static func read(_ account: String) -> Data? { nil }
    @discardableResult public static func write(_ account: String, _ data: Data) -> Bool { false }
    #endif

    // MARK: Studio voices and the extension's status

    /// The app copies its saved voices here after every change.
    @discardableResult
    public static func mirror(_ voices: [StudioVoice]) -> Bool {
        guard isAvailable, let data = try? JSONEncoder.studioCompact.encode(voices) else { return false }
        return write("voices", data)
    }

    public static func loadVoices() -> [StudioVoice]? {
        guard let data = read("voices") else { return nil }
        return try? JSONDecoder.studio.decode([StudioVoice].self, from: data)
    }

    public static func diagnostics() -> StudioDiagnostics? {
        guard let data = read("status") else { return nil }
        return try? JSONDecoder.studio.decode(StudioDiagnostics.self, from: data)
    }

    public static func updateDiagnostics(_ change: (inout StudioDiagnostics) -> Void) {
        guard isAvailable else { return }
        var d = diagnostics() ?? StudioDiagnostics()
        change(&d)
        if let data = try? JSONEncoder.studioCompact.encode(d) { write("status", data) }
    }
}

/// Where Studio voices live for this process: the App Group, else (in the VoiceOver extension)
/// the shared keychain, else nowhere VoiceOver can see.
public enum StudioSource {
    public enum Channel: Equatable { case appGroup, keychain, none }

    public static var isExtension: Bool { Bundle.main.bundleURL.pathExtension == "appex" }

    public static var channel: Channel {
        if StudioStore.shared.usingSharedContainer { return .appGroup }
        if StudioKeychain.isAvailable { return .keychain }
        return .none
    }

    /// Saved Studio voices as this process can see them.
    public static func voices() -> [StudioVoice] {
        if isExtension && channel == .keychain {
            return (StudioKeychain.loadVoices() ?? []).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
        return StudioStore.shared.load()
    }

    public static func voice(id: String) -> StudioVoice? { voices().first { $0.id == id } }

    /// After the app changes anything: copy to the keychain when there is no App Group.
    public static func publish() {
        if !StudioStore.shared.usingSharedContainer { StudioKeychain.mirror(StudioStore.shared.load()) }
    }

    public static func diagnostics() -> StudioDiagnostics? {
        channel == .keychain ? StudioKeychain.diagnostics() : StudioStore.shared.diagnostics()
    }

    public static func updateDiagnostics(_ change: (inout StudioDiagnostics) -> Void) {
        switch channel {
        case .appGroup: StudioStore.shared.updateDiagnostics(change)
        case .keychain: StudioKeychain.updateDiagnostics(change)
        case .none: break
        }
    }
}

extension JSONEncoder {
    static var studioCompact: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }
}
