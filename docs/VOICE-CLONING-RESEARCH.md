# On-device voice cloning: research notes (December 2026)

JoyBringer Voices 1.4.0 ships a **matched voice**: measured pitch, size and EQ applied
to a built-in voice. It is not a clone. These notes cover what a true on-device clone
would need, with licences that fit GPL-2.0-or-later and no API keys or cloud.

| Option | Licence | What it needs on device | Verdict |
| --- | --- | --- | --- |
| OpenVoice v2 tone-colour converter (myshell-ai) | MIT | Reference encoder (about 2 to 3 MB) and converter (about 122 MB as FP32, about 39 MB as INT8, from community ONNX exports). Input is a linear STFT (513 bins); output is a waveform. | **Best next step.** ONNX Runtime is already in the app for the Kiwi voices. It would be applied after Kiwi or Kokoro output. Risks: IPA size (+40 MB), memory and latency inside the speech extension. Needs testing on an A19 or M3 before it goes into VoiceOver. |
| kNN-VC (bshall) | MIT | WavLM-Large encoder (about 1.2 GB FP32) and HiFi-GAN vocoder, plus a matching set of a few minutes of the target voice | Too big for the IPA and the voice extension's memory |
| Seed-VC | GPL-3.0 | Diffusion model, several hundred MB, slow | Too heavy for real-time VoiceOver |
| RVC | MIT | Per-voice training on about 10 minutes of audio | Not zero-shot. Training would happen off the device. |

Plan for a later build: add the INT8 OpenVoice converter behind a build flag (like
JB_ENABLE_KOKORO). Run it in the app first, turning a recording into a saved
256-number tone embedding. In the extension, convert each sentence of the Kiwi voice
with that embedding, then run the Voice Studio effects. Keep the matched-voice path as
the fallback when memory is tight. The consent switch stays required.


## Apple runtime references checked for the A19 Pro pipeline

- Core ML overview: https://developer.apple.com/documentation/coreml
- Apple on-device model deployment: https://developer.apple.com/videos/play/wwdc2024/10161/
- Custom speech synthesizer: https://developer.apple.com/documentation/avfaudio/creating-a-custom-speech-synthesizer
- Speech synthesis provider audio unit: https://developer.apple.com/documentation/avfaudio/avspeechsynthesissprovideraudiounit
- Core ML model size reduction: https://developer.apple.com/documentation/coreml/reducing-the-size-of-your-core-ml-app

The project already links ONNX Runtime for the Kiwi voice and has an existing optional Kokoro model flag. The selected implementation direction is a consent-gated neural profile plus a local tone-colour conversion runtime. The first code phase should add versioned profile storage, runtime capability checks, deterministic validation and a fallback to the existing matched-voice path. It must not claim that an acoustic descriptor alone is a human clone; real conversion requires bundled model weights and an explicit model license.

## Implemented first pipeline slice

JoyBringer now has a model-neutral `NeuralVoiceProfile` contract with schema versioning, a fixed 256-value normalized embedding, finite-value and duration checks, explicit consent confirmation and consent timestamp, backend identity, and strict decoding. `StudioVoice` can persist an optional neural profile as a new `neural` kind while all older effects and recording voices continue to decode unchanged. The VoiceOver path recognizes a valid neural profile, but intentionally uses the existing Kiwi Piper voice as its fallback because no licensed converter weights are bundled yet. This is a safety and honesty boundary: the profile format is implemented, but this build does not claim to perform human-voice conversion.

The next gate is to select and verify a redistributable OpenVoice-compatible export, record its exact input/output tensors and license, then implement an ONNX/Core ML adapter behind a feature flag. That adapter must be measured on a real A19 Pro device for memory, first-sentence latency, sustained latency, and cancellation behavior before it replaces the fallback. The default IPA should remain model-free until those checks pass.
