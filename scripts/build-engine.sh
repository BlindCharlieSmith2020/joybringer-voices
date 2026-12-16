#!/usr/bin/env bash
# Build libjbvengine.a (eSpeak NG + NV Speech Player + Flite + JoyBringer wrapper).
# Usage: scripts/build-engine.sh <out-dir> [ios|host]
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
trap 'echo "build-engine FAILED at line $LINENO" >&2' ERR
cd "$(dirname "$0")/.."
ROOT=$PWD
OUT=${1:-out-engine}
TARGET=${2:-host}
mkdir -p "$OUT/obj"
OUT=$(cd "$OUT" && pwd)

if [ "$TARGET" = ios ]; then
  SDK=$(xcrun --sdk iphoneos --show-sdk-path)
  CC="$(xcrun --sdk iphoneos -f clang) -isysroot $SDK -arch arm64 -miphoneos-version-min=16.0"
  CXX="$(xcrun --sdk iphoneos -f clang++) -isysroot $SDK -arch arm64 -miphoneos-version-min=16.0 -stdlib=libc++"
  AR="$(xcrun --sdk iphoneos -f ar)"
  RANLIB="$(xcrun --sdk iphoneos -f ranlib)"
else
  CC=${CC:-cc}; CXX=${CXX:-c++}; AR=${AR:-ar}; RANLIB=${RANLIB:-ranlib}
fi
OPT="-O2 -fPIC -DNDEBUG"

E=$ROOT/third_party/espeak-ng
F=$ROOT/third_party/flite
CFG=$OUT/espeak-config
mkdir -p "$CFG"
cat > "$CFG/config.h" <<'CFGEOF'
#define HAVE_MKSTEMP 1
#define HAVE_NBTOOL_CONFIG_H 0
#define HAVE_DECL_OPTRESET 0
#define HAVE_SYS_ENDIAN_H 0
#define HAVE_ISWBLANK 1
#define USE_ASYNC 0
#define USE_KLATT 1
#define USE_LIBPCAUDIO 0
#define USE_LIBSONIC 0
#define USE_MBROLA 0
#define USE_SPEECHPLAYER 1
#define PACKAGE_VERSION "1.53.0-charlie"
#define PATH_ESPEAK_DATA "/nonexistent/espeak-ng-data"
CFGEOF
cat > "$CFG/jbv_endian.h" <<'ENDEOF'
/* Byte-order helpers for Apple SDKs that lack le16toh and friends. */
#ifdef __APPLE__
#include <libkern/OSByteOrder.h>
#ifndef le16toh
#define le16toh(x) OSSwapLittleToHostInt16(x)
#endif
#ifndef le32toh
#define le32toh(x) OSSwapLittleToHostInt32(x)
#endif
#ifndef be16toh
#define be16toh(x) OSSwapBigToHostInt16(x)
#endif
#ifndef be32toh
#define be32toh(x) OSSwapBigToHostInt32(x)
#endif
#endif
ENDEOF

ESPEAK_INC="-I$CFG -I$E/src/include -I$E/src/include/compat -I$E/src/ucd-tools/src/include -I$E/src/speechPlayer/include -I$E/src/libespeak-ng"
ESPEAK_DEFS="-include $CFG/jbv_endian.h -DLIBESPEAK_NG_EXPORT=1 -fvisibility=hidden -fwrapv -w"
FLITE_INC="-I$F/include -I$F/lang/usenglish -I$F/lang/cmulex"
FLITE_DEFS="-DCST_AUDIO_NONE -DCST_NO_SOCKETS -w"

