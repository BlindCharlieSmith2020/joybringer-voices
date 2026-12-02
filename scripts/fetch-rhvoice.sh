#!/usr/bin/env bash
# Fetch RHVoice at a pinned commit plus ONLY the redistributable English voices,
# and stage the runtime data in ExtraResources/rhvoice.
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
COMMIT=8a819d0b481bb40c4c62f5293d1997e5918625c9
D=third_party/RHVoice
mkdir -p third_party
if [ ! -d "$D/.git" ]; then
  git init -q "$D"
  git -C "$D" remote add origin https://github.com/RHVoice/RHVoice.git
fi
git -C "$D" fetch -q --depth 1 origin "$COMMIT"
git -C "$D" checkout -q FETCH_HEAD
# Voices that allow redistribution in a GPL app (see NOTICE.txt). Excluded on
# purpose: Evgeniy-Eng and Lyubov (CC BY-NC-ND 4.0).
VOICES="slt bdl clb alan ksp dasha-eng"
PATHS="data/languages/English src/third-party/utf8 src/third-party/rapidxml"
for v in $VOICES; do PATHS="$PATHS data/voices/$v"; done
for p in $PATHS; do
  if git -C "$D" config -f .gitmodules --get-regexp '^submodule\..*\.path$' | grep -q " $p\$"; then
    git -C "$D" submodule update --init --depth 1 -- "$p"
  fi
done
OUT=ExtraResources/rhvoice
rm -rf "$OUT"
mkdir -p "$OUT/languages" "$OUT/voices"
cp -R "$D/data/languages/English" "$OUT/languages/English"
for v in $VOICES; do
  mkdir -p "$OUT/voices/$v"
  cp "$D/data/voices/$v"/voice.info "$D/data/voices/$v"/voice.params "$OUT/voices/$v/"
  cp -R "$D/data/voices/$v/24000" "$OUT/voices/$v/24000"
  for f in README.md Readme-en.txt license LICENSE; do [ -f "$D/data/voices/$v/$f" ] && cp "$D/data/voices/$v/$f" "$OUT/voices/$v/$f" || true; done
done
cp "$D/licenses/by-sa-4.0.txt" "$OUT/LICENSE-CC-BY-SA-4.0.txt"
cp "$D/LICENSE.md" "$OUT/LICENSE-RHVoice.md"
echo "rhvoice ready: $(du -sh "$OUT" | cut -f1)"
