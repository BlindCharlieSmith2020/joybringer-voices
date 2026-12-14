import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "addon",
                                "synthDrivers", "joyBringerLib"))
import fx
import tricks
from kiwi_voices import all_voices

voices = all_voices()
assert len(voices) == 40, len(voices)
assert len({v["id"] for v in voices}) == 40
names = [v["name"] for v in voices]
for expected in ("Kiwi (NZ English, female)", "Kiwi Bloke (male)",
                 "Spoonerbot Female (Kiwi)", "Backwards Sound Male (Kiwi Bloke)",
                 "Studio Cave (Kiwi)", "Studio Alien (Kiwi Bloke)",
                 "Feeling Happy (Kiwi)", "Feeling Spiritual (Kiwi Bloke)"):
    assert expected in names, expected
assert {v["speaker"] for v in voices} == {42, 25}

assert tricks.backwards_spelled("Charlie Smith") == "eilrahC htimS"
assert tricks.spoonerise("Settings heading") == "Hettings seading"

tone = [0.5 * math.sin(2 * math.pi * 220 * i / 22050) for i in range(22050)]
for v in voices:
    out = fx.apply_fx(list(tone), 22050, v["fx"])
    assert out and all(math.isfinite(x) and -1.0 <= x <= 1.0 for x in out), v["name"]
print("ok: 40 Kiwi variants, tricks, effects")

HERE = os.path.dirname(os.path.abspath(__file__))
import importlib.util
_spec = importlib.util.spec_from_file_location(
    "phonon_voices", os.path.join(HERE, "..", "addon", "synthDrivers",
                                  "joyBringerLib", "phonon_voices.py"))
_mod = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_mod)
PHONON_VOICES = _mod.PHONON_VOICES
assert len(PHONON_VOICES) == 6
for v in PHONON_VOICES:
    path = os.path.join(HERE, "..", "addon", "synthDrivers", "joyBringerLib",
                        "voices", v["file"] + ".b64")
    assert os.path.getsize(path) > 200000, path
print("ok: 6 Phonon voices present")
