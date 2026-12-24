#!/usr/bin/env python3
"""Cuts each gun's OWN handling cues into assets/sounds/<gun>/cue_NAME_N.ogg: the draw (the sound of getting that weapon
out) for every gun, and the reload cues of the guns the shared sets cannot voice (shotgun shells, the belt guns, the
launchers, the break-action derringer, the energy cells). AwGunCues.CUES lists what this writes; a gun's own cue wins
over its shared set's and over gs-audio's stock.

Everything is layered from CC0 recordings on Freesound (the sources of tools/make_handling_sounds.py and EXTRA below),
apart from the energy guns' electric whine, which is generated here.

Needs numpy and ffmpeg. Run: python3 tools/make_gun_cues.py  (rewrites every gun's cue_*.ogg, prints the CUES table).
"""
import os

import numpy as np

import make_handling_sounds as mh
from make_handling_sounds import RATE, t

GUN_SOUNDS = os.path.join(os.path.dirname(mh.OUT))

# Freesound id: (preview url, what it is, author). All CC0 1.0.
EXTRA = {
    882671: ("https://cdn.freesound.org/previews/882/882671_7157894-hq.ogg", "SPAS 12 loaded with three shells", "serøutōnin--deprivəd"),
    881369: ("https://cdn.freesound.org/previews/881/881369_7157894-hq.ogg", "M60 reload with the belt and top cover", "serøutōnin--deprivəd"),
    725401: ("https://cdn.freesound.org/previews/725/725401_7157894-hq.ogg", "Rocket inserted into an RPG-7", "serøutōnin--deprivəd"),
    520047: ("https://cdn.freesound.org/previews/520/520047_6759617-hq.ogg", "Grenade launcher cycle and reload", "xFromarge1"),
    210102: ("https://cdn.freesound.org/previews/210/210102_3278936-hq.ogg", "Brass casing dropped on concrete", "GrayJoy"),
}
mh.SOURCES.update(EXTRA)

DRAW_LUFS = -18.0


def layer(take, at=0.0, db=0.0):
    """One recording in a composite: a take, when it starts and its level against the other layers."""
    return (take, at, db)


# The recordings a draw is made of.
def cloth(db=-9.0, pitch=1.0):
    return layer(t(239959, 0.49, 0.95, pitch=pitch), 0.0, db)


def charge_back(at, pitch=1.0, db=0.0):
    return layer(t(263513, 3.435, 3.90, "a", pitch), at, db)


def charge_fwd(at, pitch=1.0, db=0.0):
    return layer(t(263513, 3.435, 3.90, "b", pitch), at, db)


def mag_slap(at, pitch=1.0, db=0.0):
    return layer(t(263513, 1.545, 1.80, pitch=pitch), at, db)


def mag_catch(at, pitch=1.0, db=0.0):
    return layer(t(263513, 2.835, 3.11, pitch=pitch), at, db)


def slide(at, pitch=1.0, db=0.0):
    return layer(t(442560, 1.185, 1.45, pitch=pitch), at, db)


def slide_back(at, pitch=1.0, db=0.0):
    return layer(t(442560, 0.915, 1.17, pitch=pitch), at, db)


def bolt(at, a, b, pitch=1.0, db=0.0):
    return layer(t(370345, a, b, pitch=pitch), at, db)


def pump(at, how, pitch=1.0, db=0.0):
    return layer(t(755495, 1.31, 1.91, how, pitch), at, db)


def cylinder(at, pitch=1.0, db=0.0):
    return layer(t(795318, 0.655, 0.80, pitch=pitch), at, db)


def tick(at, pitch=1.0, db=0.0):
    return layer(t(795318, 1.545, 1.69, pitch=pitch), at, db)


def chain(at, pitch=1.0, db=0.0):
    return layer(t(881369, 2.73, 3.25, pitch=pitch), at, db)


def clamp(at, pitch=1.0, db=0.0):
    return layer(t(881369, 6.06, 6.37, pitch=pitch), at, db)


def tube_lock(at, pitch=1.0, db=0.0):
    return layer(t(725401, 6.28, 6.71, pitch=pitch), at, db)


def tube_knock(at, pitch=1.0, db=0.0):
    return layer(t(725401, 3.65, 3.90, pitch=pitch), at, db)


def whine(at, lo, hi, sec, db=0.0):
    """A capacitor spinning up (lo < hi) or draining: generated, two partials and a faint crackle."""
    return layer(("whine", lo, hi, sec), at, db)


