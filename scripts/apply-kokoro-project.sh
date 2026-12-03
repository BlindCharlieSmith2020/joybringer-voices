#!/usr/bin/env bash
# Patch the default (no-Kokoro) project.yml so it bundles the Kokoro model and
# links ONNX Runtime. Run this only when JB_ENABLE_KOKORO=1, after fetch-kokoro.sh
# and after the ONNX Runtime archive has been unpacked into ort/.
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - <<'PY'
from pathlib import Path
p = Path("project.yml")
s = p.read_text()
old_ld = '    OTHER_LDFLAGS: ["-ljbvengine", "-lc++"]'
new_ld = (
    '    OTHER_LDFLAGS: ["-ljbvengine", "-lc++", "-framework", "onnxruntime"]\n'
    '    FRAMEWORK_SEARCH_PATHS: $(SRCROOT)/ort/onnxruntime.xcframework/ios-arm64'
)
if old_ld not in s:
    raise SystemExit("project.yml: expected default OTHER_LDFLAGS; already patched?")
s = s.replace(old_ld, new_ld, 1)
old_res = """      - path: ExtraResources/rhvoice
        type: folder
        buildPhase: resources"""
new_res = """      - path: ExtraResources/kokoro
        type: folder
        buildPhase: resources
      - path: ExtraResources/rhvoice
        type: folder
        buildPhase: resources"""
if old_res not in s:
    raise SystemExit("project.yml: expected default rhvoice resource entry")
s = s.replace(old_res, new_res, 1)
p.write_text(s)
print("project.yml: Kokoro resources and ONNX Runtime enabled")
PY
