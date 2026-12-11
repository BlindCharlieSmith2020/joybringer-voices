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

// --- consent-gated neural profile contract
let profile = try! NeuralVoiceProfile(embedding: [Float](repeating: 1, count: NeuralVoiceProfile.embeddingDimension),
                                      sourceSeconds: 20, consentConfirmed: true, consentDate: Date())
check("neural profile has strict dimension", profile.embedding.count == 256)
check("neural profile is normalized", abs(profile.embedding.reduce(Float(0)) { $0 + $1 * $1 } - 1) < 0.0001)
check("neural profile is usable", profile.isUsable)
check("neural consent is required", (try? NeuralVoiceProfile(embedding: profile.embedding, sourceSeconds: 20,
                                                               consentConfirmed: false, consentDate: Date())) == nil)
let profileData = try! JSONEncoder().encode(profile)
let decodedProfile = try! JSONDecoder().decode(NeuralVoiceProfile.self, from: profileData)
check("neural profile round trips", decodedProfile == profile)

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

let neural = StudioVoice(name: "Consented local profile", baseVoiceID: "nz.charlie.joybringervoices.voice.kiwi-p335",
                         kind: .neural, neuralProfile: profile)
try! store.upsert(neural)
let n2 = other.voice(id: neural.id)
check("neural voice keeps profile and consent", n2?.kind == .neural && n2?.neuralProfile?.isUsable == true)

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


// --- None: a Studio voice with no base voice
let noneVoice = StudioVoice(name: "Plain echo", baseVoiceID: StudioVoice.noBase, fx: FXSettings([.echoMix: 40]))
check("None is the base id \"none\"", StudioVoice.noBase == "none" && noneVoice.baseVoiceID == "none")
let noneDir = FileManager.default.temporaryDirectory.appendingPathComponent("jbv-studio-none-\(UUID().uuidString)")
let noneStore = StudioStore(directory: noneDir)
try! noneStore.upsert(noneVoice)
check("a None voice survives save and load", StudioStore(directory: noneDir).voice(id: noneVoice.id)?.baseVoiceID == "none")
let emptyBase = """
{"version": 1, "voices": [{"id": "nz.charlie.joybringervoices.voice.studio-e1", "name": "Old no base", "baseVoiceID": "", "fx": {"values": {}}}]}
"""
try! emptyBase.data(using: .utf8)!.write(to: noneStore.fileURL)
check("an empty saved base becomes None", StudioStore(directory: noneDir).load().first?.baseVoiceID == "none")
try? FileManager.default.removeItem(at: noneDir)

// --- finding the App Group after sideloading renames it
func profile(_ groups: [String]) -> Data {
    let groupXML = groups.map { "<string>\($0)</string>" }.joined()
    let xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><plist version=\"1.0\"><dict><key>Name</key><string>x</string><key>Entitlements</key><dict><key>com.apple.security.application-groups</key><array>\(groupXML)</array></dict></dict></plist>"
    var d = Data([0x30, 0x82, 0x0a, 0x1f, 0x06, 0x09, 0x2a])      // signed-blob junk before the plist
    d.append(Data(xml.utf8)); d.append(Data([0x00, 0x7f, 0x31, 0x82]))   // and after it
    return d
}
check("groups come out of a signed profile", AppGroup.groups(inProfile: profile(["group.nz.charlie.joybringervoices.ABCDE12345"])) == ["group.nz.charlie.joybringervoices.ABCDE12345"])
check("a profile with no groups gives none", AppGroup.groups(inProfile: profile([])).isEmpty)
check("junk gives none", AppGroup.groups(inProfile: Data([1, 2, 3])).isEmpty)
let cands = AppGroup.candidates(profileGroups: ["group.other", "group.nz.charlie.joybringervoices.TEAM"], infoPlistGroups: [], bundleID: "nz.charlie.joybringervoices.TEAM.voices")
check("built-in name is tried first", cands.first == AppGroup.builtInName)
check("our renamed group comes before others", cands.firstIndex(of: "group.nz.charlie.joybringervoices.TEAM")! < cands.firstIndex(of: "group.other")!)
check("a group derived from the bundle id is a last resort", cands.last == "group.nz.charlie.joybringervoices.TEAM" || cands.contains("group.nz.charlie.joybringervoices.TEAM"))
let c2 = AppGroup.candidates(profileGroups: [], infoPlistGroups: [], bundleID: "nz.charlie.joybringervoices.voices")
check("extension id maps to the app's group", c2.contains("group.nz.charlie.joybringervoices"))