# gun -> the layers of its draw. What is heard is what the gun is: its weight (pitch) and its own action.
DRAWS = {
    "pistol": [cloth(), slide(0.24, 1.0)],
    "machine_pistol": [cloth(), mag_slap(0.16, 1.3, -6), slide_back(0.30, 1.1), slide(0.44, 1.15)],
    "derringer": [cloth(-7, 1.15), tick(0.22, 1.35), tick(0.33, 1.6, -3)],
    "revolver": [cloth(), cylinder(0.22, 0.9), tick(0.38, 0.8)],
    "smg": [cloth(), charge_back(0.18, 1.3), charge_fwd(0.36, 1.3)],
    "carbine": [cloth(), charge_back(0.20, 1.12), charge_fwd(0.40, 1.12)],
    "rifle": [cloth(), charge_back(0.20, 0.88), charge_fwd(0.42, 0.88)],
    "bullpup": [cloth(), mag_catch(0.18, 1.1, -4), charge_fwd(0.36, 0.98)],
    "burst_rifle": [cloth(), charge_fwd(0.20, 1.05), tick(0.40, 1.1, -4)],
    "battle_rifle": [cloth(), mag_slap(0.16, 0.85, -5), charge_back(0.34, 0.78), charge_fwd(0.56, 0.78)],
    "marksman": [cloth(), charge_fwd(0.20, 0.9, -2), bolt(0.42, 6.785, 7.02)],
    "sniper": [cloth(), bolt(0.18, 5.755, 5.95, 0.92), bolt(0.33, 6.04, 6.32, 0.92), bolt(0.55, 6.365, 6.67, 0.92),
               bolt(0.78, 6.785, 7.02, 0.92)],
    "shotgun": [cloth(), pump(0.18, "a"), pump(0.38, "b")],
    "drum_shotgun": [cloth(), mag_slap(0.18, 0.68), charge_back(0.40, 0.72), charge_fwd(0.60, 0.72)],
    "lmg": [cloth(-8, 0.85), clamp(0.18, 0.85), chain(0.28, 0.9, -7), charge_fwd(0.55, 0.7)],
    "minigun": [cloth(-8, 0.75), tube_knock(0.16, 0.6), chain(0.34, 0.75, -6), whine(0.45, 90, 240, 0.4, -14)],
    "launcher": [cloth(-8, 0.8), tube_knock(0.22, 0.72), tube_lock(0.46, 0.8, -3)],
    "quad_launcher": [cloth(-8, 0.8), tube_knock(0.18, 0.6), tube_knock(0.34, 0.66, -3), tube_lock(0.52, 0.72)],
    "grenade_launcher": [cloth(-8, 0.85), cylinder(0.20, 0.6), tick(0.34, 0.55), tube_lock(0.46, 1.0, -6)],
    "beamer": [cloth(), mag_slap(0.18, 1.15, -4), whine(0.24, 420, 2600, 0.5, -8)],
    "charge_rifle": [cloth(), mag_slap(0.18, 0.75, -3), whine(0.26, 160, 1500, 0.65, -7)],
}

