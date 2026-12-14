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

**Pronounce every letter**: an optional Pronunciation setting with five modes. **Letter sounds, every letter** sounds out each letter including silent ones (`cat` → `cuh a tuh`, `cake` → `cuh a kuh eh`). **Letter sounds, natural** keeps letter groups that make one sound together and leaves silent letters quiet (`cake` → `cuh ay kuh`, `ship` → `shuh ih puh`, `knight` → `nuh eye tuh`). **Silent letters pronounced** keeps words whole but sounds the silent letters (`knight` → `kuhnyguht`, `doubt` → `dowbuht`, `knock` → `kuhnok-kuh`, `cough` → `cowguh`, `cake` → `caykeh`); every letter is pronounced, even non-silent ones: doubled consonants split across syllables (`hello` → `hel-lo`, `coffee` → `cof-fee-e`) and vowel digraphs sound their second letter again (`zoom` → `zoh-om`, `door` → `doh-or`, `see` → `see-e`, `rain` → `ray-ihn`). **Letter names** is the original spelling mode (`knight` → `kay en eye gee aitch tee`). Punctuation and word boundaries remain in place, and the setting is shared with VoiceOver when the App Group is available.

**SAM voices** run faster than SAM's classic C64 timing: at 1.0x they use 0.45 of the historical frame-repeat count, so they keep up with VoiceOver rates instead of trailing behind.

More engines are shortlisted in [docs/ENGINES.md](docs/ENGINES.md) (KittenTTS next; DECtalk only if its licence is clarified).

**BoopBot retro robot voices** (original): Retro Robot, Arcade Announcer, Pocket Computer.

**Kokoro neural voices** (optional, off in the default 1.2.0 build): 28 American and British English voices (Apache-2.0). The code stays in the repo; turn it on with `JB_ENABLE_KOKORO=1`. That bundles the int8 model and ONNX Runtime and makes the IPA about 135 MB.

**RHVoice voices**: Slt, Bdl, Clb, Alan, Ksp, Dasha-Eng.

**Flite voices**: Kal (16 kHz), Kal Classic (8 kHz), AWB, RMS, SLT.

**eSpeak NG English accents**: British, RP, Scottish, Lancashire, West Midlands, American, New York City, Caribbean.

**eSpeak NG voice variants**: every variant shipped with eSpeak NG (`voices/!v`), plus 166 extra community variants Charlie supplied, each speaking New Zealand English. That is 270 variants in this group, plus the featured, BoopBot, RHVoice, Flite and accent voices: 307 voices in the default 1.3.0 app.

## Voice Studio (new in 1.4.0, fixed and extended in 1.4.1 and 1.4.2)

Make your own VoiceOver voices. Open the app and choose **Voice Studio**.

**Effects.** Pick any JoyBringer voice as the base, then add effects. Every
control is a VoiceOver slider: swipe up or down to change it, and VoiceOver says
the new value.

- Voice shape: pitch (up or down 12 semitones), size (bigger or smaller, with the
  pitch kept), speed
- Space: reverb rooms (small room, bathroom, hall, cave, stadium, cathedral), echo
  with delay and repeats
- Movement: chorus, flanger, phaser, tremolo
- Grit and robots: distortion, robot ring modulator, bit-crusher, filters
  (telephone, old radio, walkie-talkie, muffled behind a door, megaphone)
- Tone: five-band EQ (bass, low middle, middle, presence, treble) and volume

Presets to start from: Cave, Stadium, Robot, Chipmunk, Giant, Ghost, Old Radio
and Alien. Type your own preview text, then choose **Preview**. VoiceOver says when
the preview starts and finishes. **Save** puts the voice in Settings,
Accessibility, VoiceOver, Speech, Voice, English, under the name you gave it.
In the list of your voices, swipe up or down on a voice to rename, duplicate or
delete it.

If a mix is heavy (pitch or size together with lots of other effects), the app
warns you, because VoiceOver might start talking a moment later.

**Base voice: None.** In the editor, Base voice, choose **None** (at the top of the list)
to make a voice with no base voice. It uses plain built-in speech (eSpeak NG New
Zealand English with no character of its own: no preset pitch, speed or tricks), so only
your effects shape the sound. Saved None voices work in VoiceOver like any other.

