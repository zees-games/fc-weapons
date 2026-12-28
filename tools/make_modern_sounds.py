#!/usr/bin/env python3
"""Writes every modern gun's own sounds into assets/sounds/<id>/: attack, body, outdoor tail and far layers for the
report, suppressed_body and suppressed_far where the gun takes (or is) a suppressor, and its handling cues
(cue_NAME_N.ogg). Also writes view/aw_modern_cues.gd (the cue table).

Sources: the Free Firearm Sound Library (CC0, gs-audio/source-candidates) and the freesound recordings
tools/fetch_modern_sources.py downloads (CC0 and CC BY, credited in CREDITS.md). FIRE says per gun whether the
recording is of its real calibre or a processed stand-in (real=False).

    GS_AUDIO=../gs-audio python3 -P tools/make_modern_sounds.py [id ...]"""

import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.append(HERE)  # python -P drops the script's directory
import numpy as np  # noqa: E402
from scipy import signal  # noqa: E402

GS_AUDIO = os.environ.get("GS_AUDIO", os.path.join(HERE, "..", "..", "gs-audio"))
os.environ["GS_AUDIO"] = GS_AUDIO
import make_gun_cues as gc  # noqa: E402
import make_handling_sounds as mh  # noqa: E402

# make_fire_sounds.py builds on import; take its helpers without its last loop.
F = {"__name__": "make_fire_sounds", "__file__": os.path.join(HERE, "make_fire_sounds.py")}
_src = open(F["__file__"], encoding="utf-8").read()
exec(compile(_src[: _src.rindex("\nfor g in sys.argv[1:]")], "make_fire_sounds.py", "exec"), F)
L, RATE = F["L"], F["RATE"]

ASSETS = os.path.join(HERE, "..", "addons", "fc_weapons", "assets", "sounds")
SOUNDS = os.environ.get("FCW_SOUNDS", "/home/gamedev/scratch/fcw-modern-src/_sounds")
CUE_TABLE = os.path.join(HERE, "..", "addons", "fc_weapons", "view", "aw_modern_cues.gd")


def lib(folder, near, far):
    return ("lib", folder, near, far)


def rec(sid, start=0.0, far_sid=None, far_start=0.0):
    return ("rec", sid, start, far_sid or sid, far_start if far_sid else start)