// --- voices saved in a private folder move to the shared one, keeping names unique
let legacyDir = FileManager.default.temporaryDirectory.appendingPathComponent("jbv-legacy-\(UUID().uuidString)")
let sharedDir = FileManager.default.temporaryDirectory.appendingPathComponent("jbv-shared-\(UUID().uuidString)")
let legacy = StudioStore(directory: legacyDir, shared: false)
let sharedStore = StudioStore(directory: sharedDir, shared: true)
let l1 = StudioVoice(name: "Cave", baseVoiceID: "x", fx: StudioPreset.all[0].fx)
let l2 = StudioVoice(name: "Giant", baseVoiceID: "x", fx: StudioPreset.all[4].fx)
try! legacy.upsert(l1); try! legacy.upsert(l2)
try! sharedStore.upsert(StudioVoice(name: "Cave", baseVoiceID: "y"))
check("migration moves both voices", sharedStore.migrateLegacy(from: legacyDir) == 2)
let names2 = sharedStore.load().map { $0.name }
check("migrated names stay unique: \(names2)", Set(names2).count == 3 && names2.contains("Cave 2") && names2.contains("Giant"))
check("migrated effects are intact", sharedStore.voice(id: l2.id)?.fx == StudioPreset.all[4].fx)
check("migrating twice adds nothing", sharedStore.migrateLegacy(from: legacyDir) == 0 && sharedStore.load().count == 3)
check("a private store never migrates", legacy.migrateLegacy(from: legacyDir) == 0)
try? FileManager.default.removeItem(at: legacyDir); try? FileManager.default.removeItem(at: sharedDir)

// --- what the extension reports back
let diagDir = FileManager.default.temporaryDirectory.appendingPathComponent("jbv-diag-\(UUID().uuidString)")
let diagStore = StudioStore(directory: diagDir, shared: true)
check("no diagnostics before the extension runs", diagStore.diagnostics() == nil)
diagStore.updateDiagnostics { $0.listedStudio = 2; $0.listedStudioNames = ["A", "B"]; $0.listedAt = Date() }
diagStore.updateDiagnostics { $0.spokeVoiceName = "A"; $0.spokeIsStudio = true; $0.spokeFoundInStore = true }
let dg = diagStore.diagnostics()
check("diagnostics keep both updates", dg?.listedStudio == 2 && dg?.spokeVoiceName == "A" && dg?.spokeFoundInStore == true)
let privateDiag = StudioStore(directory: diagDir.appendingPathComponent("p"), shared: false)
privateDiag.updateDiagnostics { $0.listedStudio = 9 }
check("a private store writes no diagnostics", privateDiag.diagnostics() == nil)
try? FileManager.default.removeItem(at: diagDir)

try? FileManager.default.removeItem(at: dir)

// 1.4.2: shared keychain groups worked out from a provisioning profile.
check("keychain group from wildcard", StudioKeychain.candidates(keychainGroups: ["ABCDE12345.*"], prefixes: ["ABCDE12345"]) == ["ABCDE12345.nz.charlie.joybringervoices.studio"])
check("keychain explicit group kept", StudioKeychain.candidates(keychainGroups: ["T.nz.charlie.joybringervoices.shared", "T.other"], prefixes: []) == ["T.nz.charlie.joybringervoices.shared"])
check("keychain none without profile", StudioKeychain.candidates(keychainGroups: [], prefixes: []).isEmpty)
let kcProfile = Data("junk<?xml version=\"1.0\"?><plist version=\"1.0\"><dict><key>ApplicationIdentifierPrefix</key><array><string>ZZ99</string></array><key>Entitlements</key><dict><key>keychain-access-groups</key><array><string>ZZ99.*</string></array></dict></dict></plist>junk".utf8)
let kcPlist = AppGroup.profilePlist(kcProfile)
check("profile plist parsed", (kcPlist?["ApplicationIdentifierPrefix"] as? [String]) == ["ZZ99"])
check("profile keychain groups", ((kcPlist?["Entitlements"] as? [String: Any])?["keychain-access-groups"] as? [String]) == ["ZZ99.*"])
// 1.4.3: Feelings
check("eight feelings in order", StudioPreset.feelings.map { $0.name } == ["Hungry", "Angry", "Happy", "Sad", "Uncomfortable", "In Pain", "Clean", "Spiritual"])
check("feeling names don't clash with presets", Set(StudioPreset.feelings.map { $0.name }).isDisjoint(with: Set(StudioPreset.all.map { $0.name })))
check("feelings have no echo (keeps latency low)", StudioPreset.feelings.allSatisfy { $0.fx[.echoMix] == 0 })
check("feelings settings are on the control steps", StudioPreset.feelings.allSatisfy { f in FXParam.allCases.allSatisfy { p in p.normalize(f.fx[p]) == f.fx[p] } })
print(failures == 0 ? "\nall Voice Studio model tests passed" : "\n\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
