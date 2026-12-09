# JoyBringer Voices

A VoiceOver and Spoken Content voice app for iPhone and iPad (iOS 16 or later).
It adds system voices through an `AVSpeechSynthesisProviderAudioUnit` extension,
plus a fully VoiceOver-accessible app for previews and settings.

## Voices

**JoyBringer voices**
- NV Speech Player New Zealand: NV Speech Player (Klatt) driven by eSpeak NG New Zealand English phonemes
- eSpeak NG New Zealand
- Starship Captain: an original calm, low command preset (imitates no real actor)
- Klingon Warrior: eSpeak NG Klingon rules plus an original gruff preset
- Spoonerbot: swaps first sounds of word pairs ("Settings heading" becomes "Hettings seading"); on/off toggle in the app
- Backwards Spelled: reverses each word's letters ("Charlie" becomes "eilrahc")
- Backwards Sound: speaks, then reverses the audio, by phrase or by word (setting in the app)

**Kiwi human-sounding voices** (new in 1.3.0): Kiwi (NZ English, female; VCTK speaker p335) and Kiwi Bloke (male; VCTK speaker p374, Australian English, the closest male accent in the corpus), plus male and female versions of Spoonerbot, Backwards Spelled and Backwards Sound. From the Piper voice en_GB-vctk-medium by rhasspy, trained on the CSTR VCTK Corpus (University of Edinburgh), CC BY 4.0, converted to float16. It runs on-device with ONNX Runtime and our own code, not the Piper engine.

**Māori pronunciation** (new in 1.3.0, on by default): Māori words and place names (Whangārei, Taupō, Kaitaia, Tauranga, Aotearoa, kia ora, whānau, te reo and more) are found by a word list, macrons and Māori spelling rules. eSpeak NG and Kiwi voices say them with eSpeak NG's Māori rules; Flite and RHVoice voices use English-friendly respellings. Turn it off under Pronunciation in the app, and try it with **Test Māori pronunciation**.

**BoopBot retro robot voices** (original): Retro Robot, Arcade Announcer, Pocket Computer.

**Kokoro neural voices** (optional, off in the default 1.2.0 build): 28 American and British English voices (Apache-2.0). The code stays in the repo; turn it on with `JB_ENABLE_KOKORO=1`. That bundles the int8 model and ONNX Runtime and makes the IPA about 135 MB.

**RHVoice voices**: Slt, Bdl, Clb, Alan, Ksp, Dasha-Eng.

**Flite voices**: Kal (16 kHz), Kal Classic (8 kHz), AWB, RMS, SLT.

**eSpeak NG English accents**: British, RP, Scottish, Lancashire, West Midlands, American, New York City, Caribbean.

**eSpeak NG voice variants**: every variant shipped with eSpeak NG (`voices/!v`), plus 166 extra community variants Charlie supplied, each speaking New Zealand English. That is 270 variants in this group, plus the featured, BoopBot, RHVoice, Flite and accent voices: 307 voices in the default 1.3.0 app.

## Install

The IPA is unsigned. Sign it with your own Apple ID using a sideloading tool
(for example Sideloadly or AltStore), then open the app once and choose
**Refresh voices in iOS Settings**. Then go to Settings, Accessibility,
VoiceOver, Speech, Voice, English, and pick a JoyBringer voice.

## Build

GitHub Actions (`.github/workflows/build.yml`) fetches eSpeak NG Charlie, Flite
and the redistributable RHVoice English voices at pinned commits, builds
`libjbvengine.a` for arm64, generates the Xcode project with XcodeGen and
packages `JoyBringerVoices-1.3.0-unsigned.ipa`.

Kokoro is behind the `JB_ENABLE_KOKORO` flag (default off). The default build
does not download the model, the voice style files or ONNX Runtime. To produce
a Kokoro-enabled IPA, set `JB_ENABLE_KOKORO` to `1` in the workflow `env` (or
export it and run `scripts/fetch-kokoro.sh`, fetch ONNX Runtime, then
`scripts/apply-kokoro-project.sh` before `xcodegen generate`).

Engine tests run anywhere with a C compiler:

```
scripts/fetch-third-party.sh
scripts/build-engine.sh engine-lib-host host
cc -IEngine/include tests/jbv_test.c engine-lib-host/libjbvengine.a -lstdc++ -lm -o jbv_test
./jbv_test Resources
```

## Licence

Our code is GPL-2.0-or-later (see `LICENSE`). The built app links eSpeak NG and
NV Speech Player (GPL-3.0-or-later), so the app as a whole is distributed under
GPL-3.0-or-later (`COPYING.GPL-3`). Full credits are in `NOTICE.txt`.
