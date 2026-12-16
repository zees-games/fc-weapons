"""Revolver: the butt 15 mm shorter (the judge: grip about twice the cylinder's length in the view). Body vertices below y = -0.025 are
squeezed toward it by half. asset.extras.aw_r17_short marks it done. Usage: python3 -I tools/revolver_grip_short.py (numpy)"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_parts as g  # noqa: E402

PATH = os.environ.get("REVOLVER_GLB") or os.path.join(HERE, '..', 'addons', 'fc_weapons', 'assets', 'models', 'revolver.glb')
Y0 = -0.025


def main():
    j, b = g.read_glb(PATH)
    ex = j['asset'].setdefault('extras', {})
    if ex.get('aw_r17_short'):
        print('already done')
        return
    nd = next(n for n in j['nodes'] if n.get('name') == 'body')
    acc = j['accessors'][j['meshes'][nd['mesh']]['primitives'][0]['attributes']['POSITION']]
    view = j['bufferViews'][acc['bufferView']]
    off = view.get('byteOffset', 0) + acc.get('byteOffset', 0)
    stride = view.get('byteStride', 12)
    for i in range(acc['count']):
        p = off + i * stride + 4
        y = np.frombuffer(bytes(b[p:p + 4]), '<f4')[0]
        if y < Y0:
            b[p:p + 4] = np.float32(Y0 + (y - Y0) * 0.5).tobytes()
    acc['min'][1] = Y0 + (acc['min'][1] - Y0) * 0.5
    ex['aw_r17_short'] = True
    g.write_glb(PATH, j, g.compact(j, b))
    print('written', PATH)


main()
