# JoyBringer Voices for Android: port plan

Goal: the same voices, letter-sound modes, and settings as iOS, as an
Android text-to-speech engine TalkBack (and any TTS app) can select in
Settings → Accessibility → Text-to-speech output.

## Shape

- **Kotlin app** with a `TextToSpeechService` (`onSynthesizeText`,
  `onGetLanguage`, `onIsLanguageAvailable`, `onLoadLanguage`,
  `onStop`), a settings activity fully usable with TalkBack, and the
  `CHECK_TTS_DATA` / `INSTALL_TTS_DATA` helper activities Android expects.
- **Native engine via JNI/NDK**: reuse the existing C engine
  (`Engine/jbv_*.c`) rather than rewriting. The Swift layer
  (`SpeechRenderer`, `VoiceCatalog`, `Settings`, `LetterSpelling`) is the
  spec; port it to Kotlin, keeping names and defaults identical.
- **Letter sounds** (`LetterSounds.expand`, literal + natural) port
  line-for-line to Kotlin with the same test cases, so "cat → cuh a tuh"
  behaves identically on both platforms.
- **SAM speed** uses the same 0.45 factor at 1.0x as iOS.

## Engines, in porting order

1. **eSpeak NG + NV Speech Player** — C, already cross-platform, gives the
   NZ voice, accents, variants, and Māori rules. Ship first.
2. **SAM** — tiny C renderer, trivial JNI. Ship first.
3. **Flite** — C, small. Ship first if build is clean.
4. **RHVoice** — C++, Android is a supported RHVoice platform; reuse its
   own Android build pieces where licences allow.
5. **Piper/Kiwi + KittenTTS** — ONNX Runtime has an official Android AAR;
   same models as iOS.
6. **Kokoro** — optional, same size caveat as iOS.

Acapela already sells an Android TTS app, so Android users who want it can
install that alongside JoyBringer; it cannot be bundled (proprietary).

## Android-specific behaviour

- Honour TalkBack speech rate and pitch (`SynthesisRequest` speechRate /
  pitch) the same way iOS honours VoiceOver rate; interrupt instantly on
  `onStop` — latency matters more than polish.
- Report voices through `onGetVoices` so TalkBack's voice list shows the
  JoyBringer catalogue grouped like iOS.
- Settings stored in `SharedPreferences`; the service and settings UI are
  the same app on Android, so no App Group dance is needed.
- Foreground-service and battery rules: synthesis is short-lived per
  utterance; keep the engine loaded, unload neural models when idle.

## Build and release

- Gradle + NDK CMake build of `libjbvengine.so` for arm64-v8a and
  armeabi-v7a (x86_64 for emulators).
- GitHub Actions job mirroring the iOS workflow: fetch pinned third-party
  sources, run engine tests, build a debug APK artifact first, then a
  signed release AAB for Play internal testing.
- Test with TalkBack on a real device from the first APK: rate extremes,
  interruption, letter-sound modes, Māori words, long text.

## Phases

1. Skeleton TTS service speaking with eSpeak NG NZ + SAM; letter-sound
   modes; TalkBack-selectable.
2. Full voice catalogue (accents, variants, Flite, RHVoice), settings UI
   parity, Voice Studio effects (the DSP is already portable C).
3. Neural voices (Kiwi, KittenTTS), Play internal testing with blind
   testers, then public release.
