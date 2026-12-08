"""Thickens the smg's magazine (it read as a thin rod beside the receiver at view distance): the `magazine` mesh is scaled about its own
centre line, 1.45x across and 1.3x along the gun, in place. The glb's asset.extras.aw_fat_mag marks it done, so a second run does nothing.
Usage: python3 -I tools/fatten_smg_mag.py   (pure python + numpy; own geometry)"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_parts as g  # noqa: E402
from add_parts import edit_mesh  # noqa: E402

PATH = os.path.join(HERE, '..', 'addons', 'fc_weapons', 'assets', 'models', 'smg.glb')
ACROSS, ALONG = 1.45, 1.3


def main():
    j, b = g.read_glb(PATH)
    ex = j['asset'].setdefault('extras', {})
    if 'aw_fat_mag' in ex:
        print('smg already done')
        return

    def fn(P, I):
        c = (P.min(0) + P.max(0)) / 2
        P = P.copy()
        P[:, 0] = c[0] + (P[:, 0] - c[0]) * ACROSS
        P[:, 2] = c[2] + (P[:, 2] - c[2]) * ALONG
        return P, I

    edit_mesh(j, b, 'magazine', fn)
    ex['aw_fat_mag'] = True
    b = g.compact(j, b)
    g.write_glb(PATH, j, b)
    print('smg magazine fattened', len(b))


if __name__ == '__main__':
    main()
