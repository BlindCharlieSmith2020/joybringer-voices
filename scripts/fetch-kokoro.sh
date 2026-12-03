#!/usr/bin/env bash
# Download the Kokoro-82M int8 ONNX model and the American/British English voice
# style files (Apache-2.0) into ExtraResources/kokoro, pinned by commit.
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
# The default CI and IPA builds leave this script unused (JB_ENABLE_KOKORO=0).
# Run it only when building with JB_ENABLE_KOKORO=1.
cd "$(dirname "$0")/.."
REV=1939ad2a8e416c0acfeecc08a694d14ef25f2231
BASE=https://huggingface.co/onnx-community/Kokoro-82M-v1.0-ONNX/resolve/$REV
MODEL_SHA=fbae9257e1e05ffc727e951ef9b9c98418e6d79f1c9b6b13bd59f5c9028a1478
OUT=ExtraResources/kokoro
mkdir -p "$OUT/voices"
if [ ! -f "$OUT/model_quantized.onnx" ]; then
  curl -fL --retry 4 -o "$OUT/model_quantized.onnx" "$BASE/onnx/model_quantized.onnx"
fi
echo "$MODEL_SHA  $OUT/model_quantized.onnx" | shasum -a 256 -c -
for v in af_heart af_alloy af_aoede af_bella af_jessica af_kore af_nicole af_nova af_river af_sarah af_sky \
         am_adam am_echo am_eric am_fenrir am_liam am_michael am_onyx am_puck am_santa \
         bf_alice bf_emma bf_isabella bf_lily bm_daniel bm_fable bm_george bm_lewis; do
  [ -f "$OUT/voices/$v.bin" ] || curl -fL --retry 4 -o "$OUT/voices/$v.bin" "$BASE/voices/$v.bin"
  test "$(wc -c < "$OUT/voices/$v.bin" | tr -d ' ')" = 522240
done
curl -fL --retry 4 -o "$OUT/LICENSE-Kokoro-Apache-2.0.txt" https://www.apache.org/licenses/LICENSE-2.0.txt
echo "kokoro ready: $(du -sh "$OUT" | cut -f1)"
