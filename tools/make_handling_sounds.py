#!/usr/bin/env python3
"""Cuts the guns' handling cues (magazine, charging handle, slide, bolt, pump, cylinder, dry fire, draw) from real
firearm recordings that are CC0 on Freesound, into the shared sets of assets/sounds/handling/<set>/cue_NAME_N.ogg that
AwGunCues.GUN_SET hands each gun. Every source below is a recording of the named firearm, its licence checked on its
page (CREDITS.md, licence.json); the HQ previews are fetched into tools/sound_sources/handling/ (not committed).

A cue is cut from its event's onset (10 ms before) to its decay, faded in and out, high-passed at 60 Hz against room
rumble, and levelled to the active loudness of the gs-audio stock cue of the same name (the level the mix was tuned
at; -20 LUFS where the stock has none) under a -3 dBFS peak. A pump or charging handle recorded as one stroke is split
at its quietest point between the two strokes. A second variant is the first a few percent lower where a recording
has only one take. Pitch and level vary again at play time (AwShotFxAudio._play).

Needs numpy and ffmpeg. Run: python3 tools/make_handling_sounds.py [set ...]  (default: every set).
"""
import os
import subprocess
import sys
import urllib.request

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
GS_AUDIO = os.environ.get("GS_AUDIO", os.path.join(HERE, "..", "..", "gs-audio"))
if not os.path.isdir(os.path.join(GS_AUDIO, "tools")):
    GS_AUDIO = "/home/gamedev/godot/gs-audio"
sys.path.insert(0, os.path.join(GS_AUDIO, "tools"))
import audit_weapon_audio  # noqa: E402  (gs-audio's loudness meter)

STOCK = os.path.join(GS_AUDIO, "addons", "gs_audio", "stock", "weapons")
OUT = os.path.join(HERE, "..", "addons", "fc_weapons", "assets", "sounds", "handling")
SRC = os.path.join(HERE, "sound_sources", "handling")
RATE = 44100
CEILING_DB = -3.0

# Freesound id: (preview url, what it is, author). All CC0 1.0.
SOURCES = {
    263513: ("https://cdn.freesound.org/previews/263/263513_4675419-hq.ogg", "AR-15 magazine and charging handle", "wadaltmon"),
    589845: ("https://cdn.freesound.org/previews/589/589845_3670066-hq.ogg", "Taurus G2c magazine release", "NoonerBear"),
    589848: ("https://cdn.freesound.org/previews/589/589848_3670066-hq.ogg", "Taurus G2c dry trigger pull", "NoonerBear"),
    442560: ("https://cdn.freesound.org/previews/442/442560_3207383-hq.ogg", "Sig P229 slide rack", "nikkolaus"),
    370345: ("https://cdn.freesound.org/previews/370/370345_2558531-hq.ogg", "Mosin Nagant bolt cycle", "Zott820"),
    755495: ("https://cdn.freesound.org/previews/755/755495_15802209-hq.ogg", "Remington 870 pump", "TotallyPhilip"),
    795318: ("https://cdn.freesound.org/previews/795/795318_2825355-hq.ogg", "Remington 1875 revolver cylinder", "Guy_Personface"),
    725402: ("https://cdn.freesound.org/previews/725/725402_7157894-hq.ogg", "Ruger 10/22 dry fire", "serøutōnin--deprivəd"),
    239959: ("https://cdn.freesound.org/previews/239/239959_1241452-hq.ogg", "Gun drawn from a leather holster", "huddwink"),
    444402: ("https://cdn.freesound.org/previews/444/444402_7231443-hq.ogg", "A magazine hitting a surface", "MootMcnoodles"),
    171620: ("https://cdn.freesound.org/previews/171/171620_968159-hq.ogg", "A magazine dropped on a table", "Pjkasinski3"),
    536231: ("https://cdn.freesound.org/previews/536/536231_4921277-hq.ogg", "A velcro flap pulled", "Rudmer_Rotteveel"),
    722902: ("https://cdn.freesound.org/previews/722/722902_15683404-hq.ogg", "A break-open revolver reload", "tkane0512"),
    177863: ("https://cdn.freesound.org/previews/177/177863_1046667-hq.ogg", "A revolver reload", "Dredile"),
    693125: ("https://cdn.freesound.org/previews/693/693125_7157894-hq.ogg", "A .22 revolver ejecting its cases", "serøutōnin--deprivəd"),
    508248: ("https://cdn.freesound.org/previews/508/508248_8644110-hq.ogg", "A Mosin-Nagant loaded with a stripper clip", "shelbyshark"),
}

# A take: (source id, start s, end s, how: "" whole, "a" first stroke, "b" second stroke, pitch factor).
def t(src, a, b, how="", pitch=1.0):
    return (src, a, b, how, pitch)


