// JoyBringer Voices
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation
import JBVEngine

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
        guard let url = bundle.url(forResource: "AUDIT-MANIFEST", withExtension: "json", subdirectory: "openvoice"),
              let data = try? Data(contentsOf: url) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    public static var isBundled: Bool {
        bundle.url(forResource: converterName, withExtension: nil, subdirectory: "openvoice") != nil &&
        bundle.url(forResource: encoderName, withExtension: nil, subdirectory: "openvoice") != nil &&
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

    /// Runs a deterministic local timing pass. This is intentionally separate
    /// from SpeechRenderer and is never called by the VoiceOver extension path.
    public static func runTimingTest(frames: Int = 64) -> String {
        guard let encoder = bundle.url(forResource: encoderName, withExtension: nil, subdirectory: "openvoice"),
              let converter = bundle.url(forResource: converterName, withExtension: nil, subdirectory: "openvoice") else {
            return "OpenVoice audit assets are not bundled in this build."
        }
        var result = jbv_openvoice_audit_result()
        let status = encoder.path.withCString { encoderPath in
            converter.path.withCString { converterPath in
                jbv_openvoice_audit_run(encoderPath, converterPath, Int32(frames), 1, &result)
            }
        }
        guard status == 0, result.success != 0 else {
            return "The local Q8 timing test could not run (status \(status)). Kiwi remains unchanged."
        }
        let provider = result.coreml_registered != 0 ? "Core ML provider registered" : "Core ML provider unavailable or rejected; CPU fallback used"
        let profile = result.profile_configured != 0 ? "compute-plan profiling requested" : "compute-plan profiling not accepted"
        let cache = result.cache_configured != 0 ? "compiled-model cache configured" : "compiled-model cache not accepted"
        return String(format: "Q8 Core ML test: %@; %@; %@; encoder load %.0f ms; converter load %.0f ms; cold converter %.0f ms; warm converter (%d runs) avg %.0f ms, min %.0f ms, max %.0f ms; output %d samples. Diagnostic logs are required to identify CPU/GPU/ANE node dispatch; provider registration alone does not prove that every node used ANE.",
                      provider,
                      profile,
                      cache,
                      result.encoder_load_ms, result.converter_load_ms,
                      result.converter_run_ms, result.warm_count,
                      result.converter_warm_avg_ms, result.converter_warm_min_ms,
                      result.converter_warm_max_ms,
                      result.output_samples)
    }
}
