# More open-source engines: shortlist

JoyBringer already ships eSpeak NG, NV Speech Player, Flite, RHVoice,
Piper (Kiwi), Kokoro (optional build), and SAM. Candidates to add next,
judged on licence clarity, size, latency for VoiceOver, and iOS/Android
portability:

| Engine | Licence | Size / speed | Notes |
| --- | --- | --- | --- |
| KittenTTS (nano/pico) | Apache-2.0 | ~25 MB int8 nano, ONNX | Smallest neural option; 8 voices. Best next neural engine: fits the existing ONNX Runtime path used by Kiwi/Kokoro. |
| Matcha-TTS + Vocos | Apache-2.0 / MIT | ~130 MB via sherpa-onnx | Fast (RTF ~0.08 on iPad in published benchmarks), good quality. Heavier than Kitten. |
| sherpa-onnx runtime | Apache-2.0 | runtime + model | One runtime for Piper/Matcha/Kokoro/Pocket models on iOS and Android; would simplify the Android port. Models keep their own licences. |
| Pocket TTS (Kyutai) | MIT code, CC-BY-4.0 weights | 100M params, streaming, ~200 ms first chunk on desktop | Lovely latency, but RAM (~600 MB) is risky inside a VoiceOver extension. |
| SVOX Pico | Apache-2.0 | a few MB, C | The classic Android voice; tiny and instant. Good retro/screen-reader option, dated quality. |
| MBROLA voices | AGPL-3.0 engine, per-voice terms | small | Diphone voices via eSpeak NG; voice licences vary, check each one. |
| DECtalk | **unclear** | small, C, iOS builds exist | The beloved Perfect Paul. Source is public, but its licence is unclassified (NOASSERTION) and rights are disputed, so do not bundle it until that is clarified in writing. |
| SharpVoxTTS | MIT | small, C++ | New experimental formant synth based on published papers; promising DECtalk-flavoured alternative with a clean licence. Watch maturity. |

Recommended order: KittenTTS nano first (small, Apache-2.0, ONNX like Kiwi),
then Pico for a tiny instant voice, then Matcha if size budget allows.
DECtalk only with a clarified licence.