# set -> cue -> takes (variant n is the n-th take).
SETS = {
    # Rifles and SMGs: an AR-15's magazine out, part way in, seated, and its charging handle back and forward.
    "ar15": {
        "mag_out": [t(263513, 0.205, 0.50), t(263513, 2.195, 2.46)],
        "mag_slide_in": [t(263513, 1.025, 1.20), t(263513, 1.025, 1.20, pitch=0.95)],
        "mag_seat": [t(263513, 1.545, 1.80), t(263513, 2.835, 3.11)],
        "charge_back": [t(263513, 3.435, 3.90, "a"), t(263513, 3.435, 3.90, "a", 0.95)],
        "charge_fwd": [t(263513, 3.435, 3.90, "b"), t(263513, 4.23, 4.46)],
        "dry": [t(725402, 0.0, 0.26), t(725402, 0.0, 0.26, pitch=0.94)],
    },
    # Pistols: the Taurus's magazine release and dry pull, the Sig's slide, the AR's magazine pitched up for a smaller one.
    "pistol": {
        "mag_release": [t(589845, 0.055, 0.44), t(589845, 1.615, 1.87), t(589845, 6.41, 6.83)],
        "mag_out": [t(263513, 0.205, 0.50, pitch=1.15), t(263513, 2.195, 2.46, pitch=1.15)],
        "mag_slide_in": [t(263513, 1.025, 1.20, pitch=1.15)],
        "mag_seat": [t(263513, 1.545, 1.80, pitch=1.15), t(263513, 2.835, 3.11, pitch=1.15)],
        "rack_back": [t(442560, 0.915, 1.17), t(442560, 0.915, 1.17, pitch=0.95)],
        "rack_fwd": [t(442560, 1.185, 1.45), t(442560, 1.185, 1.45, pitch=0.95)],
        "dry": [t(589848, 0.03, 0.42), t(589848, 1.84, 2.22), t(589848, 3.74, 4.12)],
        "charge_back": [t(442560, 0.915, 1.17, pitch=1.04), t(442560, 0.915, 1.17, pitch=0.97)],
        "charge_fwd": [t(442560, 1.185, 1.45, pitch=1.04), t(442560, 1.185, 1.45, pitch=0.97)],
        "draw": [t(239959, 0.49, 1.72)],
    },
    # Bolt guns: a Mosin-Nagant's bolt lifted, drawn back, pushed forward and turned down, three cycles.
    "bolt": {
        "bolt_lift": [t(370345, 5.755, 5.95), t(370345, 7.625, 7.82), t(370345, 9.395, 9.59)],
        "bolt_back": [t(370345, 6.04, 6.32), t(370345, 7.905, 8.18), t(370345, 9.74, 10.02)],
        "bolt_fwd": [t(370345, 6.365, 6.67), t(370345, 8.23, 8.53), t(370345, 10.08, 10.36)],
        "bolt_down": [t(370345, 6.785, 7.02), t(370345, 8.65, 8.88), t(370345, 10.40, 10.62)],
        "dry": [t(725402, 0.0, 0.26)],
    },
    # Pump guns: a Remington 870's slide racked back and forward, three racks.
    "pump": {
        "pump_back": [t(755495, 0.09, 0.64, "a"), t(755495, 1.31, 1.91, "a"), t(755495, 3.64, 4.20, "a")],
        "pump_fwd": [t(755495, 0.09, 0.64, "b"), t(755495, 1.31, 1.91, "b"), t(755495, 3.64, 4.20, "b")],
        "dry": [t(725402, 0.0, 0.26, pitch=0.9)],
    },
    # Whatever a gun's own cues and family set lack: AwGunCues falls back to these for every weapon.
    "common": {
        "mag_release": [t(589845, 0.055, 0.44, pitch=0.92), t(589845, 1.615, 1.87, pitch=0.92)],
        "mag_out": [t(263513, 0.205, 0.50, pitch=0.93), t(263513, 2.195, 2.46, pitch=0.93)],
        "mag_slide_in": [t(263513, 1.025, 1.20, pitch=0.93)],
        "mag_seat": [t(263513, 1.545, 1.80, pitch=0.93), t(263513, 2.835, 3.11, pitch=0.93)],
        "mag_drop": [t(171620, 0.02, 0.50), t(444402, 0.01, 0.33)],
        "pouch": [t(536231, 0.04, 0.64), t(536231, 0.04, 0.64, pitch=0.92)],
        "charge_back": [t(263513, 3.435, 3.90, "a", 0.92)],
        "charge_fwd": [t(263513, 4.23, 4.46, pitch=0.92)],
        "cyl_open": [t(722902, 0.14, 0.27), t(177863, 0.41, 0.53)],
        "cyl_dump": [t(693125, 0.0, 0.36), t(693125, 0.82, 1.23)],
        "cyl_close": [t(722902, 1.43, 1.58), t(177863, 2.02, 2.13)],
        "speedloader_in": [t(177863, 0.75, 0.92), t(177863, 0.75, 0.92, pitch=0.95)],
        "clip_in": [t(508248, 12.47, 12.60), t(508248, 16.24, 16.33)],
        "clip_press": [t(508248, 19.89, 20.08), t(508248, 20.68, 20.80)],
    },
    # Revolvers: a Remington 1875's cylinder turning a chamber at a time.
    "revolver": {
        "cyl_twist": [t(795318, 0.655, 0.80), t(795318, 2.45, 2.60)],
        "round_tick": [t(795318, 1.545, 1.69), t(795318, 3.44, 3.59), t(795318, 4.395, 4.54), t(795318, 5.35, 5.50)],
        "dry": [t(795318, 6.32, 6.47)],
        "draw": [t(239959, 0.49, 1.72, pitch=0.95)],
    },
}