**Is VoiceOver seeing your voices?** The Voice Studio screen has a status block. It says
whether the app and the VoiceOver voice share storage, how many Studio voices VoiceOver
last loaded, and what it last spoke. Sideloading tools re-sign the app and usually rename
the App Group, so the app looks at the groups this install was really signed with (the
embedded provisioning profile) instead of trusting one fixed name. Voices saved in a
private folder by 1.4.0 are moved to the shared one on first launch.

**No App Group? (new in 1.4.2)** Sideloadly does not register App Groups, so the app
and its VoiceOver voice can't share files, and the voice can't know about voices you make.
1.4.2 does two things about that:

- **Voice Studio presets**, a new group after all the existing ones: every preset
  (Cave, Stadium, Robot, Chipmunk, Giant, Ghost, Old Radio, Alien) on Kiwi and on Kiwi
  Bloke, 16 voices named like "Studio Cave (Kiwi)". Everything about them is built into
  the app, so they work in VoiceOver in every install, with no shared storage.
- **Shared keychain.** If the install's signature allows a keychain group shared by the
  app and its extension, the app copies your saved voices there and the VoiceOver voice
  reads them. The status block says whether VoiceOver has confirmed it.

If neither works, the status block says so. To get your own voices into VoiceOver, reinstall
with a tool that registers App Groups for the app and its extension, such as AltStore,
SideStore or Impactor, with your Apple ID. Existing voices and groups are unchanged.

**Feelings (new in 1.4.3).** A new group, **Feelings**, comes after all the other groups.
It has eight feelings, each on Kiwi and on Kiwi Bloke, 16 voices named like
"Feeling Happy (Kiwi)". Like the Voice Studio presets, they are built into the app, so
they work in VoiceOver in every install, with no shared storage.

- **Hungry**: slightly slower, weary and low-energy, with a touch of lower pitch.
- **Angry**: faster, louder and harsher, with a light grit and an upper-middle boost.
- **Happy**: higher, brighter and a bit faster, with a light chorus.
- **Sad**: lower, slower and softer, with a darker tone and a touch of small-room reverb.
- **Uncomfortable**: slightly uneven and wavering, at a normal pace.
- **In Pain**: strained and tense, with a slight shake, slower and a little higher in pitch.
- **Clean**: crisp, clear and bright, with a sparkly top end and very little effect.
- **Spiritual**: calm, slower and warm, with a gentle hall reverb and a soft chorus.

**Voice from a recording.** Record up to a minute in the app or import an audio file
from Files. VoiceOver tells you when recording starts (after the tone) and how long
you recorded, and you feel a tap every 10 seconds. Before a voice is made you have
to turn on: "This is my voice, or I have permission from the person speaking."

This makes a **matched voice, not a clone.** The app measures the recording's pitch,
vocal size and tone, picks the closer of Kiwi and Kiwi Bloke, and sets pitch, size
and EQ so the voice moves toward the person. It won't sound like them. Everything
happens on the device, nothing is uploaded, no API keys are involved, and the
recording is deleted after it is measured. Matched voices can have effects too.
See docs/VOICE-CLONING-RESEARCH.md for what real on-device cloning would take.

**How it works.** All the effects are our own code (Engine/jbv_fx.c, GPL-2.0-or-later):
TD-PSOLA pitch shifting with our own pitch tracker, windowed-sinc resampling for size,
RBJ-cookbook filters, a comb and all-pass reverb, and delay-line effects. Speed is
done by the speech engine itself. Effects run per sentence inside the voice extension,
on the synthesis queue rather than the real-time audio thread. Echo and reverb carry
on across sentences and ring out at the end, for up to 1.2 seconds.
Saved voices live in a JSON file in the App Group, which the VoiceOver extension reads
(or, with no App Group, a copy in the shared keychain when the signature allows it).

Tests: tests/jbv_fx_test.c (DSP mapping, pitch accuracy, effects) and
tests/studio_model_test (spoken values, presets, save and load). CI runs both.

## Install

The IPA is unsigned. Sign it with your own Apple ID using a sideloading tool
(for example Sideloadly or AltStore), then open the app once and choose
**Refresh voices in iOS Settings**. Then go to Settings, Accessibility,
VoiceOver, Speech, Voice, English, and pick a JoyBringer voice.

## Build

GitHub Actions (`.github/workflows/build.yml`) fetches eSpeak NG Charlie, Flite
and the redistributable RHVoice English voices at pinned commits, builds
`libjbvengine.a` for arm64, generates the Xcode project with XcodeGen and
packages `JoyBringerVoices-1.4.3-unsigned.ipa`.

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
