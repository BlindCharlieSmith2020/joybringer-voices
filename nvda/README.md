# JoyBringer Voices for NVDA

NVDA add-on with all 40 Kiwi variants from JoyBringer Voices 1.5: Kiwi and
Kiwi Bloke, Spoonerbot / Backwards Spelled / Backwards Sound (female and
male), the eight Voice Studio presets and eight Feelings on both voices.

Build the installable add-on (downloads pinned Piper for Windows and the
Kiwi model, verifies its SHA-256, packages everything):

    python3 nvda/build_addon.py

That produces `nvda/joyBringerVoices-1.5.0.nvda-addon`; install it from
NVDA's Add-on Store (Install from external source) and restart NVDA, then
choose "JoyBringer Voices (Kiwi)" as the synthesizer.

Tests (voice catalogue, tricks, effects; no NVDA needed):

    python3 nvda/tests/test_kiwi_voices.py

Voice: Piper en_GB-vctk-medium (CC BY 4.0), speakers p335/p374. See
addon/doc/en/readme.md for credits.