AK, AR, A1917, ARIS = "AK-47", "AR-15", "1917", "Arisaka"
# Body and far loudness (LUFS), then presence shaping: low dB, presence dB, drive, thump dB, tail dB.
CLASSES = {
    "rifle": (None, -25.0, (-11.0, 8.0, 2.0, -7.0, -14.0)),
    "carbine": (None, -25.0, (-10.0, 8.0, 2.1, -6.0, -13.0)),
    "battle": (-13.0, -21.0, (-11.0, 9.0, 2.2, -6.0, -13.0)),
    "marksman": (-12.5, -19.5, (-10.0, 8.0, 2.0, -6.0, -12.0)),
    "lmg": (-14.0, -22.0, (-11.0, 8.0, 2.2, -6.0, -14.0)),
    "pistol": (None, -27.0, None),
    "bigpistol": (-17.0, -25.0, (-8.0, 7.0, 2.0, -5.0, -14.0)),
    "smg": (-19.0, -27.0, None),
    "sniper": (-10.0, -16.0, (-11.0, 10.0, 2.6, -4.0, -10.0)),
    "fifty": (-9.0, -14.0, (-6.0, 9.0, 2.8, -2.0, -9.0)),
    "shotgun": (-10.5, -17.0, (-9.0, 8.0, 2.8, -3.0, -11.0)),
    "launcher": (-12.0, -20.0, (-6.0, 2.0, 1.8, None, -13.0)),
}
# gun: class, source, pitch, thump Hz, low-shelf dB, high-shelf dB, real calibre, suppressed source
# (None: no muzzle thread; "own": derived from this gun's recording; a freesound id: a recorded suppressed shot;
# "integral": the gun is always suppressed).
FIRE = {
    "m4a1": ("carbine", rec(854181), 1.0, 70, 0.0, 0.0, True, "own"),
    "ak12": ("rifle", lib(AK, "C_28P", "C_31P"), 1.07, 68, -1.0, 2.0, False, "own"),
    "hk416a5": ("carbine", lib(AR, "D_24P", "D_32P"), 0.97, 68, 1.5, -0.5, True, "own"),
    "m7": ("rifle", lib("Tikka", "W_24P", "W_29P"), 1.12, 62, 1.0, 1.5, False, "own"),
    "aug_a3": ("rifle", lib(AR, "D_32P", "D_24P"), 1.03, 74, -0.5, 1.5, True, "own"),
    "famas_g2": ("rifle", lib(AR, "D_24P", "D_32P"), 1.08, 78, -1.5, 3.0, True, "own"),
    "mcx_rattler": ("carbine", lib("Savage 10 .300 Blackout", "T_17P", "T_27P"), 1.0, 64, 2.5, -1.0, True, "own"),
    "bren2": ("rifle", lib(AR, "D_32P", "D_24P"), 0.95, 70, 1.0, 0.5, True, "own"),
    "rfb": ("battle", lib(A1917, "B_16P", "B_24P"), 1.04, 58, 0.0, 1.0, False, "own"),
    "m27": ("rifle", rec(854181), 0.94, 66, 2.0, -1.0, True, "own"),
    "scar_h": ("battle", lib(A1917, "B_24P", "B_16P"), 1.02, 55, 1.0, 0.0, False, "own"),
    "g28": ("marksman", lib(ARIS, "E_18P", "E_25P"), 1.03, 54, 0.0, 1.5, False, "own"),
    "mk14_ebr": ("battle", lib(A1917, "B_16P", "B_24P"), 0.95, 52, 2.0, 0.0, False, "own"),
    "vss": ("marksman", lib("Savage 10 .300 Blackout", "T_27P", "T_17P"), 0.88, 58, 1.0, -3.0, False, "integral"),
    "sr25": ("marksman", lib(ARIS, "E_25P", "E_18P"), 0.97, 52, 1.0, 0.5, False, "own"),
    "m249": ("lmg", lib(AR, "D_32P", "D_24P"), 0.91, 62, 3.0, 0.0, True, "own"),
    "m250": ("lmg", lib("Tikka", "W_29P", "W_24P"), 1.08, 55, 2.5, 0.0, False, "own"),
    "pkp": ("lmg", lib("Mosin Nagant", "M_26P", "M_21P"), 0.96, 54, 1.5, 0.5, True, None),
    "negev_ng7": ("lmg", lib(A1917, "B_24P", "B_16P"), 0.93, 56, 2.5, -0.5, False, "own"),
    "m17": ("pistol", lib("Walther PPQ", "X_39P", "X_31P"), 0.98, 0, 0.0, 0.0, True, 714332),
    "glock18c": ("pistol", lib("Walther PPQ", "X_31P", "X_39P"), 1.05, 0, -1.0, 2.0, True, 714331),
    "five_seven": ("pistol", lib("Bersa", "F_47P", "F_41P"), 1.18, 0, -2.0, 4.0, False, "own"),
    "mk23": ("pistol", lib("1911", "A_34P", "A_42P"), 0.96, 0, 1.5, 0.0, True, 827945),
    "desert_eagle": ("bigpistol", rec(151071, 0.0, 712310), 1.0, 66, 2.0, 1.0, True, "own"),
    "rhino60": ("bigpistol", lib("Smith & Wesson 642", "V_27P", "V_22P"), 0.9, 74, 1.5, 1.0, False, None),
    "mp5a5": ("smg", lib("Carl Gustav M45", "G_31P", "G_20P"), 1.06, 0, -1.0, 1.0, True, "own"),
    "vector45": ("smg", lib("1911", "A_42P", "A_34P"), 1.04, 0, 0.0, -0.5, True, 714330),
    "p90": ("smg", lib("Bersa", "F_41P", "F_47P"), 1.24, 0, -2.0, 3.5, False, "own"),
    "vityaz": ("smg", lib("Carl Gustav M45", "G_20P", "G_31P"), 0.97, 0, 1.5, 0.0, True, "own"),
    "mpx": ("smg", lib("Carl Gustav M45", "G_22P", "G_24P"), 1.12, 0, -1.5, 2.5, True, "own"),
    "mp7a2": ("smg", lib("PPSh", "P_16P", "P_18P"), 1.14, 0, -1.0, 3.0, False, "own"),
    "apc9k": ("smg", lib("Walther PPQ", "X_39P", "X_31P"), 1.1, 0, 2.0, 1.0, True, 714331),
    "axmc": ("sniper", lib("Tikka", "W_29P", "W_24P"), 0.9, 46, 2.0, 0.5, False, "own"),
    "mrad": ("sniper", lib("Tikka", "W_24P", "W_29P"), 0.82, 44, 5.0, -1.0, False, "own"),
    "m107a1": ("fifty", rec(668071), 1.0, 38, 3.0, 0.0, True, "own"),
    "dvl10": ("sniper", lib(ARIS, "E_18P", "E_25P"), 0.92, 50, 0.0, -3.0, False, "integral"),
    "m2010": ("sniper", lib("Tikka", "W_29P", "W_24P"), 0.98, 48, 0.5, 1.5, False, "own"),
    "m1014": ("shotgun", lib("Mossberg", "N_30P", "N_26P"), 1.04, 54, 0.0, 1.5, True, "own"),
    "m590a1": ("shotgun", lib("Mossberg", "N_26P", "N_30P"), 0.97, 50, 1.5, 0.0, True, "own"),
    "ksg": ("shotgun", lib("Nova", "O_17P", "O_21P"), 0.98, 56, -0.5, 1.0, True, None),
    "saiga12k": ("shotgun", lib("Model 12", "K_17P", "K_22P"), 1.0, 57, 1.0, 1.0, True, "own"),
    "m26_mass": ("shotgun", lib("Nova", "O_21P", "O_17P"), 1.08, 66, -2.0, 2.0, True, "own"),
    "carl_gustaf": ("launcher", rec(249298, 7.80), 0.86, 40, 3.0, 0.0, False, None),
    "javelin": ("launcher", rec(182794, 0.55), 0.94, 44, 2.0, 0.0, False, None),
    "stinger": ("launcher", rec(182794, 19.18), 1.08, 56, 0.0, 1.5, False, None),
    "mgl_m32": ("launcher", rec(162402), 1.0, 70, 1.0, 0.0, True, None),
}
SUBSONIC = {"mk23", "vector45", "vss", "m26_mass"}  # .45, subsonic 9x39: no crack behind the suppressor
BOLT_ACTION = {"axmc", "mrad", "m2010", "dvl10", "m590a1", "ksg", "m26_mass"}  # no action clack on firing

