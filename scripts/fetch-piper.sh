#!/usr/bin/env bash
# Kiwi voice: download Piper's en_GB-vctk-medium (CC BY 4.0, rhasspy/piper-voices,
# pinned revision), check it, and convert it to float16 to halve its size.
# Speaker p335 (id 42) is the New Zealand female; p374 (id 25) the male.
# Needs python3 with onnx and onnxruntime (made in a venv here).
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
REV=7e394cbe8861b97c4b4bccbae60f2ce57dcd916f
BASE=https://huggingface.co/rhasspy/piper-voices/resolve/$REV/en/en_GB/vctk/medium
SHA=fc3d92d266b1a6c03af2a38215e0eee430ca7fb360f641d7c3dcb17c7670c0f3
OUT=ExtraResources/piper
WORK=${PIPER_WORK:-.piper-work}
mkdir -p "$OUT" "$WORK"
[ -f "$WORK/en_GB-vctk-medium.onnx" ] || curl -fL --retry 4 -o "$WORK/en_GB-vctk-medium.onnx" "$BASE/en_GB-vctk-medium.onnx"
echo "$SHA  $WORK/en_GB-vctk-medium.onnx" | shasum -a 256 -c -
curl -fL --retry 4 -o "$OUT/en_GB-vctk-medium.onnx.json" "$BASE/en_GB-vctk-medium.onnx.json"
curl -fL --retry 4 -o "$OUT/MODEL_CARD.txt" "$BASE/MODEL_CARD"
if [ ! -x "$WORK/venv/bin/python" ]; then
  python3 -m venv "$WORK/venv"
  "$WORK/venv/bin/pip" install -q "onnx>=1.17,<2" "onnxruntime>=1.20,<2" numpy
fi
"$WORK/venv/bin/python" - "$WORK/en_GB-vctk-medium.onnx" "$OUT/en_GB-vctk-medium-fp16.onnx" <<'PY'
import sys, onnx, numpy as np, onnxruntime as ort
from onnxruntime.transformers.float16 import convert_float_to_float16
src, dst = sys.argv[1], sys.argv[2]
m = onnx.load(src)
# Keep random and numerically delicate ops in float32.
m16 = convert_float_to_float16(m, keep_io_types=True,
        op_block_list=["RandomNormalLike", "CumSum", "Range", "Softplus", "Exp", "Pow", "Erf"])
onnx.save(m16, dst)
s = ort.InferenceSession(dst)
ids = np.array([[1, 0, 20, 0, 59, 0, 3, 0, 14, 0, 2]], dtype=np.int64)
for sid in (42, 25):
    o = s.run(None, {"input": ids, "input_lengths": np.array([ids.shape[1]], dtype=np.int64),
                     "scales": np.array([0.333, 1.0, 0.5], dtype=np.float32),
                     "sid": np.array([sid], dtype=np.int64)})[0]
    assert o.size > 1000 and np.isfinite(o).all(), sid
print("fp16 model ok:", dst)
PY
cat > "$OUT/ATTRIBUTION.txt" <<'TXT'
Kiwi voices: Piper voice en_GB-vctk-medium by Michael Hansen (rhasspy/piper-voices),
fine-tuned from the hifi_tts_92 base model, trained on the CSTR VCTK Corpus 0.92
(Christophe Veaux, Junichi Yamagishi, Kirsten MacDonald, University of Edinburgh, CSTR).
Licence: Creative Commons Attribution 4.0 International (CC BY 4.0),
https://creativecommons.org/licenses/by/4.0/
Changes: converted from float32 to float16 for size; used speakers p335 (id 42) and p374 (id 25).
Source: https://huggingface.co/rhasspy/piper-voices/tree/main/en/en_GB/vctk/medium
TXT
shasum -a 256 "$OUT/en_GB-vctk-medium-fp16.onnx"
echo "piper ready: $(du -sh "$OUT" | cut -f1)"
