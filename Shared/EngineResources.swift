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

    /// Kokoro-82M int8 model, bundled inside the extension (see scripts/fetch-kokoro.sh).
    public static var kokoroModelURL: URL? {
        guard let u = dataParentURL?.appendingPathComponent("kokoro/model_quantized.onnx"),
              FileManager.default.fileExists(atPath: u.path) else { return nil }
        return u
    }

    public static var kokoroVoicesURL: URL? {
        dataParentURL?.appendingPathComponent("kokoro/voices")
    }

    /// Kiwi voice: Piper en_GB-vctk-medium (CC BY 4.0), fp16, bundled in the extension.
    public static var piperModelURL: URL? {
        guard let u = dataParentURL?.appendingPathComponent("piper/en_GB-vctk-medium-fp16.onnx"),
              FileManager.default.fileExists(atPath: u.path) else { return nil }
        return u
    }

    /// RHVoice data folder (language data and voices), when bundled.
    public static var rhvoiceDataURL: URL? {
        guard let u = dataParentURL?.appendingPathComponent("rhvoice"),
              FileManager.default.fileExists(atPath: u.appendingPathComponent("voices").path) else { return nil }
        return u
    }

    /// SVOX Pico lingware folder (*_ta.bin / *_sg.bin), when bundled.
    public static var picoDataURL: URL? {
        guard let u = dataParentURL?.appendingPathComponent("pico"),
              FileManager.default.fileExists(atPath: u.appendingPathComponent("en-GB_ta.bin").path) else { return nil }
        return u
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
