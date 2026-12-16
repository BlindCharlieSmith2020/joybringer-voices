#!/usr/bin/env bash
# Fetch SVOX Pico (Apache-2.0) at a pinned commit and stage its voice data
# in ExtraResources/pico. Code and lingware come from the AOSP external/svox
# tree as mirrored by naggety/picotts (the Debian/Alpine picotts source).
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
COMMIT=21089d223e177ba3cb7e385db8613a093dff74b5
D=third_party/picotts
mkdir -p third_party
if [ ! -d "$D/.git" ]; then
  git init -q "$D"
  git -C "$D" remote add origin https://github.com/naggety/picotts.git
fi
git -C "$D" fetch -q --depth 1 origin "$COMMIT"
git -C "$D" checkout -q FETCH_HEAD
OUT=ExtraResources/pico
rm -rf "$OUT"
mkdir -p "$OUT"
# All six languages (~1 MB each): en-GB, en-US, de-DE, es-ES, fr-FR, it-IT.
cp "$D"/pico/lang/*_ta.bin "$D"/pico/lang/*_sg.bin "$OUT/"
cp "$D/pico/lib/NOTICE" "$OUT/LICENSE-Pico-Apache-2.0.txt"
echo "pico ready: $(du -sh "$OUT" | cut -f1), $(ls "$OUT" | wc -l | tr -d ' ') files"
