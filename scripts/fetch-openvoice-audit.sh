#!/usr/bin/env bash
# Download the pinned Q-P1NG OpenVoice V2 Q8 export for an opt-in audit build.
# The files are unchanged copies of the TigreGotico export; see PROVENANCE.md.
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
# Q-P1NG repository commit containing the unchanged export files.
REV=9383bf8b636a05319f94a4bb181777f32f6f8dfd
BASE="https://huggingface.co/Q-P1NG/openvoice-v2-onnx/resolve/$REV"
OUT=ExtraResources/openvoice
mkdir -p "$OUT"
fetch() {
  local file="$1" sha="$2"
  curl -fL --retry 4 -o "$OUT/$file" "$BASE/$file"
  echo "$sha  $OUT/$file" | shasum -a 256 -c -
}
fetch tone_converter_q8.onnx 54ea73764c46cdbb74af2124e30cce42007045f1f5a60bd7520472f155eb6f4c
fetch tone_ref_encoder_q8.onnx 8e46097e46a68a2137acf105b58bc67cf686ec0d811c1c45ada28557a608c0e3
fetch LICENSE 137b873e75b39950448998d4b4a1812f90c505fd23922fefe0495ac27f547053
fetch PROVENANCE.md 40237288c29d999248c0896416f2e4187366f6d1b2c33922ac9f3ecfb20771ef

"${PIPER_WORK:-.piper-work}/venv/bin/python" - "$OUT" "$REV" <<'PY'
import json, os, sys, hashlib
import onnx
out, revision = sys.argv[1:]
files = {}
for name in sorted(os.listdir(out)):
    path = os.path.join(out, name)
    if os.path.isfile(path):
        files[name] = {"bytes": os.path.getsize(path), "sha256": hashlib.sha256(open(path, "rb").read()).hexdigest()}

def graph(name):
    model = onnx.load(os.path.join(out, name))
    def value(v):
        t = v.type.tensor_type
        dims = []
        for d in t.shape.dim:
            dims.append(d.dim_value if d.dim_value else (d.dim_param or "dynamic"))
        return {"name": v.name, "dtype": t.elem_type, "shape": dims}
    return {
        "ir_version": model.ir_version,
        "opset": [o.version for o in model.opset_import],
        "inputs": [value(v) for v in model.graph.input],
        "outputs": [value(v) for v in model.graph.output],
        "nodes": len(model.graph.node),
    }
manifest = {
    "schema": 1,
    "provider": "Q-P1NG/openvoice-v2-onnx",
    "revision": revision,
    "license": "MIT (OpenVoice V2; see bundled LICENSE and PROVENANCE.md)",
    "sample_rate": 22050,
    "stft": {"fft": 1024, "hop": 256, "window": 1024, "padding": 384, "bins": 513},
    "models": files,
    "graphs": {
        "tone_converter_q8.onnx": graph("tone_converter_q8.onnx"),
        "tone_ref_encoder_q8.onnx": graph("tone_ref_encoder_q8.onnx"),
    },
    "runtime_status": "audit-only; conversion is not enabled in this prototype",
}
with open(os.path.join(out, "AUDIT-MANIFEST.json"), "w", encoding="utf-8") as f:
    json.dump(manifest, f, indent=2, sort_keys=True)
    f.write("\n")
print(json.dumps(manifest, indent=2))
PY
sha256sum "$OUT"/*
