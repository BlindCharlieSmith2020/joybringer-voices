// JoyBringer Voices: on-device neural voice profile contract.
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation

/// Neural backends supported by the profile format. The converter weights are separate assets.
public enum NeuralVoiceBackend: String, Codable, Equatable, Sendable {
    case openVoiceV2ToneColor = "openvoice-v2-tone-colour"
}

/// A compact speaker/tone-colour profile extracted from a consented recording.
/// This is not itself a voice clone: it becomes useful only when paired with licensed
/// converter weights and a compatible base synthesizer.
public struct NeuralVoiceProfile: Codable, Equatable, Sendable {
    public static let currentSchema = 1
    public static let embeddingDimension = 256

    public let schema: Int
    public let backend: NeuralVoiceBackend
    public let embedding: [Float]
    public let sourceSeconds: Double
    public let consentConfirmed: Bool
    public let consentDate: Date
    public let created: Date

    public init(backend: NeuralVoiceBackend = .openVoiceV2ToneColor,
                embedding: [Float], sourceSeconds: Double,
                consentConfirmed: Bool, consentDate: Date, created: Date = Date()) throws {
        guard embedding.count == Self.embeddingDimension,
              embedding.allSatisfy({ $0.isFinite }),
              sourceSeconds.isFinite, sourceSeconds >= 5, sourceSeconds <= 120,
              consentConfirmed else { throw NeuralVoiceProfileError.invalidProfile }
        let norm = embedding.reduce(Float(0)) { $0 + $1 * $1 }.squareRoot()
        guard norm > 1e-6, norm.isFinite else { throw NeuralVoiceProfileError.invalidProfile }
        self.schema = Self.currentSchema
        self.backend = backend
        self.embedding = embedding.map { $0 / norm }
        self.sourceSeconds = sourceSeconds
        self.consentConfirmed = consentConfirmed
        self.consentDate = consentDate
        self.created = created
    }

    /// Rejects profiles that cannot be passed to a model runtime safely.
    public var isUsable: Bool {
        schema == Self.currentSchema && embedding.count == Self.embeddingDimension &&
        embedding.allSatisfy({ $0.isFinite }) && consentConfirmed &&
        sourceSeconds >= 5 && sourceSeconds <= 120
    }

    enum CodingKeys: String, CodingKey { case schema, backend, embedding, sourceSeconds, consentConfirmed, consentDate, created }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let schema = try c.decode(Int.self, forKey: .schema)
        guard schema == Self.currentSchema else { throw NeuralVoiceProfileError.unsupportedSchema }
        self = try NeuralVoiceProfile(
            backend: try c.decode(NeuralVoiceBackend.self, forKey: .backend),
            embedding: try c.decode([Float].self, forKey: .embedding),
            sourceSeconds: try c.decode(Double.self, forKey: .sourceSeconds),
            consentConfirmed: try c.decode(Bool.self, forKey: .consentConfirmed),
            consentDate: try c.decode(Date.self, forKey: .consentDate),
            created: try c.decode(Date.self, forKey: .created))
    }
}

public enum NeuralVoiceProfileError: Error, Equatable {
    case invalidProfile
    case unsupportedSchema
}

/// Describes the model asset without importing Core ML or ONNX types into shared storage code.
public struct NeuralVoiceModelManifest: Codable, Equatable, Sendable {
    public let backend: NeuralVoiceBackend
    public let revision: String
    public let modelFile: String
    public let licenseURL: String
    public let bundled: Bool

    public init(backend: NeuralVoiceBackend = .openVoiceV2ToneColor,
                revision: String, modelFile: String, licenseURL: String, bundled: Bool = false) {
        self.backend = backend
        self.revision = revision
        self.modelFile = modelFile
        self.licenseURL = licenseURL
        self.bundled = bundled
    }
}

/// The first integration layer deliberately falls back until the licensed converter model is present.
public enum NeuralVoiceRuntime {
    public static let manifest = NeuralVoiceModelManifest(
        revision: "profile-contract-1",
        modelFile: "openvoice-v2-tone-colour-int8.onnx",
        licenseURL: "https://github.com/myshell-ai/OpenVoice"
    )

    public static var isModelBundled: Bool { manifest.bundled }
}
