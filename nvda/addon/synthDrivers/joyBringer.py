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
from synthDriverHandler import SynthDriver, VoiceInfo
try:  # NVDA 2026+
    from speech.commands import BreakCommand, IndexCommand
except ImportError:  # NVDA <= 2025
    from synthDriverHandler import BreakCommand, IndexCommand
try:
    VoiceSetting = SynthDriver.VoiceSetting
    RateSetting = SynthDriver.RateSetting
    PitchSetting = SynthDriver.PitchSetting
    VolumeSetting = SynthDriver.VolumeSetting
except AttributeError:
    from synthDriverHandler import (PitchSetting, RateSetting, VoiceSetting,
                                    VolumeSetting)
import nvwave
from logHandler import log

import sys as _sys
_ADDON_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if _ADDON_ROOT not in _sys.path:
    _sys.path.insert(0, _ADDON_ROOT)
from joyBringerLib import fx as fxmod
from joyBringerLib import tricks
from joyBringerLib.kiwi_voices import all_voices
from joyBringerLib.phonon_voices import PHONON_VOICES

SAMPLE_RATE = 22050
HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(_ADDON_ROOT, "joyBringerLib", "data")
MODEL = os.path.join(DATA, "en_GB-vctk-medium.onnx")
PTTS = os.path.join(DATA, "ptts.exe")
PHONON_MODEL = os.path.join(DATA, "phonon")
VOICES_DIR = os.path.join(_ADDON_ROOT, "joyBringerLib", "voices")


class SynthDriver(SynthDriver):
    name = "joyBringer"
    description = "JoyBringer Voices (Kiwi + Phonon)"
    supportedSettings = (VoiceSetting(), RateSetting(), PitchSetting(), VolumeSetting())
    supportedCommands = {IndexCommand, BreakCommand}

    @classmethod
    def check(cls):
        # Always list the synth; missing data is reported at speak time
        # rather than hiding the driver from NVDA's list.
        return True

    def __init__(self):
        super().__init__()
        self._voices = OrderedDict((v["id"], v) for v in all_voices() + PHONON_VOICES)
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

    def _load_piper(self):
        if getattr(self, "_piper_voice", None) is None:
            import sys
            vendor = os.path.join(_ADDON_ROOT, "joyBringerLib", "vendor")
            if vendor not in sys.path:
                sys.path.insert(0, vendor)
            from piper_tts import PiperVoice
            self._piper_voice = PiperVoice.load(MODEL)
        return self._piper_voice

    def _synthesise_phonon(self, text, voice, rate, pitch, volume):
        import base64, tempfile, wave
        out_path = None
        voice_path = None
        try:
            fd, out_path = tempfile.mkstemp(suffix=".wav")
            os.close(fd)
            # Voices ship base64-encoded (text-only repo); decode per use.
            fd, voice_path = tempfile.mkstemp(suffix=".safetensors")
            with os.fdopen(fd, "wb") as vf:
                with open(os.path.join(VOICES_DIR, voice["file"] + ".b64"),
                          "rb") as bf:
                    vf.write(base64.b64decode(bf.read()))
            cmd = [PTTS, "--lang", "en", "--quant", "q8",
                   "--model", PHONON_MODEL, "--weights", "model.q8.gguf",
                   "-v", voice_path,
                   text, "-o", out_path]
            self._proc = subprocess.Popen(
                cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
            _out, err = self._proc.communicate(timeout=180)
            if self._proc.returncode != 0:
                log.error("JoyBringer ptts failed rc=%s err=%s"
                          % (self._proc.returncode,
                             err[:500].decode("utf-8", "replace")))
            with wave.open(out_path, "rb") as w:
                raw = w.readframes(w.getnframes())
                src_rate = w.getframerate()
        except Exception:
            log.exception("JoyBringer Phonon synthesis failed")
            return b""
        finally:
            for tmp in (out_path, voice_path):
                if tmp and os.path.exists(tmp):
                    os.unlink(tmp)
        samples = array.array("h")
        samples.frombytes(raw[:len(raw) - len(raw) % 2])
        floats = [s / 32768.0 for s in samples]
        # Resample 24 kHz -> player rate, folding NVDA rate into speed.
        speed = max(0.5, min(2.0, 0.6 + rate / 62.5))
        ratio = src_rate / SAMPLE_RATE * speed
        count = int(len(floats) / ratio)
        floats = [floats[min(len(floats) - 1, int(i * ratio))]
                  for i in range(count)]
        fx = {}
        if pitch != 50:
            fx["pitch"] = (pitch - 50) / 6.0
        floats = fxmod.apply_fx(floats, SAMPLE_RATE, fx)
        gain = volume / 100.0
        out = array.array("h", (int(max(-1.0, min(1.0, x * gain)) * 32767)
                                for x in floats))
        return out.tobytes()

    def _synthesise(self, text, voice, rate, pitch, volume):
        if voice.get("engine") == "phonon":
            return self._synthesise_phonon(text, voice, rate, pitch, volume)
        if voice["trick"] == "spoonerbot":
            text = tricks.spoonerise(text)
        elif voice["trick"] == "backwardsSpelled":
            text = tricks.backwards_spelled(text)
        speed = voice["fx"].get("speed", 100) / 100.0
        # NVDA rate 0..100 -> length scale; 50 is normal.
        length_scale = max(0.35, min(2.5, (1.6 - rate / 62.5) / speed))
        try:
            piper_voice = self._load_piper()
            from piper_tts import SynthesisConfig
            config = SynthesisConfig(speaker_id=voice["speaker"],
                                     length_scale=length_scale)
            raw = b"".join(chunk.audio_int16_bytes for chunk in
                           piper_voice.synthesize(text, syn_config=config))
            if not raw:
                log.error("JoyBringer piper produced no audio for %r" % text)
        except Exception:
            log.exception("JoyBringer piper synthesis failed")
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