# gun -> cue -> variants, each a list of layers. Levelled to the stock cue of the same name (mh.target).
RELOADS = {
    "shotgun": {"shell_load": [[layer(t(882671, 0.0, 0.26))], [layer(t(882671, 0.59, 1.10))], [layer(t(882671, 1.55, 1.82))]]},
    "lmg": {
        "cover_open": [[layer(t(881369, 0.15, 0.70))]], "box_out": [[layer(t(881369, 1.31, 1.80))]],
        "box_in": [[layer(t(881369, 2.06, 2.65))]], "belt_lay": [[layer(t(881369, 2.73, 3.55))]],
        "cover_close": [[layer(t(881369, 6.06, 6.38))]], "cover_slap": [[layer(t(881369, 6.48, 6.70))]],
    },
    "minigun": {
        "cover_open": [[layer(t(881369, 0.15, 0.70, pitch=0.82))]], "box_out": [[layer(t(881369, 4.72, 5.45, pitch=0.82))]],
        "box_in": [[layer(t(881369, 5.05, 5.55, pitch=0.82))]], "belt_lay": [[layer(t(881369, 2.73, 3.55, pitch=0.85))]],
        "cover_close": [[layer(t(881369, 6.06, 6.38, pitch=0.8))]], "cover_slap": [[layer(t(881369, 6.48, 6.70, pitch=0.8))]],
    },
    "drum_shotgun": {
        "mag_out": [[layer(t(263513, 0.205, 0.50, pitch=0.72))], [layer(t(263513, 2.195, 2.46, pitch=0.72))]],
        "mag_seat": [[layer(t(263513, 1.545, 1.80, pitch=0.7)), tube_knock(0.04, 0.7, -10)],
                     [layer(t(263513, 2.835, 3.11, pitch=0.7)), tube_knock(0.04, 0.66, -10)]],
    },
    "launcher": {
        "shell_load": [[layer(t(725401, 1.82, 2.45))]],
        "break_close": [[tube_lock(0.0)]],
    },
    "quad_launcher": {
        "shell_load": [[layer(t(725401, 3.65, 4.30, pitch=0.92))], [layer(t(725401, 3.65, 4.30, pitch=0.86))]],
        "break_close": [[layer(t(725401, 5.40, 6.01, pitch=0.9))]],
    },
    "grenade_launcher": {
        "cyl_open": [[cylinder(0.0, 0.66), tick(0.14, 0.6, -3)]],
        "case_eject": [[layer(t(210102, 9.93, 10.75, pitch=0.6))]],
        "shell_load": [[layer(t(520047, 0.0, 0.36, pitch=0.9))], [layer(t(520047, 0.0, 0.36, pitch=0.83))]],
        "cyl_close": [[layer(t(725401, 7.49, 7.60, pitch=0.8)), cylinder(0.0, 0.7, -5)]],
    },
    "derringer": {
        "break_open": [[tick(0.0, 1.25), slide_back(0.05, 1.3, -8)]],
        "case_eject": [[layer(t(210102, 2.54, 2.95))], [layer(t(210102, 9.93, 10.75, pitch=1.1))]],
        "shell_load": [[tick(0.0, 1.1), tick(0.06, 1.5, -6)]],
        "break_close": [[slide(0.0, 1.35)]],
    },
    "beamer": {
        "cell_out": [[layer(t(263513, 0.205, 0.50, pitch=1.05)), whine(0.0, 1400, 220, 0.3, -12)]],
        "cell_in": [[layer(t(263513, 1.545, 1.80, pitch=1.1)), whine(0.08, 500, 900, 0.16, -14)]],
        "cell_charge": [[whine(0.0, 300, 2400, 0.55), tick(0.5, 1.6, -8)]],
    },
    "charge_rifle": {
        "cell_out": [[layer(t(263513, 0.205, 0.50, pitch=0.8)), whine(0.0, 900, 110, 0.4, -10)]],
        "cell_in": [[layer(t(263513, 1.545, 1.80, pitch=0.78)), whine(0.1, 220, 420, 0.22, -12)]],
        "cell_charge": [[whine(0.0, 140, 1600, 0.75), tube_lock(0.66, 1.2, -9)]],
    },
}


def synth(lo, hi, sec):
    n = int(sec * RATE)
    at = np.linspace(0.0, 1.0, n)
    phase = 2 * np.pi * np.cumsum(lo * (hi / lo) ** at) / RATE
    y = np.sin(phase) + 0.35 * np.sin(2.01 * phase) + 0.12 * np.sin(3.98 * phase)
    y *= 1.0 + 0.25 * np.sin(2 * np.pi * np.cumsum(np.linspace(18, 46, n)) / RATE)
    y += 0.08 * np.random.default_rng(int(lo + hi)).standard_normal(n)
    env = np.minimum(1.0, at / 0.12) * np.minimum(1.0, (1.0 - at) / 0.18)
    return 0.3 * y * env


def mix(layers):
    parts = []
    for take, at, db in layers:
        y = synth(*take[1:]) if take[0] == "whine" else mh.cut(take)
        y = y / (np.max(np.abs(y)) + 1e-9) * 10 ** (db / 20.0)
        parts.append((int(at * RATE), y))
    out = np.zeros(max(a + len(y) for a, y in parts))
    for a, y in parts:
        out[a: a + len(y)] += y
    return out


def main():
    table = {}
    for gun in sorted(set(DRAWS) | set(RELOADS)):
        folder = os.path.join(GUN_SOUNDS, gun)
        for old in os.listdir(folder):
            if old.startswith("cue_") and old.endswith(".ogg"):
                os.remove(os.path.join(folder, old))
        cues = dict(RELOADS.get(gun, {}))
        if gun in DRAWS:
            cues["draw"] = [DRAWS[gun]]
        for cue, variants in cues.items():
            goal = DRAW_LUFS if cue == "draw" else mh.target(cue)
            for n, layers in enumerate(variants):
                y = mh.levelled(mix(layers), goal)
                mh.write(os.path.join(folder, "cue_%s_%d.ogg" % (cue, n)), y)
                print("%s/cue_%s_%d  %.2fs  %.1f LUFS" % (gun, cue, n, len(y) / RATE, mh.lufs(y)))
        table[gun] = {cue: len(v) for cue, v in cues.items()}
    print("const CUES := {")
    for gun, cues in table.items():
        print('\t&"%s": {%s},' % (gun, ", ".join('&"%s": %d' % (c, n) for c, n in cues.items())))
    print("}")


if __name__ == "__main__":
    main()