objs=()
compile() { # cc flags src
  local cc=$1 flags=$2 src=$3
  local obj="$OUT/obj/$(echo "${src#$ROOT/}" | tr '/' '_').o"
  if [ ! -f "$obj" ] || [ "$src" -nt "$obj" ]; then
    eval "$cc $OPT $flags -c \"$src\" -o \"$obj\""
  fi
  objs+=("$obj")
}

for f in common mnemonics error ieee80 compiledata compiledict dictionary encoding intonation \
         langopts numbers phoneme phonemelist readclause setlengths soundicon spect ssml synthdata \
         synthesize tr_languages translate translateword voices wavegen speech espeak_api klatt sPlayer; do
  compile "$CC" "$ESPEAK_INC $ESPEAK_DEFS" "$E/src/libespeak-ng/$f.c"
done
for f in case categories ctype proplist scripts tostring; do
  compile "$CC" "$ESPEAK_INC -w" "$E/src/ucd-tools/src/$f.c"
done
for f in frame speechPlayer speechWaveGenerator; do
  compile "$CXX" "-I$E/src/speechPlayer/include -w -fvisibility=hidden" "$E/src/speechPlayer/src/$f.cpp"
done

# Flite core (no audio devices, posix mmap) and the US English voices.
FLITE_SRCS=$(cd "$F" && ls src/cg/*.c src/hrg/*.c src/lexicon/*.c src/regex/*.c src/speech/*.c \
  src/stats/*.c src/synth/*.c src/wavesynth/*.c \
  src/utils/cst_alloc.c src/utils/cst_error.c src/utils/cst_features.c src/utils/cst_endian.c \
  src/utils/cst_socket.c src/utils/cst_string.c src/utils/cst_tokenstream.c src/utils/cst_val.c \
  src/utils/cst_val_const.c src/utils/cst_val_user.c src/utils/cst_args.c src/utils/cst_url.c \
  src/utils/cst_wchar.c src/utils/cst_file_stdio.c src/utils/cst_mmap_posix.c \
  src/audio/au_none.c src/audio/au_streaming.c src/audio/audio.c \
  )
FLITE_SRCS="$FLITE_SRCS lang/cmu_us_awb/cmu_us_awb.c lang/cmu_us_awb/cmu_us_awb_cg.c lang/cmu_us_awb/cmu_us_awb_cg_durmodel.c lang/cmu_us_awb/cmu_us_awb_cg_f0_trees.c
  lang/cmu_us_awb/cmu_us_awb_cg_phonestate.c lang/cmu_us_awb/cmu_us_awb_cg_single_mcep_trees.c lang/cmu_us_awb/cmu_us_awb_cg_single_params.c lang/cmu_us_awb/cmu_us_awb_spamf0_accent.c
  lang/cmu_us_awb/cmu_us_awb_spamf0_accent_params.c lang/cmu_us_awb/cmu_us_awb_spamf0_phrase.c lang/cmu_us_kal/cmu_us_kal.c lang/cmu_us_kal/cmu_us_kal_diphone.c
  lang/cmu_us_kal/cmu_us_kal_lpc.c lang/cmu_us_kal/cmu_us_kal_res.c lang/cmu_us_kal/cmu_us_kal_residx.c lang/cmu_us_kal/cmu_us_kal_ressize.c
  lang/cmu_us_kal16/cmu_us_kal16.c lang/cmu_us_kal16/cmu_us_kal16_diphone.c lang/cmu_us_kal16/cmu_us_kal16_lpc.c lang/cmu_us_kal16/cmu_us_kal16_res.c
  lang/cmu_us_kal16/cmu_us_kal16_residx.c lang/cmu_us_rms/cmu_us_rms.c lang/cmu_us_rms/cmu_us_rms_cg.c lang/cmu_us_rms/cmu_us_rms_cg_durmodel.c
  lang/cmu_us_rms/cmu_us_rms_cg_f0_trees.c lang/cmu_us_rms/cmu_us_rms_cg_phonestate.c lang/cmu_us_rms/cmu_us_rms_cg_single_mcep_trees.c lang/cmu_us_rms/cmu_us_rms_cg_single_params.c
  lang/cmu_us_rms/cmu_us_rms_spamf0_accent.c lang/cmu_us_rms/cmu_us_rms_spamf0_accent_params.c lang/cmu_us_rms/cmu_us_rms_spamf0_phrase.c lang/cmu_us_slt/cmu_us_slt.c
  lang/cmu_us_slt/cmu_us_slt_cg.c lang/cmu_us_slt/cmu_us_slt_cg_durmodel.c lang/cmu_us_slt/cmu_us_slt_cg_f0_trees.c lang/cmu_us_slt/cmu_us_slt_cg_phonestate.c
  lang/cmu_us_slt/cmu_us_slt_cg_single_mcep_trees.c lang/cmu_us_slt/cmu_us_slt_cg_single_params.c lang/cmu_us_slt/cmu_us_slt_spamf0_accent.c lang/cmu_us_slt/cmu_us_slt_spamf0_accent_params.c
  lang/cmu_us_slt/cmu_us_slt_spamf0_phrase.c lang/cmulex/cmu_lex.c lang/cmulex/cmu_lex_data.c lang/cmulex/cmu_lex_entries.c
  lang/cmulex/cmu_lts_model.c lang/cmulex/cmu_lts_rules.c lang/cmulex/cmu_postlex.c lang/usenglish/us_aswd.c
  lang/usenglish/us_dur_stats.c lang/usenglish/us_durz_cart.c lang/usenglish/us_expand.c lang/usenglish/us_f0_model.c
  lang/usenglish/us_f0lr.c lang/usenglish/us_ffeatures.c lang/usenglish/us_gpos.c lang/usenglish/us_int_accent_cart.c
  lang/usenglish/us_int_tone_cart.c lang/usenglish/us_nums_cart.c lang/usenglish/us_phoneset.c lang/usenglish/us_phrasing_cart.c
  lang/usenglish/us_pos_cart.c lang/usenglish/us_text.c lang/usenglish/usenglish.c"
for s in $FLITE_SRCS; do
  case "$s" in *_main.c|*/flite_lang_list.c|*/flite_voice_list.c) continue;; esac
  d=$(dirname "$s")
  compile "$CC" "$FLITE_INC -I$F/$d $FLITE_DEFS" "$F/$s"
done

compile "$CC" "-I$ROOT/Engine/include $ESPEAK_INC $FLITE_INC -Wall" "$ROOT/Engine/jbv_engine.c"
compile "$CC" "-I$ROOT/Engine/include -Wall" "$ROOT/Engine/jbv_text.c"
compile "$CC" "-I$ROOT/Engine/include -Wall" "$ROOT/Engine/jbv_maori.c"
compile "$CC" "-I$ROOT/Engine/include -Wall" "$ROOT/Engine/jbv_fx.c"
# Piper/VITS runner (Kiwi voice): uses ONNX Runtime whenever its headers are given.
if [ -n "${ORT_INCLUDE:-}" ]; then
  compile "$CC" "-I$ROOT/Engine/include -I$ROOT/Engine -I$ORT_INCLUDE -DJBV_HAVE_ORT -Wall" "$ROOT/Engine/jbv_piper.c"
else
  compile "$CC" "-I$ROOT/Engine/include -I$ROOT/Engine -Wall" "$ROOT/Engine/jbv_piper.c"
fi

# Kokoro ONNX Runtime path is off unless JB_ENABLE_KOKORO=1 and ORT headers are present.
if [ "${JB_ENABLE_KOKORO:-}" = 1 ] && [ -n "${ORT_INCLUDE:-}" ]; then
  compile "$CC" "-I$ROOT/Engine/include -I$ROOT/Engine -I$ORT_INCLUDE -DJBV_HAVE_ORT -Wall" "$ROOT/Engine/jbv_kokoro.c"
else
  compile "$CC" "-I$ROOT/Engine/include -I$ROOT/Engine -Wall" "$ROOT/Engine/jbv_kokoro.c"
fi


# OpenVoice Q8 audit runner: ONNX-backed when headers are supplied, otherwise a safe stub.
if [ -n "${ORT_INCLUDE:-}" ]; then
  compile "$CC" "-I$ROOT/Engine/include -I$ROOT/Engine -I$ORT_INCLUDE -DJBV_HAVE_ORT -Wall" "$ROOT/Engine/jbv_openvoice_audit.c"
else
  compile "$CC" "-I$ROOT/Engine/include -I$ROOT/Engine -Wall" "$ROOT/Engine/jbv_openvoice_audit.c"
fi


# RHVoice core (LGPL-2.1+, GPL-3+ with MAGE; built without MAGE and without boost).
R=$ROOT/third_party/RHVoice
RHV_FLAGS=""
if [ -d "$R/src/core" ]; then
  RCFG=$OUT/rhvoice-config
  mkdir -p "$RCFG/core"
  printf '#pragma once\nconst char CONFIG_PATH[] = "/nonexistent/config";\nconst char DATA_PATH[] = "/nonexistent/data";\n' > "$RCFG/config.h"
  printf '#include "../config.h"\n' > "$RCFG/core/config.h"
  printf '#define VERSION "1.19.2-jbv"\n' > "$RCFG/rhv_defs.h"
  # Replace the one boost call in voice.cpp with plain C++.
  python3 - "$R/src/core/voice.cpp" "$RCFG/voice_patched.cpp" <<'PYEOF'
import sys
s = open(sys.argv[1], encoding="utf-8").read()
s = s.replace('#include "boost/algorithm/string.hpp"\n', '#include <algorithm>\n#include <cctype>\n')
s = s.replace('id=boost::replace_all_copy(boost::to_lower_copy(name.get(), std::locale::classic()), "-", "_");',
              '{ std::string lowered(name.get()); for (char& c : lowered) c = (c == \'-\') ? \'_\' : static_cast<char>(std::tolower(static_cast<unsigned char>(c))); id = lowered; }')
assert 'boost' not in s
open(sys.argv[2], "w", encoding="utf-8").write(s)
PYEOF
  RINC="-I$RCFG -I$R/src/include -I$R/src/include/core -I$R/src/core -I$R/src/hts_engine -I$R/src/third-party/utf8 -I$R/src/third-party/rapidxml"
  for f in "$R"/src/core/*.cpp; do
    b=$(basename "$f" .cpp)
    case "$b" in mage_hts_engine_impl|emoji_data|unidata) continue;; voice) f="$RCFG/voice_patched.cpp";; esac
    compile "$CXX" "-std=c++17 -D_LIBCPP_ENABLE_CXX17_REMOVED_FEATURES -D_LIBCPP_ENABLE_CXX17_REMOVED_UNARY_BINARY_FUNCTION -w $RINC -include $RCFG/rhv_defs.h" "$f"
  done
  for f in "$R"/src/hts_engine/HTS_*.c; do
    compile "$CC" "-w -I$R/src/include -I$R/src/hts_engine" "$f"
  done
  compile "$CXX" "-std=c++17 -D_LIBCPP_ENABLE_CXX17_REMOVED_FEATURES -D_LIBCPP_ENABLE_CXX17_REMOVED_UNARY_BINARY_FUNCTION -w $RINC -include $RCFG/rhv_defs.h" "$R/src/lib/lib.cpp"
  RHV_FLAGS="-DJBV_HAVE_RHVOICE -I$R/src/include"
fi
compile "$CC" "-I$ROOT/Engine/include $RHV_FLAGS -Wall" "$ROOT/Engine/jbv_rhvoice.c"

# SVOX Pico core (Apache-2.0, plain C) when fetched by scripts/fetch-pico.sh.
P=$ROOT/third_party/picotts/pico/lib
PICO_FLAGS=""
if [ -d "$P" ]; then
  for f in "$P"/*.c; do
    compile "$CC" "-w -I$P" "$f"
  done
  PICO_FLAGS="-DJBV_HAVE_PICO -I$P"
fi
compile "$CC" "-I$ROOT/Engine/include $PICO_FLAGS -Wall" "$ROOT/Engine/jbv_pico.c"

# Native SAM core and JoyBringer adapter. The core is built without the
# desktop executable or SDL/audio dependencies.
for s in Engine/sam/reciter.c Engine/sam/sam.c Engine/sam/render.c Engine/sam/debug.c; do
  compile "$CC" "-I$ROOT/Engine/include -I$ROOT/Engine/sam -Wall -fcommon" "$ROOT/$s"
done
compile "$CC" "-I$ROOT/Engine/include -I$ROOT/Engine/sam -Wall" "$ROOT/Engine/jbv_sam.c"

rm -f "$OUT/libjbvengine.a"
$AR rcs "$OUT/libjbvengine.a" "${objs[@]}"
$RANLIB "$OUT/libjbvengine.a" 2>/dev/null || true
echo "built $OUT/libjbvengine.a (${#objs[@]} objects)"
