#!/usr/bin/env python3
# JoyBringer Voices NVDA add-on builder.
# Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
# SPDX-License-Identifier: GPL-2.0-or-later
"""Fetch Piper (Windows) + the Kiwi model and package joyBringerVoices.nvda-addon.

Pinned: Piper 2023.11.14-2 (MIT, rhasspy/piper); model en_GB-vctk-medium at
the same piper-voices revision and SHA-256 as scripts/fetch-piper.sh
(CC BY 4.0). Run anywhere: python3 nvda/build_addon.py
"""
import hashlib
import io
import os
import shutil
import urllib.request
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
# piper1-gpl (GPL-3.0-or-later) handles this model's multi-codepoint
# diphthong phonemes (aɪ, aʊ, ...); the old rhasspy piper.exe does not.
WHEELS = [
    ("piper-tts", "1.9.1", "cp39-abi3-win_amd64"),
    ("onnxruntime", "1.32.0", "cp313-cp313-win_amd64"),
    ("pathvalidate", "3.3.1", "py3-none-any"),
]
MODEL_REV = "7e394cbe8861b97c4b4bccbae60f2ce57dcd916f"
MODEL_BASE = ("https://huggingface.co/rhasspy/piper-voices/resolve/%s/"
              "en/en_GB/vctk/medium" % MODEL_REV)
MODEL_SHA = "fc3d92d266b1a6c03af2a38215e0eee430ca7fb360f641d7c3dcb17c7670c0f3"
PTTS_URL = ("https://github.com/gradium-ai/xn-ptts/releases/download/"
            "v0.8.5/ptts-0.8.5-x86_64-pc-windows-msvc.zip")
PHONON_REV = "92741c5b07d085ff840e26fea8ce43110b87852f"
PHONON_BASE = ("https://huggingface.co/gradium/phonon-31m-en/resolve/%s"
               % PHONON_REV)
PHONON_FILES = ["config.json", "tokenizer.json", "model.q8.gguf",
                "default-voice.safetensors"]
ATTRIBUTION = """Kiwi voices: Piper voice en_GB-vctk-medium by Michael Hansen (rhasspy/piper-voices),
trained on the CSTR VCTK Corpus 0.92 (Christophe Veaux, Junichi Yamagishi,
Kirsten MacDonald, University of Edinburgh, CSTR).
Licence: Creative Commons Attribution 4.0 International (CC BY 4.0),
https://creativecommons.org/licenses/by/4.0/
Speakers used: p335 (id 42, Kiwi) and p374 (id 25, Kiwi Bloke).
Piper engine: piper1-gpl, GPL-3.0-or-later, https://github.com/OHF-Voice/piper1-gpl
eSpeak NG phonemisation data: GPL-3.0-or-later, https://github.com/espeak-ng/espeak-ng
Phonon voices: Gradium Phonon 31M English (Apache-2.0),
https://huggingface.co/gradium/phonon-31m-en
ptts runtime: MIT OR Apache-2.0, https://github.com/gradium-ai/xn-ptts
"""


def fetch(url):
    print("fetch", url)
    with urllib.request.urlopen(url) as r:
        return r.read()


def main():
    stage = os.path.join(HERE, "build", "addon")
    if os.path.isdir(stage):
        shutil.rmtree(stage)
    shutil.copytree(os.path.join(HERE, "addon"), stage,
                    ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
    data = os.path.join(stage, "joyBringerLib", "data")
    os.makedirs(data)

    import json as _json
    vendor = os.path.join(stage, "joyBringerLib", "vendor")
    os.makedirs(vendor)
    for pkg, version, tag in WHEELS:
        meta = _json.loads(fetch(
            "https://pypi.org/pypi/%s/%s/json" % (pkg, version)))
        url = next(f["url"] for f in meta["urls"] if tag in f["filename"])
        wheel = zipfile.ZipFile(io.BytesIO(fetch(url)))
        for name in wheel.namelist():
            if ".dist-info/" in name or name.endswith("/"):
                continue
            dest = os.path.join(vendor, name)
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            with open(dest, "wb") as f:
                f.write(wheel.read(name))

    model = fetch(MODEL_BASE + "/en_GB-vctk-medium.onnx")
    digest = hashlib.sha256(model).hexdigest()
    assert digest == MODEL_SHA, "model SHA mismatch: %s" % digest
    with open(os.path.join(data, "en_GB-vctk-medium.onnx"), "wb") as f:
        f.write(model)
    with open(os.path.join(data, "en_GB-vctk-medium.onnx.json"), "wb") as f:
        f.write(fetch(MODEL_BASE + "/en_GB-vctk-medium.onnx.json"))
    ptts_zip = zipfile.ZipFile(io.BytesIO(fetch(PTTS_URL)))
    for name in ptts_zip.namelist():
        if name.endswith("ptts.exe"):
            with open(os.path.join(data, "ptts.exe"), "wb") as f:
                f.write(ptts_zip.read(name))
    phonon_dir = os.path.join(data, "phonon")
    os.makedirs(phonon_dir)
    for fn in PHONON_FILES:
        with open(os.path.join(phonon_dir, fn), "wb") as f:
            f.write(fetch(PHONON_BASE + "/" + fn))
    with open(os.path.join(data, "ATTRIBUTION.txt"), "w") as f:
        f.write(ATTRIBUTION)

    out = os.path.join(HERE, "joyBringerVoices-1.5.5.nvda-addon")
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for root, _dirs, files in os.walk(stage):
            for fn in files:
                path = os.path.join(root, fn)
                z.write(path, os.path.relpath(path, stage))
    print("built", out, os.path.getsize(out), "bytes")


if __name__ == "__main__":
    main()
