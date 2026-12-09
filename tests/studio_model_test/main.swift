// Voice Studio model tests: parameter mapping, spoken values, presets, save and load.
// Build (macOS): xcrun swiftc Shared/VoiceStudio.swift tests/studio_model_test/main.swift -o studio_model_test
// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation

var failures = 0
func check(_ what: String, _ cond: Bool) {
    print(cond ? "ok   \(what)" : "FAIL \(what)")
    if !cond { failures += 1 }
}
func same(_ what: String, _ got: String, _ want: String) {
    check("\(what): \"\(got)\"", got == want)
}

// --- parameter mapping and spoken values
check("every control has a section", FXSection.allCases.reduce(0) { $0 + FXParam.params(in: $1).count } == FXParam.allCases.count)
for p in FXParam.allCases {
    let s = p.spec
    check("\(p.rawValue) default is in range", s.range.contains(s.defaultValue) && p.normalize(s.defaultValue) == s.defaultValue)
    check("\(p.rawValue) clamps high", p.normalize(s.range.upperBound * 10 + 1000) == p.normalize(s.range.upperBound))
    check("\(p.rawValue) survives NaN", p.normalize(.nan) == s.defaultValue)
}
check("pitch snaps to half semitones", FXParam.pitch.normalize(3.3) == 3.5)
check("bits 1 becomes 2", FXParam.crushBits.normalize(1) == 2)
check("crush rate 500 becomes 1000", FXParam.crushRate.normalize(500) == 1000)
same("pitch spoken", FXParam.pitch.spoken(3), "Up 3 semitones")
same("pitch spoken down", FXParam.pitch.spoken(-1), "Down 1 semitone")
same("pitch spoken zero", FXParam.pitch.spoken(0), "No change")
same("size spoken", FXParam.size.spoken(40), "40 percent bigger")
same("size spoken smaller", FXParam.size.spoken(-60), "60 percent smaller")
same("room spoken", FXParam.reverbRoom.spoken(4), "Cave")
same("filter spoken", FXParam.filter.spoken(2), "Old radio")
same("echo off", FXParam.echoMix.spoken(0), "Off")
same("eq spoken", FXParam.eqBass.spoken(-3), "Minus 3 decibels")
same("speed spoken", FXParam.speed.spoken(100), "Normal speed")
check("room names match the engine's 7 rooms", FXParam.roomNames.count == 7 && FXParam.reverbRoom.spec.range.upperBound == 6)
check("filter names match the engine's 6 filters", FXParam.filterNames.count == 6 && FXParam.filter.spec.range.upperBound == 5)

var fx = FXSettings()
check("new settings have no effects", fx.summary == "No effects" && fx.values.isEmpty)
fx[.pitch] = 2
fx[.reverbRoom] = 3
check("summary lists effects", fx.summary.contains("Pitch up 2 semitones") && fx.summary.contains("Reverb room hall"))
fx[.pitch] = 0
check("default values are not stored", fx.values["pitch"] == nil)

// --- presets
let names = StudioPreset.all.map { $0.name }
check("presets: \(names.joined(separator: ", "))", names == ["Cave", "Stadium", "Robot", "Chipmunk", "Giant", "Ghost", "Old Radio", "Alien"])
for preset in StudioPreset.all {
    check("preset \(preset.name) does something", preset.fx.summary != "No effects")
}
check("Chipmunk is higher and smaller", StudioPreset.all[3].fx[.pitch] > 0 && StudioPreset.all[3].fx[.size] < 0)
check("Giant is lower and bigger", StudioPreset.all[4].fx[.pitch] < 0 && StudioPreset.all[4].fx[.size] > 0)

// --- save and load
let dir = FileManager.default.temporaryDirectory.appendingPathComponent("jbv-studio-test-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: dir) }
let store = StudioStore(directory: dir)
check("empty store loads nothing", store.load().isEmpty)

var cave = StudioVoice(name: "Cave Charlie", baseVoiceID: "nz.charlie.joybringervoices.voice.nvsp-nz", fx: StudioPreset.all[0].fx)
try! store.upsert(cave)
let other = StudioStore(directory: dir)   // like the VoiceOver extension reading the same file
let loaded = other.load()
check("saved voice loads in another store", loaded.count == 1 && loaded[0].id == cave.id && loaded[0].name == "Cave Charlie")
check("effects survive save and load", loaded[0].fx == StudioPreset.all[0].fx)
check("studio ids are recognised", StudioStore.isStudioID(cave.id) && !StudioStore.isStudioID("nz.charlie.joybringervoices.voice.nvsp-nz"))

cave.fx[.pitch] = -3
try! store.upsert(cave)
check("edit replaces, not duplicates", other.load().count == 1 && other.load()[0].fx[.pitch] == -3)

try! store.rename(id: cave.id, to: "  Deep Cave  ")
check("rename trims", other.voice(id: cave.id)?.name == "Deep Cave")

let copy = try! store.duplicate(id: cave.id)!
check("duplicate gets a new id and name", copy.id != cave.id && copy.name == "Deep Cave copy" && store.load().count == 2)
check("duplicate keeps effects", copy.fx == store.voice(id: cave.id)!.fx)
check("unique names count up", store.uniqueName("deep cave") == "deep cave 2")
check("a voice may keep its own name", store.uniqueName("Deep Cave", excluding: cave.id) == "Deep Cave")
check("built-in names are reserved", store.uniqueName("Flite Kal", reserved: ["Flite Kal"]) == "Flite Kal 2")

var matched = StudioVoice(name: "Matched voice", baseVoiceID: "nz.charlie.joybringervoices.voice.kiwi-p335",
                          fx: FXSettings([.pitch: 1.5, .size: 10, .eqPresence: 2]), kind: .recording,
                          recording: RecordingMatchInfo(source: "Recorded in the app", seconds: 21, pitchHz: 182,
                                                        brightnessHz: 1450, consentConfirmed: true, consentDate: Date()))
try! store.upsert(matched)
let m2 = other.voice(id: matched.id)
check("recording voice keeps its kind and consent", m2?.kind == .recording && m2?.recording?.consentConfirmed == true && m2?.recording?.pitchHz == 182)
matched.name = "x"

try! store.delete(id: copy.id)
check("delete removes only that voice", store.load().count == 2 && store.voice(id: copy.id) == nil)

// Older or newer files: missing fields fall back, unknown fields are ignored.
let minimal = """
{"version": 1, "voices": [{"id": "nz.charlie.joybringervoices.voice.studio-abc", "name": "Old", "fx": {"values": {"pitch": 40, "futureKnob": 3}}, "extra": true}]}
"""
try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
try! minimal.data(using: .utf8)!.write(to: store.fileURL)
let tolerant = StudioStore(directory: dir).load()
check("tolerant decoding", tolerant.count == 1 && tolerant[0].kind == .effects && tolerant[0].fx[.pitch] == 12)

try! "not json".data(using: .utf8)!.write(to: store.fileURL)
check("a broken file loads as empty, without crashing", StudioStore(directory: dir).load().isEmpty)

print(failures == 0 ? "\nall Voice Studio model tests passed" : "\n\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
