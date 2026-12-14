# JoyBringer Voices NVDA add-on: every Kiwi variant from JoyBringer Voices 1.5.
# Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
# SPDX-License-Identifier: GPL-2.0-or-later
"""Voice catalogue: 8 Kiwi group voices + 16 Studio presets + 16 Feelings = 40.

Speakers are Piper en_GB-vctk-medium (CC BY 4.0): Kiwi is VCTK p335 (id 42,
NZ English female), Kiwi Bloke is p374 (id 25, Australian English male).
Effects values mirror Shared/VoiceStudio.swift in the iOS app.
"""

BASES = [
    # tag, label, speaker id, language
    ("kiwi", "Kiwi", 42, "en_NZ"),
    ("kiwi-bloke", "Kiwi Bloke", 25, "en_AU"),
]

# name, effects (iOS FXSettings keys/values)
STUDIO_PRESETS = [
    ("Cave", dict(reverbRoom=4, reverbMix=55, echoMix=25, echoDelay=350, echoFeedback=30, eqTreble=-3)),
    ("Stadium", dict(reverbRoom=5, reverbMix=50, echoMix=30, echoDelay=450, echoFeedback=25, eqPresence=3)),
    ("Robot", dict(ringHz=90, ringMix=70, crushBits=10, flanger=25, pitch=-2, speed=95)),
    ("Chipmunk", dict(pitch=9, size=-60, speed=110)),
    ("Giant", dict(pitch=-8, size=70, speed=88, reverbRoom=3, reverbMix=25, eqBass=4)),
    ("Ghost", dict(pitch=2, chorus=60, flanger=20, reverbRoom=6, reverbMix=50,
                   tremoloRate=4.5, tremoloDepth=40, eqBass=-6, volume=-2)),
    ("Old Radio", dict(filter=2, distortion=15, crushRate=11000, eqMid=3)),
    ("Alien", dict(pitch=4, size=-30, ringHz=220, ringMix=45, phaser=60, chorus=30,
                   tremoloRate=7, tremoloDepth=30)),
]

FEELINGS = [
    ("Hungry", dict(pitch=-1.5, speed=90, volume=-2, eqPresence=-2, eqTreble=-3, eqLowMid=1)),
    ("Angry", dict(speed=115, volume=-3, distortion=15, eqMid=3, eqPresence=4, eqBass=-3, pitch=1)),
    ("Happy", dict(pitch=3, speed=110, chorus=20, eqTreble=3, eqPresence=2)),
    ("Sad", dict(pitch=-3, speed=80, volume=-3, eqTreble=-5, eqPresence=-3, eqBass=2,
                 reverbRoom=1, reverbMix=20)),
    ("Uncomfortable", dict(tremoloRate=3.5, tremoloDepth=30, speed=95, eqMid=1)),
    ("In Pain", dict(pitch=2, speed=85, tremoloRate=7, tremoloDepth=40, eqMid=3, eqPresence=2,
                     distortion=8, size=-10)),
    ("Clean", dict(eqBass=-2, eqPresence=3, eqTreble=5)),
    ("Spiritual", dict(speed=85, reverbRoom=3, reverbMix=20, chorus=20, eqLowMid=3, eqBass=2,
                       eqTreble=-1)),
]


def _slug(name):
    return name.lower().replace(" ", "-")


def all_voices():
    """Ordered list of voice dicts: id, name, speaker, language, trick, fx."""
    voices = []
    for tag, label, speaker, lang in BASES:
        female = tag == "kiwi"
        voices.append(dict(
            id="kiwi-p335" if female else "kiwi-bloke-p374",
            name="Kiwi (NZ English, female)" if female else "Kiwi Bloke (male)",
            speaker=speaker, language=lang, trick=None, fx={}))
        voices.append(dict(
            id="kiwi-spoonerbot-%s" % ("female" if female else "male"),
            name="Spoonerbot %s (%s)" % ("Female" if female else "Male", label),
            speaker=speaker, language=lang, trick="spoonerbot", fx={}))
        voices.append(dict(
            id="kiwi-backwards-spelled-%s" % ("female" if female else "male"),
            name="Backwards Spelled %s (%s)" % ("Female" if female else "Male", label),
            speaker=speaker, language=lang, trick="backwardsSpelled", fx={}))
        voices.append(dict(
            id="kiwi-backwards-sound-%s" % ("female" if female else "male"),
            name="Backwards Sound %s (%s)" % ("Female" if female else "Male", label),
            speaker=speaker, language=lang, trick="backwardsSound", fx={}))
    for tag, label, speaker, lang in BASES:
        for name, fx in STUDIO_PRESETS:
            voices.append(dict(id="studio-%s-%s" % (_slug(name), tag),
                               name="Studio %s (%s)" % (name, label),
                               speaker=speaker, language=lang, trick=None, fx=dict(fx)))
    for tag, label, speaker, lang in BASES:
        for name, fx in FEELINGS:
            voices.append(dict(id="feeling-%s-%s" % (_slug(name), tag),
                               name="Feeling %s (%s)" % (name, label),
                               speaker=speaker, language=lang, trick=None, fx=dict(fx)))
    return voices
