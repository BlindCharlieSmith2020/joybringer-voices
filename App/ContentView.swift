// JoyBringer Voices
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import AVFoundation
import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var player = PreviewPlayer()
    @State private var voiceID = JBVSettings.shared.previewVoice
    @State private var text = "Kia ora Charlie! Settings heading. Fish and chips in Whangārei."
    @State private var rate = JBVSettings.shared.previewRate
    @State private var spoonerbot = JBVSettings.shared.spoonerbotEnabled
    @State private var backwardsMode = JBVSettings.shared.backwardsSoundMode
    @State private var refreshMessage = ""
    @State private var maori = JBVSettings.shared.maoriPronunciation
    @State private var letterMode = JBVSettings.shared.letterMode
    @State private var openVoiceTiming = ""
    static let maoriTestPhrase = "Kia ora, welcome to Whangārei, Aotearoa. The whānau are in Taupō, Kaitaia and Tauranga."

    private var voice: JBVVoice { VoiceCatalog.voice(id: voiceID) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        VoiceStudioView()
                    } label: {
                        Label("Voice Studio", systemImage: "slider.horizontal.3")
                    }
                    .accessibilityHint("Make your own voices with effects such as echo, reverb, pitch and robot, or from a recording")
                } footer: {
                    Text("New in 1.4.0: make your own VoiceOver voices.")
                }

                Section {
                    NavigationLink {
                        VoicePickerView(selection: $voiceID) { picked in
                            player.speak("Kia ora! This is \(picked.name).", voice: picked, rate: rate)
                        }
                    } label: {
                        LabeledContent("Voice", value: voice.name)
                    }
                    .accessibilityHint("Opens the list of voices")

                    Text(voice.summary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    TextField("Text to speak", text: $text, axis: .vertical)
                        .lineLimit(2...6)
                        .accessibilityLabel("Text to speak")

                    Slider(value: $rate, in: 0.5...2.5, step: 0.1) {
                        Text("Preview speed")
                    }
                    .accessibilityLabel("Preview speed")
                    .accessibilityValue(String(format: "%.1f times", rate))
                    .onChange(of: rate) { JBVSettings.shared.previewRate = $0 }

                    Button {
                        player.speak(text, voice: voice, rate: rate)
                    } label: {
                        Label("Speak", systemImage: "play.fill")
                    }
                    .accessibilityHint("Speaks the text with the chosen voice")

                    Button {
                        player.speak(Self.maoriTestPhrase, voice: voice, rate: rate)
                    } label: {
                        Label("Test Māori pronunciation", systemImage: "globe.asia.australia")
                    }
                    .accessibilityHint("Says: Kia ora, welcome to Whangārei, Aotearoa, with the chosen voice")

                    Button(role: .destructive) {
                        player.stop()
                    } label: {
                        Label("Stop", systemImage: "stop.fill")
                    }
                    .disabled(!player.isSpeaking)
                } header: {
                    Text("Try a voice")
                }

                Section {
                    Toggle("Māori pronunciation", isOn: $maori)
                        .accessibilityHint("When on, Māori words and place names such as Whangārei and Aotearoa are spoken with Māori pronunciation")
                        .onChange(of: maori) { JBVSettings.shared.maoriPronunciation = $0 }

                    Picker("Pronounce every letter", selection: $letterMode) {
                        ForEach(LetterMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .accessibilityHint(letterMode.hint)
                    .onChange(of: letterMode) { JBVSettings.shared.letterMode = $0 }
                } header: {
                    Text("Pronunciation settings")
                        .accessibilityAddTraits(.isHeader)
                } footer: {
                    Text("Letter sounds pronounce each letter, so cat becomes cuh a tuh. Every letter includes silent letters; natural keeps letter groups together. Silent letters pronounced keeps words whole but sounds every letter, silent or not, so knight becomes kuhnyguht, cough becomes cowguh and zoom becomes zoh-om. Letter names spell the word instead.  eSpeak NG and Kiwi voices use eSpeak NG's Māori rules for Māori words. Flite and RHVoice voices use English-friendly respellings.")
                }

                Section {
                    Text(OpenVoiceAudit.summary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("OpenVoice model audit status")
                    Button("Run local Q8 load and latency test") {
                        openVoiceTiming = "Running locally…"
                        Task.detached {
                            let result = OpenVoiceAudit.runTimingTest()
                            await MainActor.run { openVoiceTiming = result }
                        }
                    }
                    .disabled(!OpenVoiceAudit.isBundled || openVoiceTiming == "Running locally…")
                    if !openVoiceTiming.isEmpty {
                        Text(openVoiceTiming)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Neural voice model audit")
                        .accessibilityAddTraits(.isHeader)
                } footer: {
                    Text("This local app-only test requests Core ML on ANE-capable devices and measures a deterministic short inference pass. Registration does not prove that every node used the Neural Engine. It does not route audio to VoiceOver, upload data, or enable neural conversion; Kiwi remains the safe fallback.")
                }

                Section {
                    Toggle("Spoonerbot swaps sounds", isOn: $spoonerbot)
                        .accessibilityHint("When on, the Spoonerbot voice swaps the first sounds of word pairs, so Settings heading becomes Hettings seading")
                        .onChange(of: spoonerbot) { JBVSettings.shared.spoonerbotEnabled = $0 }

                    Picker("Backwards Sound reverses", selection: $backwardsMode) {
                        ForEach(BackwardsSoundMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .onChange(of: backwardsMode) { JBVSettings.shared.backwardsSoundMode = $0 }
                } header: {
                    Text("Fun voice settings")
                } footer: {
                    Text(JBVSettings.shared.usingAppGroup
                         ? "These settings are shared with VoiceOver."
                         : JBVSettings.shared.sharingAvailable
                         ? "This install has no App Group (Sideloadly), so settings are shared with VoiceOver through the keychain instead."
                         : "VoiceOver sharing is unavailable in this install. The app preview uses your choices, but VoiceOver uses its defaults. Reinstall with an App Group-capable sideloading method such as AltStore or SideStore.")
                }

                Section {
                    Button("Refresh voices in iOS Settings") {
                        refreshVoices()
                    }
                    .accessibilityHint("Tells iOS to reload the list of JoyBringer voices")
                    if !refreshMessage.isEmpty {
                        Text(refreshMessage)
                    }
                    Text("To use a voice with VoiceOver: open Settings, Accessibility, VoiceOver, Speech, Voice, then English. The JoyBringer voices are listed there. You can also add one to the VoiceOver rotor under Speech, Rotor Languages.")
                        .font(.footnote)
                } header: {
                    Text("Use with VoiceOver")
                }

                Section {
                    NavigationLink("Licences and credits") {
                        ScrollView {
                            Text(EngineResources.noticesText())
                                .font(.footnote)
                                .padding()
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .navigationTitle("Licences")
                    }
                    LabeledContent("Voices", value: "\(VoiceCatalog.all.count)")
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                } header: {
                    Text("About")
                }
            }
            .navigationTitle("JoyBringer Voices")
        }
        .onChange(of: voiceID) { JBVSettings.shared.previewVoice = $0 }
    }

    private func refreshVoices() {
        if #available(iOS 17.0, *) {
            AVSpeechSynthesisProviderVoice.updateSpeechVoices()
        }
        refreshMessage = "Done. \(VoiceCatalog.all.count) voices were sent to iOS."
        UIAccessibility.post(notification: .announcement, argument: refreshMessage)
    }
}

struct VoicePickerView: View {
    @Binding var selection: String
    /// Voice Studio bases are built-in voices only.
    var includeStudio = true
    /// Voice Studio only: offer "None" (no base voice) at the top.
    var allowNone = false
    var onPick: (JBVVoice) -> Void
    @State private var search = ""

    var body: some View {
        List {
            if allowNone && search.isEmpty {
                Section("No base voice") {
                    Button {
                        selection = StudioVoice.noBase
                        onPick(VoiceCatalog.plainBase)
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text("None")
                                Text("No base voice. Plain built-in speech, so only your effects shape the sound.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if selection == StudioVoice.noBase {
                                Image(systemName: "checkmark").accessibilityHidden(true)
                            }
                        }
                    }
                    .foregroundStyle(.primary)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(selection == StudioVoice.noBase ? [.isSelected] : [])
                    .accessibilityHint("Double tap to use no base voice and hear a sample")
                }
            }
            ForEach(VoiceGroup.allCases.filter { includeStudio || ($0 != .studio && $0 != .studioPresets && $0 != .feelings) }, id: \.self) { group in
                let voices = VoiceCatalog.voices(in: group).filter {
                    search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)
                }
                if !voices.isEmpty {
                    Section(group.rawValue) {
                        ForEach(voices) { v in
                            Button {
                                selection = v.id
                                onPick(v)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(v.name)
                                        if !v.summary.isEmpty {
                                            Text(v.summary).font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    if v.id == selection {
                                        Image(systemName: "checkmark").accessibilityHidden(true)
                                    }
                                }
                            }
                            .foregroundStyle(.primary)
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(v.id == selection ? [.isSelected] : [])
                            .accessibilityHint("Double tap to choose this voice and hear a sample")
                        }
                    }
                }
            }
        }
        .searchable(text: $search, prompt: "Search voices")
        .navigationTitle("Voices")
    }
}
