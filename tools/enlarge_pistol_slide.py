"""Enlarges the pistol's upper half (slide, barrel, dust cover, hammer) against its handle. The pistol is drawn at 0.75 while its
hands stay at the family's size (HAND_SIZE_FLOOR), so the glove was about twice the slide (FC judge). The handle is unchanged, so
the measured grip and the hands still fit it. Every vertex above the handle's top is scaled by S about (x 0, y Y0, z Z0); a
smoothstep over BAND blends the scale back to 1 so the frame does not tear. The glb's asset.extras.aw_big_slide marks it done, so
a second run does nothing. Afterwards it prints the moved row points (muzzle, sockets); copy them to aw_weapon_art.gd and
aw_attachment_sockets.gd, then run tools/measure_sights.py for the aim.
Usage: python3 -I tools/enlarge_pistol_slide.py   (pure python + numpy; own geometry)"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_parts as g  # noqa: E402

PATH = os.path.join(HERE, '..', 'addons', 'fc_weapons', 'assets', 'models', 'pistol_ph.glb')
S = 1.35
Y0, BAND = 0.026, 0.014
Z0 = 0.02
TAG = 'aw_big_slide'


def warp(P):
    """P (N,3) model space -> P with the upper half scaled by up to S."""
    t = np.clip((P[:, 1] - Y0) / BAND, 0.0, 1.0)
    s = 1.0 + (S - 1.0) * t * t * (3.0 - 2.0 * t)
    Q = P.copy()
    Q[:, 0] = P[:, 0] * s
    Q[:, 1] = Y0 + (P[:, 1] - Y0) * s
    Q[:, 2] = Z0 + (P[:, 2] - Z0) * s
    return Q


def main():
    j, b = g.read_glb(PATH)
    ex = j['asset'].setdefault('extras', {})
    if TAG in ex:
        print('pistol already done')
        return
    for nd in j['nodes']:
        if 'mesh' not in nd:
            continue
        assert not any(k in nd for k in ('translation', 'rotation', 'scale', 'matrix')), nd.get('name')
        for pr in j['meshes'][nd['mesh']]['primitives']:
            P = g.accessor(j, b, pr['attributes']['POSITION']).astype(np.float64)
            arr = warp(P).astype(np.float32)
            while len(b) % 4:
                b.append(0)
            data = arr.tobytes()
            j['bufferViews'].append({'buffer': 0, 'byteOffset': len(b), 'byteLength': len(data), 'target': 34962})
            b += data
            a = j['accessors'][pr['attributes']['POSITION']]
            a.update({'bufferView': len(j['bufferViews']) - 1, 'byteOffset': 0, 'componentType': 5126, 'count': len(arr),
                      'min': arr.min(0).tolist(), 'max': arr.max(0).tolist()})
    ex[TAG] = S
    b = g.compact(j, b)
    g.write_glb(PATH, j, b)
    old = {'muzzle_offset': (-0.0005, 0.0526, -0.151), 'muzzle': (0.0, 0.050, -0.151), 'optic': (0.0, 0.056, -0.048),
           'side': (0.010, 0.050, -0.098)}
    for k, v in old.items():
        print(k, np.round(warp(np.array([v])), 4).tolist()[0])
    print('pistol slide enlarged', S, len(b))


if __name__ == '__main__':
    main()
