// JoyBringer Voices: Voice Studio screens (voice list and the effects editor).
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import AVFoundation
import SwiftUI
import UIKit

enum Announce {
    static func say(_ text: String) {
        UIAccessibility.post(notification: .announcement, argument: text)
    }

    /// Ask iOS to re-read the voice list so Studio voices appear in VoiceOver's settings.
    static func refreshSystemVoices() {
        if #available(iOS 17.0, *) {
            AVSpeechSynthesisProviderVoice.updateSpeechVoices()
        }
    }
}

final class StudioLibrary: ObservableObject {
    @Published var voices: [StudioVoice] = []
    let store = StudioStore.shared

    init() {
        store.migrateLegacy()
        reload()
    }

    func reload() { voices = store.load() }

    func save(_ v: StudioVoice) throws {
        try store.upsert(v)
        StudioSource.publish()
        reload()
        Announce.refreshSystemVoices()
    }

    func delete(_ v: StudioVoice) throws {
        try store.delete(id: v.id)
        StudioSource.publish()
        reload()
        Announce.refreshSystemVoices()
    }

    func duplicate(_ v: StudioVoice) throws -> StudioVoice? {
        let copy = try store.duplicate(id: v.id)
        StudioSource.publish()
        reload()
        Announce.refreshSystemVoices()
        return copy
    }

    func rename(_ v: StudioVoice, to name: String) throws -> String {
        let unique = store.uniqueName(name, excluding: v.id, reserved: Set(VoiceCatalog.all.map { $0.name }))
        try store.rename(id: v.id, to: unique)
        StudioSource.publish()
        reload()
        Announce.refreshSystemVoices()
        return unique
    }

    /// A sensible base: the voice being tried on the main screen, else Kiwi, else NV Speech Player.
    static var defaultBaseID: String {
        let current = JBVSettings.shared.previewVoice
        if VoiceCatalog.isBuiltIn(current) { return current }
        if VoiceCatalog.isBuiltIn(VoiceCatalog.kiwiFemale) { return VoiceCatalog.kiwiFemale }
        return VoiceCatalog.nvspNZ
    }

    func newDraft(name: String, fx: FXSettings = FXSettings()) -> StudioVoice {
        StudioVoice(name: store.uniqueName(name, reserved: Set(VoiceCatalog.all.map { $0.name })),
                    baseVoiceID: Self.defaultBaseID, fx: fx)
    }
}

struct VoiceStudioView: View {
    @StateObject private var library = StudioLibrary()
    @State private var renaming: StudioVoice?
    @State private var renameText = ""
    @State private var deleting: StudioVoice?

