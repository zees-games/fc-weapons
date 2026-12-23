"""Gives minigun.glb the lower pistol grip its firing hand holds in first person (our own geometry, no new licence): held by the model's top
rear handle, the right forearm lies across the gun; held from under the rear strut, both arms stay below it. A trigger housing and a collar on
the strut's foot, a raked grip, its butt cap and a trigger, all plain-material nodes named aw_part_grip_*. A model that already has them is left alone, so run it
again after tools/build_sf_rifles.py rebuilds the gun. Pure python: python3 tools/add_minigun_grip.py"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import add_sights as s

MODEL = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'addons', 'fc_weapons', 'assets', 'models', 'minigun.glb')
PREFIX = 'aw_part_grip_'
## Metres, the model's own space (muzzle -Z); the strut's foot is at y -0.163, z -0.022..-0.010.
PARTS = [
    ('housing', s.box(-0.020, 0.020, -0.165, -0.136, -0.090, -0.012)),
    ('collar', s.box(-0.022, 0.022, -0.172, -0.155, -0.034, 0.006)),
    ('handle', s.taper((-0.017, 0.017, -0.012, 0.028, -0.270), (-0.017, 0.017, -0.032, 0.006, -0.170))),
    ('butt', s.box(-0.020, 0.020, -0.281, -0.268, -0.016, 0.032)),
    ('trigger', s.box(-0.004, 0.004, -0.196, -0.170, -0.042, -0.033)),
]


def main():
    j, bin_ = s.load(MODEL)
    if any(n.get('name', '').startswith(PREFIX) for n in j['nodes']):
        return print('minigun: already has its grip')
    s.add_parts(j, bin_, [(PREFIX + name, shape) for name, shape in PARTS], [], 'minigun', seated=False)
    s.save(MODEL, j, bin_)
    print('minigun: %d grip parts added' % len(PARTS))


if __name__ == '__main__':
    main()
