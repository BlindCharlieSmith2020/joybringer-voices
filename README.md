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

**BoopBot retro robot voices** (original): Retro Robot, Arcade Announcer, Pocket Computer.

**Kokoro neural voices**: 28 American and British English voices (Apache-2.0), int8 model bundled in the extension.

**RHVoice voices**: Slt, Bdl, Clb, Alan, Ksp, Dasha-Eng.

**Flite voices**: Kal (16 kHz), Kal Classic (8 kHz), AWB, RMS, SLT.

**eSpeak NG English accents**: British, RP, Scottish, Lancashire, West Midlands, American, New York City, Caribbean.

**eSpeak NG voice variants**: every variant shipped with eSpeak NG (`voices/!v`), plus 166 extra community variants Charlie supplied, each speaking New Zealand English. That is 270 variants in this group, or about 290 voices in the app including the featured, Flite and accent voices.

## Install

The IPA is unsigned. Sign it with your own Apple ID using a sideloading tool
(for example Sideloadly or AltStore), then open the app once and choose
**Refresh voices in iOS Settings**. Then go to Settings, Accessibility,
VoiceOver, Speech, Voice, English, and pick a JoyBringer voice.

## Build

GitHub Actions (`.github/workflows/build.yml`) fetches eSpeak NG Charlie and
Flite at pinned commits, builds `libjbvengine.a` for arm64, generates the Xcode
project with XcodeGen and packages `JoyBringerVoices-1.2.0-unsigned.ipa`.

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
