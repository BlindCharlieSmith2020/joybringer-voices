# JoyBringer Voices NVDA add-on: Spoonerbot and Backwards Spelled text tricks.
# Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
# SPDX-License-Identifier: GPL-2.0-or-later
import re

_WORD = re.compile(r"[A-Za-zÀ-ÖØ-öø-ÿĀ-ſ]+")


def backwards_spelled(text):
    return _WORD.sub(lambda m: m.group(0)[::-1], text)


def _initial(word):
    """Length of the initial consonant cluster (the swapped first sound)."""
    i = 0
    while i < len(word) and word[i].lower() not in "aeiou":
        i += 1
    return i or 1


def spoonerise(text):
    words = list(_WORD.finditer(text))
    if len(words) < 2:
        return text
    out, last = [], 0
    i = 0
    while i < len(words):
        if i + 1 < len(words):
            a, b = words[i].group(0), words[i + 1].group(0)
            na, nb = _initial(a), _initial(b)
            swapped = [b[:nb] + a[na:], a[:na] + b[nb:]]
            swapped = [new[:1].upper() + new[1:] if old[:1].isupper()
                       else new[:1].lower() + new[1:]
                       for old, new in zip((a, b), swapped)]
            for match, new in zip(words[i:i + 2], swapped):
                out.append(text[last:match.start()])
                out.append(new)
                last = match.end()
            i += 2
        else:
            i += 1
    out.append(text[last:])
    return "".join(out)
