#!/usr/bin/env bash
# Fetch the third-party engines at pinned commits into third_party/.
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
set -x
trap 'echo "fetch-third-party FAILED at line $LINENO" >&2' ERR
echo "fetch-third-party: bash $BASH_VERSION on $(uname -srm)"
cd "$(dirname "$0")/.."
ESPEAK_REPO=https://github.com/BlindCharlieSmith2020/espeak-ng-charlie.git
ESPEAK_COMMIT=98eed3cc1328d43b068b090a514c6717c8c95c33
FLITE_REPO=https://github.com/festvox/flite.git
FLITE_COMMIT=6c9f20dc915b17f5619340069889db0aa007fcdc
mkdir -p third_party
fetch() { # dir repo commit
  if [ ! -d "third_party/$1/.git" ]; then
    git init -q "third_party/$1"
    git -C "third_party/$1" remote add origin "$2"
  fi
  git -C "third_party/$1" fetch -q --depth 1 origin "$3"
  git -C "third_party/$1" checkout -q FETCH_HEAD
}
fetch espeak-ng "$ESPEAK_REPO" "$ESPEAK_COMMIT"
fetch flite "$FLITE_REPO" "$FLITE_COMMIT"
# SVOX Pico (Apache-2.0) rides along here so CI fetches it without a
# workflow change; see scripts/fetch-pico.sh.
bash scripts/fetch-pico.sh
echo "third_party ready"
