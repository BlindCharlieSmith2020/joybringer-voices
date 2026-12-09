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