# aw_gun_cues.gd GUN_SET: the handling sets of each stand.
STAND_SETS = {"pistol": ["pistol"], "revolver": ["revolver"], "smg": ["ar15"], "machine_pistol": ["pistol"],
              "carbine": ["ar15"], "rifle": ["ar15"], "bullpup": ["ar15"], "burst_rifle": ["ar15"],
              "battle_rifle": ["ar15"], "lmg": ["ar15"], "drum_shotgun": ["ar15"], "marksman": ["ar15", "bolt"],
              "sniper": ["bolt"], "shotgun": ["pump"], "launcher": [], "grenade_launcher": []}
STAND = {
    "rifle": "ak12 m7", "carbine": "m4a1 hk416a5 mcx_rattler bren2 m27", "bullpup": "aug_a3 famas_g2 rfb",
    "battle_rifle": "scar_h mk14_ebr", "marksman": "g28 vss sr25", "lmg": "m249 m250 pkp negev_ng7",
    "pistol": "m17 glock18c five_seven mk23 desert_eagle", "revolver": "rhino60",
    "smg": "mp5a5 vector45 p90 vityaz mpx", "machine_pistol": "mp7a2 apc9k",
    "sniper": "axmc mrad m107a1 dvl10 m2010", "shotgun": "m1014 m590a1 ksg m26_mass", "drum_shotgun": "saiga12k",
    "launcher": "carl_gustaf javelin stinger", "grenade_launcher": "mgl_m32",
}
STAND_OF = {g: s for s, names in STAND.items() for g in names.split()}


