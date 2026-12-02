// JoyBringer Voices
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation

public enum EngineResources {
    public static let extensionName = "JoyBringerVoicesExtension.appex"

    /// The folder that contains "espeak-ng-data". The data lives once, inside the
    /// extension bundle; the host app reaches into its PlugIns folder for it.
    public static let dataParentURL: URL? = {
        let fm = FileManager.default
        var candidates: [URL] = []
        if let r = Bundle.main.resourceURL { candidates.append(r) }
        if let p = Bundle.main.builtInPlugInsURL { candidates.append(p.appendingPathComponent(extensionName)) }
        for c in candidates where fm.fileExists(atPath: c.appendingPathComponent("espeak-ng-data/phontab").path) {
            return c
        }
        return nil
    }()

    public static var espeakDataURL: URL? {
        dataParentURL?.appendingPathComponent("espeak-ng-data")
    }

    public static func noticesText() -> String {
        for base in [Bundle.main.resourceURL, Bundle.main.builtInPlugInsURL?.appendingPathComponent(extensionName)] {
            if let u = base?.appendingPathComponent("NOTICE.txt"), let t = try? String(contentsOf: u, encoding: .utf8) {
                return t
            }
        }
        return "Licence notices were not found in this build."
    }
}