    var body: some View {
        List {
            Section {
                NavigationLink {
                    StudioEditorView(library: library, draft: library.newDraft(name: "My voice"), isNew: true)
                } label: {
                    Label("New voice with effects", systemImage: "slider.horizontal.3")
                }
                .accessibilityHint("Pick a voice and add effects such as echo, reverb and pitch")

                NavigationLink {
                    RecordingVoiceView(library: library)
                } label: {
                    Label("New voice from a recording", systemImage: "mic")
                }
                .accessibilityHint("Record or import someone talking, and get a voice tuned to sound closer to them")
            } header: {
                Text("Make a voice")
            } footer: {
                Text(StudioHelp.footer)
            }

            Section {
                VoiceConnectionView(library: library)
            } header: {
                Text("Is VoiceOver seeing your voices?")
            }

            Section {
                ForEach(StudioPreset.all) { preset in
                    NavigationLink {
                        StudioEditorView(library: library, draft: library.newDraft(name: preset.name, fx: preset.fx), isNew: true)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(preset.name)
                            Text(preset.summary).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityHint("Opens the editor with the \(preset.name) effects ready to try")
                }
            } header: {
                Text("Start from a preset")
            }

            Section {
                if library.voices.isEmpty {
                    Text("No saved voices yet.")
                }
                ForEach(library.voices) { v in
                    NavigationLink {
                        StudioEditorView(library: library, draft: v, isNew: false)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(v.name)
                            Text(VoiceCatalog.resolve(v).summary).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityHint("Opens the editor. Swipe up or down for rename, duplicate and delete.")
                    .accessibilityAction(named: "Rename") { startRename(v) }
                    .accessibilityAction(named: "Duplicate") { duplicate(v) }
                    .accessibilityAction(named: "Delete") { deleting = v }
                    .swipeActions {
                        Button("Delete", role: .destructive) { deleting = v }
                        Button("Duplicate") { duplicate(v) }
                        Button("Rename") { startRename(v) }
                    }
                    .contextMenu {
                        Button("Rename") { startRename(v) }
                        Button("Duplicate") { duplicate(v) }
                        Button("Delete", role: .destructive) { deleting = v }
                    }
                }
            } header: {
                Text("Your voices")
            }
        }
        .navigationTitle("Voice Studio")
        .onAppear { library.reload() }
        .alert("Rename voice", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("New name", text: $renameText)
            Button("Rename") {
                if let v = renaming {
                    do {
                        let name = try library.rename(v, to: renameText)
                        Announce.say("Renamed to \(name).")
                    } catch {
                        Announce.say("Couldn't rename: \(error.localizedDescription)")
                    }
                }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .alert("Delete \(deleting?.name ?? "voice")?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Delete", role: .destructive) {
                if let v = deleting {
                    do {
                        try library.delete(v)
                        Announce.say("Deleted \(v.name).")
                    } catch {
                        Announce.say("Couldn't delete: \(error.localizedDescription)")
                    }
                }
                deleting = nil
            }
            Button("Cancel", role: .cancel) { deleting = nil }
        } message: {
            Text("It will be removed from VoiceOver's voice list. If VoiceOver is using it, VoiceOver switches back to a built-in voice.")
        }
    }

    private func startRename(_ v: StudioVoice) {
        renameText = v.name
        renaming = v
    }

    private func duplicate(_ v: StudioVoice) {
        do {
            if let copy = try library.duplicate(v) { Announce.say("Duplicated as \(copy.name).") }
        } catch {
            Announce.say("Couldn't duplicate: \(error.localizedDescription)")
        }
    }
}

struct StudioEditorView: View {
    @ObservedObject var library: StudioLibrary
    @State private var draft: StudioVoice
    @State private var isNew: Bool
    @State private var previewText = "Kia ora Charlie! This is my Voice Studio voice. Settings, button. Fish and chips in Whangārei."
    @State private var status = ""
    @StateObject private var player = PreviewPlayer()

    init(library: StudioLibrary, draft: StudioVoice, isNew: Bool) {
        self.library = library
        var d = draft
        if !VoiceCatalog.isBuiltIn(d.baseVoiceID) { d.baseVoiceID = StudioLibrary.defaultBaseID }
        _draft = State(initialValue: d)
        _isNew = State(initialValue: isNew)
    }

    private var base: JBVVoice { VoiceCatalog.builtIn(id: draft.baseVoiceID) }

    private var isHeavy: Bool {
        draft.fx.costEstimate >= FXSettings.heavyCost || (player.lastEffectsLoad ?? 0) > 0.25
    }

    private static let heavyText = "Heads up: this mix is heavy. VoiceOver may start talking a moment later with it. Turning off a few effects, especially pitch or size together with several others, keeps it snappy."

    var body: some View {
        Form {
            Section {
                TextField("Voice name", text: $draft.name)
                    .accessibilityLabel("Voice name")
                    .accessibilityHint("The name shown in VoiceOver's voice list")
                NavigationLink {
                    VoicePickerView(selection: $draft.baseVoiceID, includeStudio: false, allowNone: true) { picked in
                        let spoken = picked.id == StudioVoice.noBase ? "plain speech, with no base voice" : picked.name
                        player.speak("This is \(spoken).", voice: picked, rate: 1.0)
                    }
                } label: {
                    LabeledContent("Base voice", value: draft.baseVoiceID == StudioVoice.noBase ? "None" : base.name)
                }
                .accessibilityHint("Choose which JoyBringer voice the effects are added to, or None for plain speech")
                if draft.baseVoiceID == StudioVoice.noBase {
                    Text("No base voice: plain built-in speech (eSpeak NG New Zealand English with no character of its own), so only your effects shape the sound.")
                        .font(.footnote)
                }
                if let r = draft.recording {
                    Text("Matched to \(r.source), \(Int(r.seconds.rounded())) seconds, pitch about \(Int(r.pitchHz.rounded())) hertz. This is a matched voice, not a clone of the person.")
                        .font(.footnote)
                }
            } header: {
                Text("Name and base voice")
            }

            Section {
                TextField("Preview text", text: $previewText, axis: .vertical)
                    .lineLimit(1...5)
                    .accessibilityLabel("Preview text")
                    .accessibilityHint("Type what the preview should say")
                Button {
                    preview()
                } label: {
                    Label("Preview", systemImage: "play.fill")
                }
                .accessibilityHint("Speaks the preview text with this voice and its effects")
                Button(role: .destructive) {
                    player.stop()
                    Announce.say("Preview stopped.")
                } label: {
                    Label("Stop preview", systemImage: "stop.fill")
                }
                .disabled(!player.isSpeaking)
                if isHeavy {
                    Text(Self.heavyText)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
                if let load = player.lastEffectsLoad {
                    Text("Effects used about \(max(1, Int((load * 100).rounded()))) percent of real time in the last preview.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Preview")
            }

            Section {
                DisclosureGroup("Apply a preset") {
                    ForEach(StudioPreset.all) { preset in
                        Button {
                            draft.fx = preset.fx
                            Announce.say("\(preset.name) effects applied.")
                        } label: {
                            VStack(alignment: .leading) {
                                Text(preset.name)
                                Text(preset.summary).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityHint("Replaces the current effects with the \(preset.name) preset")
                    }
                }
                Button("Reset all effects") {
                    draft.fx = FXSettings()
                    Announce.say("All effects reset.")
                }
            } header: {
                Text("Presets")
            } footer: {
                Text("Effects now: \(draft.fx.summary).")
            }

            ForEach(FXSection.allCases) { section in
                Section {
                    ForEach(FXParam.params(in: section)) { param in
                        FXControl(param: param, fx: $draft.fx)
                    }
                } header: {
                    Text(section.rawValue)
                }
            }

            Section {
                Button {
                    save()
                } label: {
                    Label(isNew ? "Save voice" : "Save changes", systemImage: "square.and.arrow.down")
                }
                .accessibilityHint("Saves this voice so VoiceOver can use it")
                if !status.isEmpty {
                    Text(status).font(.footnote)
                }
            }
        }
        .navigationTitle(isNew ? "New voice" : draft.name)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }
                    .accessibilityHint("Saves this voice so VoiceOver can use it")
            }
        }
        .onDisappear { player.stop() }
    }

    private func preview() {
        let text = previewText.trimmingCharacters(in: .whitespacesAndNewlines)
        let voice = VoiceCatalog.resolve(draft)
        player.onFinish = { Announce.say("Preview finished.") }
        Announce.say("Preview starting.")
        player.speak(text.isEmpty ? "Kia ora! This is \(draft.name)." : text, voice: voice, rate: 1.0,
                     startDelay: UIAccessibility.isVoiceOverRunning ? 1.0 : 0)
    }

    private func save() {
        let wanted = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wanted.isEmpty else {
            status = "Please type a name for the voice first."
            Announce.say(status)
            return
        }
        Announce.say("Saving.")
        draft.name = library.store.uniqueName(wanted, excluding: draft.id, reserved: Set(VoiceCatalog.all.map { $0.name }))
        do {
            try library.save(draft)
            isNew = false
            var msg = "Saved \(draft.name)."
            if wanted.lowercased() != draft.name.lowercased() { msg += " That name was taken, so it's called \(draft.name)." }
            msg += StudioHelp.afterSave
            if isHeavy { msg += " " + Self.heavyText }
            status = msg
        } catch {
            status = "Couldn't save: \(error.localizedDescription)"
        }
        Announce.say(status)
    }
}

/// One effect control: a slider (VoiceOver adjustable, value spoken) or a named choice.
struct FXControl: View {
    let param: FXParam
    @Binding var fx: FXSettings

    /// About 24 VoiceOver swipes from one end to the other, on the slider's own steps.
    private var voiceOverStep: Double {
        let s = param.spec
        let width = s.range.upperBound - s.range.lowerBound
        return max(s.step, ((width / 24) / s.step).rounded() * s.step)
    }

    var body: some View {
        let spec = param.spec
        if param.isChoice {
            Picker(spec.label, selection: Binding(get: { Int(fx[param]) }, set: { fx[param] = Double($0) })) {
                ForEach(Array(param.choices.enumerated()), id: \.offset) { item in
                    Text(item.element).tag(item.offset)
                }
            }
            .accessibilityHint(spec.hint)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(spec.label)
                    Spacer()
                    Text(param.spoken(fx[param])).foregroundStyle(.secondary)
                }
                .accessibilityHidden(true)
                Slider(value: Binding(get: { fx[param] }, set: { fx[param] = $0 }), in: spec.range, step: spec.step)
                    .accessibilityLabel(spec.label)
                    .accessibilityValue(param.spoken(fx[param]))
                    .accessibilityHint(spec.hint)
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: fx[param] = fx[param] + voiceOverStep
                        case .decrement: fx[param] = fx[param] - voiceOverStep
                        @unknown default: break
                        }
                    }
            }
        }
    }
}