def T(sid, a, b, how="", pitch=1.0):
    return [gc.layer(mh.t(sid, a, b, how, pitch))]


# Each gun's handling pitch (heavier parts lower) and, where a recording of the gun or its family exists, its cues.
PITCH = {
    "m4a1": 1.0, "ak12": 1.0, "hk416a5": 0.95, "m7": 0.86, "aug_a3": 1.06, "famas_g2": 1.1, "mcx_rattler": 1.12,
    "bren2": 0.92, "rfb": 0.82, "m27": 0.9, "scar_h": 0.84, "g28": 0.88, "mk14_ebr": 0.8, "vss": 1.08, "sr25": 0.94,
    "m249": 0.96, "m250": 0.88, "pkp": 0.82, "negev_ng7": 0.92, "m17": 1.0, "glock18c": 1.0, "five_seven": 1.08,
    "mk23": 0.94, "desert_eagle": 0.76, "rhino60": 0.9, "mp5a5": 1.18, "vector45": 1.12, "p90": 1.3, "vityaz": 1.0,
    "mpx": 1.22, "mp7a2": 1.34, "apc9k": 1.24, "axmc": 0.9, "mrad": 0.95, "m107a1": 0.72, "dvl10": 1.02,
    "m2010": 0.98, "m1014": 1.05, "m590a1": 1.0, "ksg": 1.1, "saiga12k": 0.9, "m26_mass": 1.2, "carl_gustaf": 0.85,
    "javelin": 0.78, "stinger": 1.05, "mgl_m32": 1.0,
}
GLOCK = {
    "mag_release": [T(880542, 1.69, 1.83), T(880542, 5.12, 5.33), T(880542, 8.20, 8.30)],
    "mag_out": [T(880542, 3.48, 4.02), T(880542, 8.67, 8.95)],
    "mag_seat": [T(880542, 6.00, 6.39), T(880542, 10.54, 10.92)],
    "rack_back": [T(393734, 20.89, 21.20), T(393734, 10.90, 11.01)],
    "rack_fwd": [T(393734, 15.67, 15.80), T(393734, 22.76, 22.89)],
    "dry": [T(880542, 16.75, 16.91), T(393734, 3.85, 3.92), T(393734, 7.32, 7.43)],
}
SIG = {"rack_back": [T(442560, 0.915, 1.17), T(442560, 0.915, 1.17, pitch=0.96)],
       "rack_fwd": [T(711555, 0.0, 0.33), T(442560, 1.185, 1.45)]}
M1911 = {"rack_back": [T(142891, 2.03, 2.46), T(142891, 9.70, 9.94)],
         "rack_fwd": [T(827946, 0.0, 0.09), T(142891, 6.14, 6.41)]}
MP = {"mag_out": [T(567612, 54.93, 55.14), T(567612, 60.78, 61.02)],
      "mag_seat": [T(567612, 73.61, 74.25), T(567612, 77.30, 77.86)],
      "dry": [T(567612, 28.31, 28.40), T(567612, 44.39, 44.48), T(567612, 64.79, 65.08)]}
