# JoyBringer Voices NVDA add-on: Voice Studio effects, pure Python.
# Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
# SPDX-License-Identifier: GPL-2.0-or-later
"""Small DSP chain mirroring the iOS Studio presets/feelings closely enough
to recognise each voice. Samples are floats in [-1, 1], mono."""
import math

ROOM_DELAYS = {1: 0.03, 2: 0.05, 3: 0.09, 4: 0.16, 5: 0.24, 6: 0.35}


def _clamp(x):
    return max(-1.0, min(1.0, x))


def _pitch_shift(samples, semitones):
    if not semitones:
        return samples
    ratio = 2.0 ** (semitones / 12.0)
    n = int(len(samples) / ratio)
    out = []
    for i in range(n):
        pos = i * ratio
        j = int(pos)
        frac = pos - j
        a = samples[j]
        b = samples[j + 1] if j + 1 < len(samples) else a
        out.append(a + (b - a) * frac)
    return out


def _delay_mix(samples, rate, delay_s, mix, feedback=0.0):
    d = max(1, int(rate * delay_s))
    out = list(samples) + [0.0] * (d * 3 if feedback else d)
    buf = [0.0] * len(out)
    for i, x in enumerate(samples):
        buf[i] += x
    for i in range(len(out)):
        if i >= d:
            buf[i] += feedback * buf[i - d]
        out[i] = _clamp(buf[i] + mix * (buf[i - d] if i >= d else 0.0))
    return out


def _modulated(samples, rate, depth_ms, rate_hz, mix, feedback=0.0):
    out = []
    max_d = rate * depth_ms / 1000.0
    for i, x in enumerate(samples):
        d = int(max_d * (0.5 + 0.5 * math.sin(2 * math.pi * rate_hz * i / rate)))
        y = samples[i - d] if i >= d else 0.0
        out.append(_clamp(x + mix * y))
    return out


def _one_pole(samples, coeff, highpass=False):
    out, prev = [], 0.0
    for x in samples:
        prev = prev + coeff * (x - prev)
        out.append(_clamp(x - prev if highpass else prev))
    return out


def apply_fx(samples, rate, fx):
    """samples: list[float]; fx: dict with iOS FXSettings keys."""
    if not fx or not samples:
        return samples
    s = _pitch_shift(samples, fx.get("pitch", 0) - fx.get("size", 0) / 25.0)
    if fx.get("filter"):
        f = fx["filter"]
        if f in (1, 2, 5):      # telephone / old radio / megaphone: band-limit
            s = _one_pole(_one_pole(s, 0.25), 0.08, highpass=True)
        elif f == 3:            # walkie-talkie
            s = _one_pole(s, 0.18)
        elif f == 4:            # muffled behind a door
            s = _one_pole(s, 0.05)
    if fx.get("distortion"):
        drive = 1.0 + fx["distortion"] / 12.0
        s = [_clamp(math.tanh(drive * x)) for x in s]
    if fx.get("ringHz"):
        mix = fx.get("ringMix", 100) / 100.0
        s = [_clamp(x * (1 - mix) + mix * x * math.sin(2 * math.pi * fx["ringHz"] * i / rate))
             for i, x in enumerate(s)]
    if fx.get("crushBits"):
        levels = 2 ** int(fx["crushBits"])
        s = [round(x * levels) / levels for x in s]
    if fx.get("crushRate"):
        step = max(1, int(rate / fx["crushRate"]))
        s = [s[(i // step) * step] for i in range(len(s))]
    if fx.get("chorus"):
        s = _modulated(s, rate, 18, 0.8, fx["chorus"] / 160.0)
    if fx.get("flanger"):
        s = _modulated(s, rate, 4, 0.4, fx["flanger"] / 140.0)
    if fx.get("phaser"):
        s = _modulated(s, rate, 2, 0.6, fx["phaser"] / 160.0)
    if fx.get("tremoloRate"):
        depth = fx.get("tremoloDepth", 50) / 100.0
        s = [x * (1 - depth / 2 + depth / 2 * math.sin(2 * math.pi * fx["tremoloRate"] * i / rate))
             for i, x in enumerate(s)]
    # Simple tone: bass = low-pass blend, treble/presence = high-pass blend.
    bass = fx.get("eqBass", 0) + fx.get("eqLowMid", 0) / 2.0
    treble = fx.get("eqTreble", 0) + fx.get("eqPresence", 0) / 2.0 + fx.get("eqMid", 0) / 4.0
    if bass:
        low = _one_pole(s, 0.04)
        s = [_clamp(x + bass / 24.0 * lo) for x, lo in zip(s, low)]
    if treble:
        high = _one_pole(s, 0.3, highpass=True)
        s = [_clamp(x + treble / 24.0 * hi) for x, hi in zip(s, high)]
    if fx.get("reverbRoom"):
        s = _delay_mix(s, rate, ROOM_DELAYS.get(int(fx["reverbRoom"]), 0.09),
                       fx.get("reverbMix", 35) / 130.0, feedback=0.35)
    if fx.get("echoMix"):
        s = _delay_mix(s, rate, fx.get("echoDelay", 300) / 1000.0,
                       fx["echoMix"] / 120.0, feedback=fx.get("echoFeedback", 35) / 130.0)
    if fx.get("volume"):
        gain = 10 ** (fx["volume"] / 20.0)
        s = [_clamp(x * gain) for x in s]
    return s
