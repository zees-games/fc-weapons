#!/usr/bin/env python3
"""Cuts the sniper's held-breath sounds (AwAimSway.BREATH_*) from CC0 Freesound recordings into
assets/sounds/breath/. Each source's licence was checked on its page (CREDITS.md, licence.json); the HQ previews are
fetched into tools/sound_sources/breath/ (not committed). Each cut is high-passed, faded and levelled under a -3 dBFS
peak. Needs numpy and ffmpeg. Run: python3 tools/make_breath_sounds.py
"""
import os
import subprocess
import urllib.request

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "addons", "fc_weapons", "assets", "sounds", "breath")
SRC = os.path.join(HERE, "sound_sources", "breath")
RATE = 44100
CEILING = 10 ** (-3.0 / 20.0)

# Freesound id: (preview url, author). All CC0 1.0.
SOURCES = {
    569568: ("https://cdn.freesound.org/previews/569/569568_10443988-hq.ogg", "ValentinPetiteau"),
    271245: ("https://cdn.freesound.org/previews/271/271245_1621583-hq.ogg", "bertiehs"),
}

# name: (source id, start s, end s, fade out s, RMS of the loud part in dBFS).
CUTS = {
    "breath_in": (569568, 4.55, 5.30, 0.12, -22.0),
    "breath_out": (569568, 1.90, 3.20, 0.45, -24.0),
    "breath_gasp": (271245, 0.0, 0.58, 0.10, -18.0),
}


def decode(src):
    path = os.path.join(SRC, "%d.ogg" % src)
    if not os.path.exists(path):
        os.makedirs(SRC, exist_ok=True)
        req = urllib.request.Request(SOURCES[src][0], headers={"User-Agent": "fc-weapons-sound-tool"})
        with urllib.request.urlopen(req, timeout=60) as r, open(path, "wb") as f:
            f.write(r.read())
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).astype(np.float64)


def highpass(x, hz=80.0):
    spec = np.fft.rfft(x)
    freq = np.fft.rfftfreq(len(x), 1.0 / RATE)
    spec *= np.clip((freq - hz * 0.5) / (hz * 0.5), 0.0, 1.0)
    return np.fft.irfft(spec, len(x))


def cut(src, start, end, fade_out, rms_db):
    y = highpass(decode(src)[int(start * RATE): int(end * RATE)])
    fi, fo = int(0.03 * RATE), int(fade_out * RATE)
    y[:fi] *= np.linspace(0, 1, fi)
    y[-fo:] *= np.linspace(1, 0, fo)
    loud = y[np.abs(y) > np.max(np.abs(y)) * 0.1]
    y *= 10 ** (rms_db / 20.0) / np.sqrt(np.mean(loud ** 2))
    return y * min(1.0, CEILING / np.max(np.abs(y)))


def write(path, y):
    pcm = (np.clip(y, -1, 1) * 32767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(RATE), "-ac", "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "4", path], input=pcm, check=True)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name, spec in CUTS.items():
        write(os.path.join(OUT, name + ".ogg"), cut(*spec))
        print(name)
