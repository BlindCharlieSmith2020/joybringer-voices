# Google TTS on iOS: spike notes

Goal: Google voices (as in Google TTS for NVDA) inside JoyBringer for
VoiceOver, if the engine is fast enough in a speech extension.

## What the NVDA add-on does
- Add-on code GPL-2.0 (phamhungvuong302/Google-TTS-For-NVDA); engine is
  Google's WASM TTS engine from Chromium, BSD-3-Clause; voices (.zvoice)
  download on demand from Google's public speech CDN, not bundled.
- Windows: engine (bindings_main.wasm, ~23 MB) + compiled extension JS run
  in a background Chromium browser; a harness fakes chrome.ttsEngine and
  AudioWorklet and forwards PCM to NVDA.

## Engine C API (from Chromium chrome_tts.h)
- GoogleTtsInit(pipeline_path, path_prefix)
- GoogleTtsInstallVoice(voice_name, voice_bytes, size)
- GoogleTtsInitBuffered(text_jspb, speaker_params_jspb, lens...)
- GoogleTtsReadBuffered() -> status; audio via event buffer
  (GoogleTtsGetEventBufferPtr/Len), timepoints getters, FinalizeBuffered.

## iOS route
1. Fetch engine files at build time (pinned, like Piper/Kiwi), never commit
   the 23 MB wasm. Ship bindings_main.js + wasm in the extension bundle.
2. Run under JavaScriptCore in the speech extension with a minimal fake
   browser environment (window/self, timers, console, fetch from bundle /
   app-group voice files). No AudioWorklet: call the buffered C API through
   the Emscripten Module and pull PCM out of the event buffer.
3. Voice manager in the app: download .zvoice packages from Google's CDN
   into the app group (keychain fallback does not apply; large files need
   the app group, so Sideloadly installs may be app-only until tested).
4. Measure on device: cold start, time to first audio, RTF at VoiceOver
   rates, memory. Extensions get no JIT, so JavaScriptCore runs the wasm
   interpreted/LLInt-style; if too slow, try a native wasm interpreter
   (wasm3) or drop the idea.

## Risks
- Extension memory limit vs 23 MB wasm + voice package.
- Text/speaker params are JSPB (protobuf) built by the compiled JS;
  reusing that layer may be easier than reimplementing it.
- Google CDN terms for voice downloads outside Chrome/Android.
- App Store review: downloadable voice data is fine (like Piper models),
  but no downloaded executable code; wasm is data for JSC, keep it bundled.

## First test
One English voice, one sentence, in the extension, timed. Pass = first
audio under ~300 ms warm and faster than real time at 2x rate.
