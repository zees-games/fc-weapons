"""Revolver: the grip raked down and shortened toward the wrist (the judge: the grip reads as a long slab running from the cylinder to
the wrist, longer than the barrel on screen). The grip behind the frame (z > 0) rose only about 31 degrees off the bore; its body
vertices are sheared down by RAKE per metre behind the frame and pulled forward by SQUEEZE, so the butt stays within the selftest's
drop cap and the grip foreshortens into the hand. Normals follow the inverse transpose. asset.extras.aw_r19_rake marks it done.
The art row's grip_socket and support_grip move by the same map. Usage: python3 -I tools/revolver_grip_rake.py (numpy)"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_parts as g  # noqa: E402

PATH = os.environ.get("REVOLVER_GLB") or os.path.join(HERE, '..', 'addons', 'fc_weapons', 'assets', 'models', 'revolver.glb')
RAKE = 0.3
SQUEEZE = 0.7


def rake(y, z):
    """The map for one point (y, z); points at or in front of z = 0 stay."""
    if z <= 0.0:
        return y, z
    return y - RAKE * z, z * SQUEEZE


def _rows(j, b, index):
    acc = j['accessors'][index]
    view = j['bufferViews'][acc['bufferView']]
    off = view.get('byteOffset', 0) + acc.get('byteOffset', 0)
    return acc, off, view.get('byteStride', 12)


def main():
    j, b = g.read_glb(PATH)
    ex = j['asset'].setdefault('extras', {})
    if ex.get('aw_r19_rake'):
        print('already done')
        return
    nd = next(n for n in j['nodes'] if n.get('name') == 'body')
    attrs = j['meshes'][nd['mesh']]['primitives'][0]['attributes']
    pacc, poff, pst = _rows(j, b, attrs['POSITION'])
    nacc, noff, nst = _rows(j, b, attrs['NORMAL'])
    # Shear (z, y) -> (S z, y - R z): the normal's inverse transpose is (nz / S + R ny / S, ny), renormalised.
    lo = [float('inf')] * 3
    hi = [float('-inf')] * 3
    for i in range(pacc['count']):
        p = poff + i * pst
        x, y, z = np.frombuffer(bytes(b[p:p + 12]), '<f4')
        if z > 0.0:
            y2, z2 = rake(float(y), float(z))
            b[p + 4:p + 12] = np.array([y2, z2], '<f4').tobytes()
            q = noff + i * nst
            n = np.frombuffer(bytes(b[q:q + 12]), '<f4').astype(np.float64)
            n2 = np.array([n[0], n[1], (n[2] + RAKE * n[1]) / SQUEEZE])
            n2 /= max(np.linalg.norm(n2), 1e-9)
            b[q:q + 12] = n2.astype('<f4').tobytes()
            y, z = y2, z2
        for k, v in enumerate((x, y, z)):
            lo[k] = min(lo[k], float(v))
            hi[k] = max(hi[k], float(v))
    pacc['min'] = lo
    pacc['max'] = hi
    ex['aw_r19_rake'] = True
    g.write_glb(PATH, j, g.compact(j, b))
    print('written', PATH, 'body', lo, hi)


if __name__ == '__main__':
    main()
