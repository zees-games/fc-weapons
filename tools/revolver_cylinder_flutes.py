"""Revolver: the cylinder read as a smooth grey ball (FC judge, revolver). Adds six dark flutes on the mantle and six dark
chamber mouths on the muzzle and rear faces as aw_part_* nodes (glb_parts.py). asset.extras.aw_r18_cylinder marks it done.
Usage: python3 -I tools/revolver_cylinder_flutes.py   (numpy)"""
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_parts as g  # noqa: E402

PATH = os.path.join(HERE, '..', 'addons', 'fc_weapons', 'assets', 'models', 'revolver.glb')
C = (0.0013, 0.0206)     # cylinder axis (x, y), measured from the mesh bounds
Z0, Z1 = -0.0686, -0.0276
R = 0.018


def main():
    j, b = g.read_glb(PATH)
    ex = j['asset'].setdefault('extras', {})
    if ex.get('aw_r18_cylinder'):
        print('already done')
        return
    p = g.Parts(j, b)
    zm = (Z0 + Z1) / 2
    for i in range(6):
        a = math.radians(30 + 60 * i)   # flutes between the chambers
        ca, sa = math.cos(a), math.sin(a)
        rot = np.array([[math.cos(a - math.pi / 2), -math.sin(a - math.pi / 2), 0], [math.sin(a - math.pi / 2), math.cos(a - math.pi / 2), 0], [0, 0, 1]])
        p.box('part_black', (C[0] + (R - 0.0004) * ca, C[1] + (R - 0.0004) * sa, zm), (0.0075, 0.0016, 0.028), rot)
        a2 = math.radians(60 * i)
        for z, s in ((Z0 - 0.0002, -1), (Z1 + 0.0002, 1)):
            p.cyl('part_black', (C[0] + 0.0105 * math.cos(a2), C[1] + 0.0105 * math.sin(a2), z), 0.0042, 0.0042, 0.0006, 'z', 16)
    p.finish('r18_cylinder')
    ex['aw_r18_cylinder'] = True
    g.write_glb(PATH, j, g.compact(j, b))
    print('written', PATH)


if __name__ == '__main__':
    main()