AK12 = {"mag_out": [T(843990, 2.79, 3.31), T(843990, 15.19, 16.19)],
        "mag_slide_in": [T(843990, 4.24, 4.67), T(843990, 17.88, 18.17)],
        "mag_seat": [T(843990, 5.58, 6.50), T(843990, 18.29, 19.00)],
        "charge_back": [T(843990, 12.42, 12.96, "a"), T(843990, 23.95, 24.72, "a")],
        "charge_fwd": [T(843990, 12.42, 12.96, "b"), T(843990, 23.95, 24.72, "b")]}
AKS = {"charge_back": [T(122690, 5.32, 5.76, "a"), T(122690, 9.11, 9.49, "a")],
       "charge_fwd": [T(122690, 5.32, 5.76, "b"), T(122690, 9.11, 9.49, "b")]}
MP5 = {"mag_out": [T(616757, 0.0, 0.18), T(616757, 0.0, 0.18, pitch=0.94)],
       "mag_seat": [T(616757, 0.50, 0.82), T(616757, 0.50, 0.82, pitch=0.95)],
       "charge_fwd": [T(616757, 1.01, 1.41), T(616757, 1.01, 1.41, pitch=0.96)]}
MOSSBERG = {"pump_back": [T(155019, 15.75, 16.64, "a"), T(155019, 30.21, 31.15, "a"), T(155019, 36.35, 37.18, "a")],
            "pump_fwd": [T(155019, 15.75, 16.64, "b"), T(155019, 30.21, 31.15, "b"), T(155019, 36.35, 37.18, "b")]}
WINCHESTER = [T(790979, 6.44, 7.18), T(790979, 8.53, 9.27), T(790979, 2.35, 2.96)]
REAL_CUES = {
    "glock18c": GLOCK, "m17": dict(GLOCK, **SIG), "mk23": M1911, "desert_eagle": M1911, "five_seven": MP,
    "ak12": AK12, "vityaz": AKS, "saiga12k": AKS, "mp5a5": MP5, "mpx": {"charge_fwd": MP5["charge_fwd"]},
    "m590a1": dict(MOSSBERG, shell_load=WINCHESTER), "ksg": {"shell_load": WINCHESTER},
    "m1014": {"shell_load": WINCHESTER},
}
REC_IDS = {880542, 393734, 567612, 142891, 827946, 442560, 711555, 843990, 122690, 155019, 790979, 616757}

_fetch = mh.fetch


def fetch(sid):
    path = os.path.join(SOUNDS, str(sid), "sound.ogg")
    return path if os.path.exists(path) else _fetch(sid)


mh.fetch = fetch


def shelf(x, low_db, high_db):
    if low_db == 0.0 and high_db == 0.0:
        return x
    spec = np.fft.rfft(x)
    hz = np.fft.rfftfreq(len(x), 1.0 / RATE)
    low = 1.0 / (1.0 + (hz / 220.0) ** 2)
    high = 1.0 - 1.0 / (1.0 + (hz / 3200.0) ** 2)
    spec *= 10 ** ((low_db * low + high_db * high) / 20.0)
    return np.fft.irfft(spec, len(x))


def shot_at(sid, start):
    x = L["load"](os.path.join(SOUNDS, str(sid), "sound.ogg"))
    return L["trim"](x[int(start * RATE): int((start + 2.2) * RATE)])


def sources(spec):
    if spec[0] == "lib":
        return F["take"](spec[1], spec[2]), F["take"](spec[1], spec[3])
    return shot_at(spec[1], spec[2]), shot_at(spec[3], spec[4])


def clack(gun, pitch):
    y = mh.cut(mh.t(263513, 4.23, 4.46, pitch=pitch))
    return F["norm"](y)