/// Plain words for where Studio voices can reach VoiceOver in this install.
enum StudioHelp {
    static let presetsWhere = "The Voice Studio presets voices, such as Studio Cave (Kiwi), are in Settings, Accessibility, VoiceOver, Speech, Voice, English, and work in every install."

    static var footer: String {
        switch StudioSource.channel {
        case .appGroup:
            return "Saved voices appear in Settings, Accessibility, VoiceOver, Speech, Voice, English, under their own names."
        case .keychain:
            return "This install has no App Group, so your saved voices go to VoiceOver through the shared keychain instead. After saving, check Is VoiceOver seeing your voices, below."
        case .none:
            return "This install has no shared storage, so VoiceOver can't see voices you make here, though previews work. " + presetsWhere + " To get your own voices into VoiceOver, see Is VoiceOver seeing your voices, below."
        }
    }

    static var afterSave: String {
        switch StudioSource.channel {
        case .appGroup, .keychain:
            return " Find it in Settings, Accessibility, VoiceOver, Speech, Voice, English."
        case .none:
            return " VoiceOver can't see it in this install, but the preview works. The Voice Studio presets voices do work in VoiceOver."
        }
    }

    static let reinstallAdvice = "To get your own voices into VoiceOver, reinstall JoyBringer Voices with a sideloading tool that registers App Groups for the app and its VoiceOver extension, such as AltStore, SideStore or Impactor, using your Apple ID. Sideloadly doesn't register App Groups."
}

