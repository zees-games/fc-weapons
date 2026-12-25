"""Gives minigun.glb the lower pistol grip its firing hand holds in first person (our own geometry, no new licence): held by the model's top
rear handle, the right forearm lies across the gun; held from under the rear strut, both arms stay below it. A trigger housing and a collar on
the strut's foot, a raked grip, its butt cap and a trigger, all plain-material nodes named aw_part_grip_*. Only missing parts are added, so run it
again after tools/build_sf_rifles.py rebuilds the gun. They are black rubber: as add_sights' `sight_metal` they drew as a flat blue-grey slab. Pure python: python3 tools/add_minigun_grip.py"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import add_sights as s
import glb_parts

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
## Ribs round the handle, 1.2 mm proud, so the grip is not a plain slab beside the textured gun.
RIBS = 7
RIB = 0.0012
MATERIAL = 'part_rubber'  # rough: part_black still mirrored the sky blue


def rib(k):
    def ring(t):
        z = -0.012 - 0.020 * t
        return (-0.017 - RIB, 0.017 + RIB, z - RIB, z + 0.040 - 0.002 * t + RIB, -0.270 + 0.100 * t)
    t = 0.10 + 0.115 * k
    return s.taper(ring(t), ring(t + 0.045))


def drop_unused_materials(j):
    prims = [p for m in j['meshes'] for p in m['primitives'] if 'material' in p]
    used = sorted({p['material'] for p in prims})
    for p in prims:
        p['material'] = used.index(p['material'])
    j['materials'] = [j['materials'][i] for i in used]


def main():
    j, bin_ = s.load(MODEL)
    have = {n.get('name') for n in j['nodes']}
    parts = [(PREFIX + name, shape) for name, shape in PARTS + [('rib%d' % k, rib(k)) for k in range(RIBS)]]
    missing = [p for p in parts if p[0] not in have]
    if missing:
        s.add_parts(j, bin_, missing, [], 'minigun', seated=False)
    names = [m.get('name') for m in j['materials']]
    if MATERIAL not in names:
        colour, metallic, roughness = glb_parts.MATERIALS[MATERIAL]
        j['materials'].append({'name': MATERIAL, 'pbrMetallicRoughness': {
            'baseColorFactor': colour + [1.0], 'metallicFactor': metallic, 'roughnessFactor': roughness}})
        names.append(MATERIAL)
    for n in j['nodes']:
        if n.get('name', '').startswith(PREFIX):
            for prim in j['meshes'][n['mesh']]['primitives']:
                prim['material'] = names.index(MATERIAL)
    drop_unused_materials(j)
    s.save(MODEL, j, bin_)
    print('minigun: %d grip parts added' % len(missing))


if __name__ == '__main__':
    main()
