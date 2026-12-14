# JoyBringer Voices NVDA add-on: Kiwi voices (Piper en_GB-vctk-medium, CC BY 4.0).
# Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
# SPDX-License-Identifier: GPL-2.0-or-later
"""All 40 Kiwi variants from JoyBringer Voices 1.5 for NVDA.

Synthesis runs the bundled Piper executable (model + espeak-ng data sit
beside this driver after build_addon.py packages them); effects and text
tricks are pure Python. Audio is 22,050 Hz mono 16-bit.
"""
import array
import os
import queue
import subprocess
import threading
from collections import OrderedDict

import synthDriverHandler
from synthDriverHandler import (BreakCommand, IndexCommand, PitchSetting,
                                RateSetting, SynthDriver, VoiceInfo,
                                VoiceSetting, VolumeSetting)
import nvwave

from .joyBringer import fx as fxmod
from .joyBringer import tricks
from .joyBringer.kiwi_voices import all_voices

SAMPLE_RATE = 22050
HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "joyBringer", "data")
PIPER = os.path.join(DATA, "piper.exe")
MODEL = os.path.join(DATA, "en_GB-vctk-medium.onnx")


class SynthDriver(SynthDriver):
    name = "joyBringer"
    description = "JoyBringer Voices (Kiwi)"
    supportedSettings = (VoiceSetting(), RateSetting(), PitchSetting(), VolumeSetting())
    supportedCommands = {IndexCommand, BreakCommand}

    @classmethod
    def check(cls):
        return os.path.isfile(PIPER) and os.path.isfile(MODEL)

    def __init__(self):
        super().__init__()
        self._voices = OrderedDict((v["id"], v) for v in all_voices())
        self._voice = "kiwi-p335"
        self._rate = 50
        self._pitch = 50
        self._volume = 100
        self._player = nvwave.WavePlayer(channels=1, samplesPerSec=SAMPLE_RATE,
                                         bitsPerSample=16)
        self._queue = queue.Queue()
        self._proc = None
        self._thread = threading.Thread(target=self._worker, daemon=True)
        self._thread.start()

    # -- settings ---------------------------------------------------------
    def _get_availableVoices(self):
        return OrderedDict(
            (vid, VoiceInfo(vid, v["name"], v["language"]))
            for vid, v in self._voices.items())

    def _get_voice(self):
        return self._voice

    def _set_voice(self, value):
        if value in self._voices:
            self._voice = value

    def _get_rate(self):
        return self._rate

    def _set_rate(self, value):
        self._rate = max(0, min(100, value))

    def _get_pitch(self):
        return self._pitch

    def _set_pitch(self, value):
        self._pitch = max(0, min(100, value))

    def _get_volume(self):
        return self._volume

    def _set_volume(self, value):
        self._volume = max(0, min(100, value))

    # -- speech -----------------------------------------------------------
    def speak(self, speechSequence):
        self._queue.put((list(speechSequence), self._voice, self._rate,
                         self._pitch, self._volume))

    def cancel(self):
        while True:
            try:
                self._queue.get_nowait()
            except queue.Empty:
                break
        if self._proc and self._proc.poll() is None:
            self._proc.kill()
        self._player.stop()

    def pause(self, switch):
        self._player.pause(switch)

    def terminate(self):
        self.cancel()
        self._queue.put(None)
        self._player.close()

    def _worker(self):
        while True:
            item = self._queue.get()
            if item is None:
                return
            sequence, voice_id, rate, pitch, volume = item
            voice = self._voices[voice_id]
            for part in sequence:
                if isinstance(part, IndexCommand):
                    synthDriverHandler.synthIndexReached.notify(
                        synth=self, index=part.index)
                elif isinstance(part, BreakCommand):
                    silence = array.array("h", [0]) * int(SAMPLE_RATE * part.time / 1000)
                    self._player.feed(silence.tobytes())
                elif isinstance(part, str) and part.strip():
                    audio = self._synthesise(part, voice, rate, pitch, volume)
                    if audio:
                        self._player.feed(audio)
            self._player.idle()
            synthDriverHandler.synthDoneSpeaking.notify(synth=self)

    def _synthesise(self, text, voice, rate, pitch, volume):
        if voice["trick"] == "spoonerbot":
            text = tricks.spoonerise(text)
        elif voice["trick"] == "backwardsSpelled":
            text = tricks.backwards_spelled(text)
        speed = voice["fx"].get("speed", 100) / 100.0
        # NVDA rate 0..100 -> length scale; 50 is normal.
        length_scale = max(0.35, min(2.5, (1.6 - rate / 62.5) / speed))
        cmd = [PIPER, "--model", MODEL, "--speaker", str(voice["speaker"]),
               "--length-scale", "%.3f" % length_scale, "--output-raw"]
        try:
            self._proc = subprocess.Popen(
                cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
            raw, _ = self._proc.communicate(text.encode("utf-8"), timeout=120)
        except Exception:
            return b""
        samples = array.array("h")
        samples.frombytes(raw[:len(raw) - len(raw) % 2])
        floats = [s / 32768.0 for s in samples]
        if voice["trick"] == "backwardsSound":
            floats.reverse()
        fx = dict(voice["fx"])
        if pitch != 50:
            fx["pitch"] = fx.get("pitch", 0) + (pitch - 50) / 6.0
        floats = fxmod.apply_fx(floats, SAMPLE_RATE, fx)
        gain = volume / 100.0
        out = array.array("h", (int(max(-1.0, min(1.0, x * gain)) * 32767)
                                for x in floats))
        return out.tobytes()