def suppressed(gun, x, source, pitch, n):
    """The near and far layers behind a suppressor. A recorded suppressed shot where there is one, else this gun's
    own recording with the muzzle blast taken off it: top rolled off, a gas hiss, the action working, and for a
    supersonic round its crack left in."""
    F_ = F
    if isinstance(source, int):
        y = F_["pitched"](shot_at(source, 0.0), (1.0 if n == 0 else 0.96))
        y = F_["norm"](y[: int(0.55 * RATE)].copy())
    else:
        src = x[: int(0.5 * RATE)].copy()
        cut_hz = 2400.0 if gun in SUBSONIC else 4200.0
        y = F_["lowpass"](src, cut_hz, 2)
        y -= F_["lowpass"](y, 90.0, 2)
        y = F_["norm"](y) * F_["decay"](len(y), 0.09 if gun not in SUBSONIC else 0.07, 0.004)
        rng = np.random.default_rng(800 + n)
        gas = F_["band"](rng.standard_normal(len(y)), 700.0, 5200.0) * F_["decay"](len(y), 0.045, 0.002)
        y = y + 0.45 * F_["norm"](gas)
        if gun not in SUBSONIC:
            crack = src - F_["lowpass"](src, 2500.0, 2)
            y = y + 0.35 * F_["norm"](crack * F_["decay"](len(crack), 0.006, 0.0005))
    if gun not in BOLT_ACTION:
        c = clack(gun, pitch * (1.0 if n == 0 else 0.95))
        at = int(0.022 * RATE)
        out = np.zeros(max(len(y), at + len(c)))
        out[: len(y)] += y
        out[at: at + len(c)] += 0.3 * c
        y = out
    f = min(int(0.05 * RATE), len(y) // 3)
    y[-f:] *= np.linspace(1, 0, f) ** 2
    far = F_["lowpass"](y, 1100.0, 3)
    return F_["levelled"](y, -24.0 if gun in SUBSONIC else -21.0), F_["levelled"](far, -34.0)


def loudest(y):
    """The level in dB of the loudest 200 ms, as tools/audit_fire_sounds.py weighs a report."""
    win = int(0.2 * RATE)
    power = np.convolve(np.asarray(y, dtype=np.float64) ** 2, np.ones(win) / win)
    return 10 * np.log10(max(power.max(), 1e-18))


def under(y, open_report, db):
    """[param y] brought at least [param db] under [param open_report]."""
    over = loudest(y) - (loudest(open_report) - db)
    return y * 10 ** (-over / 20.0) if over > 0 else y


def build_fire(gun):
    cls, spec, pitch, hz, low_db, high_db, _real, sup = FIRE[gun]
    body_db, far_db, punch = CLASSES[cls]
    folder = os.path.join(ASSETS, gun)
    os.makedirs(folder, exist_ok=True)
    base, far_base = sources(spec)
    for n in range(2):
        factor = pitch * (1.0 if n == 0 else 0.955)
        x = F["norm"](shelf(F["pitched"](base, factor), low_db, high_db))
        f = F["norm"](shelf(F["pitched"](far_base, factor), low_db, high_db * 0.5))
        dry = x.copy()
        if punch:
            x, f = F["voiced"](x, *punch[:3]), F["voiced"](f, punch[0], punch[1] * 0.5, punch[2])
        attack, body, late = L["split"](x)
        if punch and punch[3] is not None:
            body = body + F["matched"](body, F["thump"](len(body), hz * factor, 90 + n), punch[3])
        if gun == "axmc":  # "bam": a long deep boom under the report, far past the other bolt guns
            body = body + F["matched"](body, F["boom"](len(body), hz, 90 + n, 0.3), 4.0)
        elif cls == "fifty" or gun == "mrad":  # the Mk22's .300 Norma: its muzzle brake throws a heavy thud
            body = body + F["matched"](body, F["boom"](len(body), hz, 90 + n, 0.22), 0.0)
        parts = {
            "attack": F["levelled"](attack, None),
            "body": F["levelled"](body, body_db),
        }
        for name, y in parts.items():
            F["save"](os.path.join(folder, "%s_%d.ogg" % (name, n)), y)
        L["write"](os.path.join(folder, "tail_outdoor_%d.ogg" % n), L["outdoor_for"](x, late, 700 + n),
                   punch[4] if punch else L["OUTDOOR_DB"])
        distant = L["far_for"](f, 40 + n)
        if cls in ("sniper", "fifty", "shotgun"):
            boom = F["boom"](len(distant), hz * factor, 140 + n, 0.2)
            distant = distant + F["matched"](distant, boom, 0.0 if cls == "fifty" else -2.0)
        F["save"](os.path.join(folder, "far_%d.ogg" % n), F["levelled"](distant, far_db))
        if sup == "integral":  # its only report is the suppressed one
            near, far = suppressed(gun, dry, "own", pitch, n)
            F["save"](os.path.join(folder, "attack_%d.ogg" % n), near[: int(0.045 * RATE)])
            F["save"](os.path.join(folder, "body_%d.ogg" % n), near)
            F["save"](os.path.join(folder, "far_%d.ogg" % n), far)
            L["write"](os.path.join(folder, "tail_outdoor_%d.ogg" % n), L["outdoor_for"](near, near, 700 + n), -26.0)
        elif sup is not None:
            near, far = suppressed(gun, dry, sup, pitch, n)
            near, far = under(near, parts["body"], 6.0), under(far, F["levelled"](distant, far_db), 6.0)
            F["save"](os.path.join(folder, "suppressed_body_%d.ogg" % n), near)
            F["save"](os.path.join(folder, "suppressed_far_%d.ogg" % n), far)


def seeker(at, hz, on, off, count, db):
    """A launcher's sight unit: [param count] beeps of [param hz], generated."""
    return [gc.layer(("whine", hz, hz, on), at + i * (on + off), db) for i in range(count)]


def base_cues(gun):
    stand = STAND_OF[gun]
    cues = {}
    for name in STAND_SETS[stand]:
        for cue, takes in mh.SETS[name].items():
            cues[cue] = [[gc.layer(take)] for take in takes]
    cues.update(gc.RELOADS.get(stand, {}))
    cues["draw"] = [gc.DRAWS[stand]]
    return cues


def repitch(layers, factor):
    out = []
    for take, at, db in layers:
        if take[0] != "whine":
            take = take[:4] + (take[4] * factor,)
        out.append((take, at, db))
    return out


def build_cues(gun):
    cues = {}
    for cue, variants in base_cues(gun).items():
        cues[cue] = [repitch(v, PITCH[gun]) for v in variants]
    cues.update(REAL_CUES.get(gun, {}))
    if gun in ("javelin", "stinger"):
        hz, on, count = (1400.0, 0.07, 3) if gun == "javelin" else (620.0, 0.16, 4)
        cues["draw"] = [cues["draw"][0] + seeker(0.75, hz, on, 0.09, count, -12.0)]
    if "dry" not in cues:
        cues["dry"] = [[gc.layer(mh.t(725402, 0.0, 0.26, pitch=PITCH[gun] * 0.8))]]
    folder = os.path.join(ASSETS, gun)
    for old in os.listdir(folder):
        if old.startswith("cue_") and old.endswith(".ogg"):
            os.remove(os.path.join(folder, old))
    for cue, variants in cues.items():
        goal = gc.DRAW_LUFS if cue == "draw" else mh.target(cue)
        for n, layers in enumerate(variants):
            y = mh.levelled(gc.mix(layers), goal)
            mh.write(os.path.join(folder, "cue_%s_%d.ogg" % (cue, n)), y)
    return {cue: len(v) for cue, v in cues.items()}


def build_claymore():
    """The M18A1 is placed and fired from an M57 clacker: its report is the firing device's clicks."""
    folder = os.path.join(ASSETS, "claymore")
    os.makedirs(folder, exist_ok=True)
    for n, p in enumerate((1.0, 0.94)):
        click = F["norm"](mh.cut(mh.t(725402, 0.0, 0.26, pitch=0.75 * p)))
        lever = F["norm"](mh.cut(mh.t(589848, 0.03, 0.42, pitch=0.8 * p)))
        y = np.zeros(int(0.7 * RATE))
        for at, part, gain in ((0.0, lever, 0.8), (0.13, click, 1.0), (0.29, click, 0.9)):
            a = int(at * RATE)
            y[a: a + len(part)] += gain * part[: len(y) - a]
        F["save"](os.path.join(folder, "attack_%d.ogg" % n), F["levelled"](y[: int(0.05 * RATE)], None) * 0.3)
        F["save"](os.path.join(folder, "body_%d.ogg" % n), F["levelled"](y, -24.0))
        F["save"](os.path.join(folder, "far_%d.ogg" % n), F["levelled"](F["lowpass"](y, 1500.0), -44.0))
        L["write"](os.path.join(folder, "tail_outdoor_%d.ogg" % n), F["lowpass"](y, 2000.0), -36.0)
    cues = {"draw": [[gc.cloth(), gc.tick(0.2, 0.7), gc.tick(0.45, 0.6, -3)]],
            "dry": [[gc.layer(mh.t(725402, 0.0, 0.26, pitch=0.75))]]}
    for old in os.listdir(folder):
        if old.startswith("cue_") and old.endswith(".ogg"):
            os.remove(os.path.join(folder, old))
    for cue, variants in cues.items():
        for n, layers in enumerate(variants):
            y = mh.levelled(gc.mix(layers), gc.DRAW_LUFS if cue == "draw" else mh.target(cue))
            mh.write(os.path.join(folder, "cue_%s_%d.ogg" % (cue, n)), y)
    return {cue: len(v) for cue, v in cues.items()}


IMPORT = """[remap]

importer="oggvorbisstr"
type="AudioStreamOggVorbis"
path="res://.godot/imported/%(name)s-%(md5)s.oggvorbisstr"

[deps]

source_file="%(res)s"
dest_files=["res://.godot/imported/%(name)s-%(md5)s.oggvorbisstr"]

[params]

loop=false
loop_offset=0
bpm=0
beat_count=0
bar_beats=4
"""


def write_imports(gun):
    import hashlib
    folder = os.path.join(ASSETS, gun)
    for name in sorted(os.listdir(folder)):
        path = os.path.join(folder, name + ".import")
        if name.endswith(".ogg") and not os.path.exists(path):
            res = "res://addons/fc_weapons/assets/sounds/%s/%s" % (gun, name)
            with open(path, "w") as f:
                f.write(IMPORT % {"name": name, "res": res, "md5": hashlib.md5(res.encode()).hexdigest()})
    for name in os.listdir(folder):
        if name.endswith(".ogg.import") and not os.path.exists(os.path.join(folder, name[: -len(".import")])):
            os.remove(os.path.join(folder, name))


def write_table(table):
    lines = ["extends RefCounted", "## Each modern gun's own handling cues and how many variants it has. Generated by",
             "## tools/make_modern_sounds.py; do not edit.", "", "const CUES := {"]
    for gun in sorted(table):
        cues = ", ".join('&"%s": %d' % (c, n) for c, n in sorted(table[gun].items()))
        lines.append('\t&"%s": {%s},' % (gun, cues))
    lines += ["}", ""]
    with open(CUE_TABLE, "w") as f:
        f.write("\n".join(lines))


def main():
    wanted = sys.argv[1:] or list(FIRE) + ["claymore"]
    table = {}
    for gun in wanted:
        if gun == "claymore":
            table[gun] = build_claymore()
        else:
            build_fire(gun)
            table[gun] = build_cues(gun)
        write_imports(gun)
        print(gun, len([n for n in os.listdir(os.path.join(ASSETS, gun)) if n.endswith(".ogg")]), "files")
    if not sys.argv[1:]:
        write_table(table)


if __name__ == "__main__":
    main()
