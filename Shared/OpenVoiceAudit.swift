// JoyBringer Voices
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation

/// Read-only status for the opt-in OpenVoice model-audit build.
/// This deliberately does not perform conversion: the first prototype audits
/// provenance, hashes, graph metadata, and bundle availability only.
public enum OpenVoiceAudit {
    public static let converterName = "tone_converter_q8.onnx"
    public static let encoderName = "tone_ref_encoder_q8.onnx"

    private static var bundle: Bundle {
        #if os(Linux)
        return Bundle.main
        #else
        if let plugIns = Bundle.main.builtInPlugInsURL,
           let extensionBundle = Bundle(url: plugIns.appendingPathComponent(EngineResources.extensionName)) {
            return extensionBundle
        }
        return Bundle.main
        #endif
    }

    public static var manifest: [String: Any]? {
        guard let url = bundle.url(forResource: "AUDIT-MANIFEST", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    public static var isBundled: Bool {
        bundle.url(forResource: converterName, withExtension: nil) != nil &&
        bundle.url(forResource: encoderName, withExtension: nil) != nil &&
        manifest != nil
    }

    public static var summary: String {
        guard isBundled else {
            return "OpenVoice audit assets are not bundled in this build. Kiwi remains the active voice engine."
        }
        let revision = manifest?["revision"] as? String ?? "unknown revision"
        let status = manifest?["runtime_status"] as? String ?? "audit-only"
        return "OpenVoice Q8 audit assets bundled. Revision: \(revision). Status: \(status). No neural conversion is enabled yet."
    }
}