def fetch(src):
    kept = "/home/gamedev/scratch/fcw-modern-src/_sounds/%d/sound.ogg" % src
    if os.path.exists(kept):
        return kept
    path = os.path.join(SRC, "%d.ogg" % src)
    if not os.path.exists(path):
        os.makedirs(SRC, exist_ok=True)
        req = urllib.request.Request(SOURCES[src][0], headers={"User-Agent": "fc-weapons-sound-tool"})
        with urllib.request.urlopen(req, timeout=60) as r, open(path, "wb") as f:
            f.write(r.read())
    return path


_loaded = {}


def decode(path):
    if path not in _loaded:
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"],
                             capture_output=True, check=True).stdout
        _loaded[path] = np.frombuffer(raw, np.float32).astype(np.float64)
    return _loaded[path]


def envelope(x, hop=110):
    n = len(x) // hop
    return np.sqrt((x[: n * hop].reshape(n, hop) ** 2).mean(1) + 1e-12), hop


def split_point(x):
    """The quietest 2.5 ms between 25% and 75% of [param x]: the gap between a pump's or handle's two strokes."""
    e, hop = envelope(x)
    lo, hi = int(len(e) * 0.25), int(len(e) * 0.75)
    return (lo + int(np.argmin(e[lo:hi]))) * hop


def highpass(x, hz=60.0):
    spec = np.fft.rfft(x)
    freq = np.fft.rfftfreq(len(x), 1.0 / RATE)
    spec *= np.clip((freq - hz * 0.5) / (hz * 0.5), 0.0, 1.0)
    return np.fft.irfft(spec, len(x))


def pitched(x, factor):
    if factor == 1.0:
        return x
    return np.interp(np.arange(0, len(x) - 1, factor), np.arange(len(x)), x)


def trimmed(x):
    """From 10 ms before the onset to where the decay falls 50 dB under the peak, with short fades."""
    e, hop = envelope(x)
    peak = e.max()
    on = int(np.argmax(e > peak * 10 ** (-30 / 20)))
    loud = np.nonzero(e > peak * 10 ** (-50 / 20))[0]
    a = max(0, on * hop - int(0.010 * RATE))
    b = min(len(x), (loud[-1] + 1) * hop + int(0.015 * RATE))
    y = x[a:b].copy()
    fi, fo = int(0.003 * RATE), min(int(0.020 * RATE), len(y) // 3)
    y[:fi] *= np.linspace(0, 1, fi)
    y[-fo:] *= np.linspace(1, 0, fo)
    return y


def cut(take):
    src, a, b, how, pitch = take
    x = decode(fetch(src))[int(a * RATE): int(b * RATE)]
    if how:
        s = split_point(x)
        x = x[:s] if how == "a" else x[s:]
    return trimmed(pitched(highpass(x), pitch))


def lufs(y):
    return audit_weapon_audio.measure(y.astype(np.float32))["lufs_active"]


_targets = {}


def target(cue):
    """The median active loudness of the stock cue_NAME_N, else -20 LUFS."""
    if cue not in _targets:
        vals = []
        for n in range(8):
            p = os.path.join(STOCK, "cue_%s_%d.ogg" % (cue, n))
            if os.path.exists(p):
                v = lufs(decode(p))
                if np.isfinite(v):
                    vals.append(v)
        _targets[cue] = float(np.median(vals)) if vals else -20.0
    return _targets[cue]


def levelled(y, goal):
    y = y * 10 ** ((goal - lufs(y)) / 20.0)
    ceiling = 10 ** (CEILING_DB / 20.0)
    peak = np.max(np.abs(y))
    return y * (ceiling / peak) if peak > ceiling else y


def write(path, y):
    pcm = (np.clip(y, -1, 1) * 32767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(RATE), "-ac", "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "4", path], input=pcm, check=True)


def main():
    names = sys.argv[1:] or list(SETS)
    for name in names:
        folder = os.path.join(OUT, name)
        os.makedirs(folder, exist_ok=True)
        for old in os.listdir(folder):
            if old.startswith("cue_") and old.endswith(".ogg"):
                os.remove(os.path.join(folder, old))
        for cue, takes in SETS[name].items():
            goal = target(cue)
            for n, take in enumerate(takes):
                y = levelled(cut(take), goal)
                write(os.path.join(folder, "cue_%s_%d.ogg" % (cue, n)), y)
                print("%s/cue_%s_%d  %.3fs  %.1f LUFS (goal %.1f)  peak %.1f dB" % (
                    name, cue, n, len(y) / RATE, lufs(y), goal, 20 * np.log10(np.max(np.abs(y)) + 1e-12)))


if __name__ == "__main__":
    main()
