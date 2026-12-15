"""Moves a baked gun's loose parts, or the whole gun, rigidly in place: no rebake, the texture travels with the vertices.
  part:<mesh>:x0,y0,z0:x1,y1,z1:dx,dy,dz  every connected piece of <mesh> (welded at 0.1 mm) lying wholly inside the box moves by d
  shift:dx,dy,dz                          every mesh and every empty (sight marks, muzzle_bore) moves by d: a re-origin, so the
                                          model's origin can be put back at its grip (the pack's rule)
Specs run in order. Frame is glTF (x right, y up, muzzle toward -Z, metres), the scene roots' frame.
Run: python3 -I tools/move_parts.py <model.glb> spec ...   (the quad launcher's grip, 2026-12-14: see its row in build_launchers.py)"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import glb_parts as g  # noqa: E402


def vec(s):
    return np.array([float(v) for v in s.split(',')], dtype=np.float64)


def positions(j, binb, mesh):
    for p in j['meshes'][mesh]['primitives']:
        yield p, p['attributes']['POSITION']


def write_positions(j, binb, idx, pts):
    a = j['accessors'][idx]
    v = j['bufferViews'][a['bufferView']]
    if v.get('byteStride') not in (None, 12):
        sys.exit('interleaved positions are not supported')
    o = v.get('byteOffset', 0) + a.get('byteOffset', 0)
    data = pts.astype(np.float32).tobytes()
    binb[o:o + len(data)] = data
    a['min'] = [float(x) for x in pts.min(0)]
    a['max'] = [float(x) for x in pts.max(0)]


def pieces(P, I):
    """A piece id per vertex: vertices joined by a triangle or sitting on the same point are one piece."""
    _, inv = np.unique(np.round(P * 1e4).astype(np.int64), axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    par = np.arange(inv.max() + 1)

    def root(x):
        while par[x] != x:
            par[x] = par[par[x]]
            x = par[x]
        return x
    for a, b, c in inv[I].reshape(-1, 3):
        for u, w in ((a, b), (a, c)):
            ru, rw = root(u), root(w)
            if ru != rw:
                par[ru] = rw
    return np.array([root(x) for x in inv])


def move_part(j, binb, name, lo, hi, d):
    meshes = [i for i, m in enumerate(j['meshes']) if m.get('name') == name]
    if not meshes:
        sys.exit('no mesh %s' % name)
    moved = 0
    for p, idx in positions(j, binb, meshes[0]):
        P = g.accessor(j, binb, idx).astype(np.float64).copy()
        I = g.accessor(j, binb, p['indices']).reshape(-1)
        ids = pieces(P, I)
        for r in np.unique(ids):
            s = ids == r
            if (P[s] >= lo).all() and (P[s] <= hi).all():
                P[s] += d
                moved += 1
                print('moved piece of %d vertices %s..%s' % (s.sum(), np.round(P[s].min(0) - d, 3), np.round(P[s].max(0) - d, 3)))
        write_positions(j, binb, idx, P)
    if not moved:
        sys.exit('no piece of %s lies inside the box' % name)


def shift(j, binb, d):
    done = set()
    if any(n.get('children') for n in j['nodes']):
        sys.exit('shift needs a flat scene (every node a root)')
    for n in j['nodes']:
        if 'mesh' in n:
            if n['mesh'] in done:
                continue
            done.add(n['mesh'])
            for _p, idx in positions(j, binb, n['mesh']):
                write_positions(j, binb, idx, g.accessor(j, binb, idx).astype(np.float64) + d)
        else:
            n['translation'] = [float(x) for x in np.array(n.get('translation', [0, 0, 0])) + d]


def main():
    path, specs = sys.argv[1], sys.argv[2:]
    j, binb = g.read_glb(path)
    for spec in specs:
        f = spec.split(':')
        if f[0] == 'part':
            move_part(j, binb, f[1], vec(f[2]), vec(f[3]), vec(f[4]))
        elif f[0] == 'shift':
            shift(j, binb, vec(f[1]))
        else:
            sys.exit('unknown spec ' + spec)
    g.write_glb(path, j, binb)


if __name__ == '__main__':
    main()
