#!/usr/bin/env bash
# Fetch SVOX Pico (Apache-2.0) at a pinned commit and stage its voice data
# in ExtraResources/pico. Code and lingware come from the AOSP external/svox
# tree as mirrored by ihuguet/picotts (formerly naggety/picotts; the
# Debian/Alpine picotts source). The lingware binaries are not loose files:
# each language ships as PicoLangInstaller<Lang>/res/raw/svoxlangpack.zip
# containing <lang>_ta.bin and <lang>_<voice>_sg.bin.
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
set -x
trap 'echo "fetch-pico FAILED at line $LINENO" >&2' ERR
cd "$(dirname "$0")/.."
COMMIT=21089d223e177ba3cb7e385db8613a093dff74b5
D=third_party/picotts
mkdir -p third_party
if [ ! -d "$D/.git" ]; then
  git init -q "$D"
  git -C "$D" remote add origin https://github.com/ihuguet/picotts.git
fi
git -C "$D" fetch -q --depth 1 origin "$COMMIT"
git -C "$D" checkout -q FETCH_HEAD
OUT=ExtraResources/pico
rm -rf "$OUT"
mkdir -p "$OUT"
# All six languages (~1 MB each): en-GB, en-US, de-DE, es-ES, fr-FR, it-IT.
for zip in "$D"/PicoLangInstaller*/res/raw/svoxlangpack.zip; do
  unzip -q -o "$zip" -d "$OUT"
done
# Fail loudly if the expected lingware did not arrive.
for f in en-GB_ta.bin en-GB_kh0_sg.bin en-US_ta.bin en-US_lh0_sg.bin \
         de-DE_ta.bin de-DE_gl0_sg.bin es-ES_ta.bin es-ES_zl0_sg.bin \
         fr-FR_ta.bin fr-FR_nk0_sg.bin it-IT_ta.bin it-IT_cm0_sg.bin; do
  if [ ! -s "$OUT/$f" ]; then
    echo "fetch-pico: missing $OUT/$f" >&2
    ls -la "$OUT" >&2
    exit 1
  fi
done
cp "$D/pico/lib/NOTICE" "$OUT/LICENSE-Pico-Apache-2.0.txt"
echo "pico ready: $(du -sh "$OUT" | cut -f1), $(ls "$OUT" | wc -l | tr -d ' ') files"