/// Shows whether the app and the VoiceOver extension share storage, and what VoiceOver last did.
struct VoiceConnectionView: View {
    @ObservedObject var library: StudioLibrary
    @State private var diag: StudioDiagnostics?
    @State private var note = ""

    private func ago(_ d: Date?) -> String {
        guard let d else { return "never" }
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .full
        return f.localizedString(for: d, relativeTo: Date())
    }

    private var lines: [String] {
        var out: [String] = []
        let saved = library.voices.count
        let channel = StudioSource.channel
        switch channel {
        case .appGroup:
            out.append("Shared storage with VoiceOver: working. \(saved) saved Studio voice\(saved == 1 ? "" : "s").")
        case .keychain:
            out.append("Shared storage (App Group): not available in this install. JoyBringer is passing your \(saved) saved Studio voice\(saved == 1 ? "" : "s") to VoiceOver through the shared keychain instead.")
        case .none:
            out.append("Shared storage with VoiceOver: not available. This install has no App Group and no shared keychain, so VoiceOver can't see the voices you make. Previews in this app still work.")
            out.append("What works now: " + StudioHelp.presetsWhere)
            out.append(StudioHelp.reinstallAdvice)
        }
        if channel != .none {
            if let d = diag, let at = d.listedAt {
                out.append("VoiceOver last loaded the voice list \(ago(at)). It saw \(d.listedStudio) of your Studio voice\(d.listedStudio == 1 ? "" : "s")" +
                           (d.listedStudioNames.isEmpty ? "." : ": " + d.listedStudioNames.joined(separator: ", ") + "."))
                if d.listedStudio < saved {
                    out.append("That is fewer than you have saved. Tap Refresh voices below, then check Settings, Accessibility, VoiceOver, Speech, Voice, English.")
                }
            } else if channel == .keychain {
                out.append("VoiceOver hasn't confirmed it can read the keychain yet. Tap Refresh voices below, open Settings, Accessibility, VoiceOver, Speech, Voice, English, then come back and tap Check again.")
                out.append("If it still isn't confirmed, the keychain isn't reaching VoiceOver in this install either. " + StudioHelp.presetsWhere + " " + StudioHelp.reinstallAdvice)
            } else {
                out.append("VoiceOver hasn't loaded the voice list yet. Tap Refresh voices below, then open Settings, Accessibility, VoiceOver, Speech, Voice, English.")
            }
            if let d = diag, d.spokeIsStudio, let at = d.spokeAt {
                out.append("The last Studio voice VoiceOver spoke with was \(d.spokeVoiceName ?? "unknown") \(ago(at)). " +
                           (d.spokeFoundInStore ? "Effects were \(d.spokeEffectsOn ? "on" : "off")." : (d.spokeNote ?? "")))
            }
        }
        if !note.isEmpty { out.append(note) }
        return out
    }

    var body: some View {
        Group {
            ForEach(Array(lines.enumerated()), id: \.offset) { item in
                Text(item.element).font(.footnote)
            }
            Button("Refresh voices in iOS Settings") {
                StudioSource.publish()
                Announce.refreshSystemVoices()
                library.reload()
                diag = StudioSource.diagnostics()
                note = "Sent \(VoiceCatalog.all.count) built-in and \(library.voices.count) Studio voices to iOS."
                Announce.say(note)
            }
            .accessibilityHint("Tells iOS to reload the voice list, then updates this status")
            Button("Check again") {
                library.reload()
                diag = StudioSource.diagnostics()
                Announce.say("Status updated.")
            }
        }
        .onAppear { diag = StudioSource.diagnostics() }
    }
}
