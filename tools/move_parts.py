"""Moves a baked gun's loose parts, or the whole gun, rigidly in place: no rebake, the texture travels with the vertices.
  part:<mesh>:x0,y0,z0:x1,y1,z1:dx,dy,dz  every connected piece of <mesh> (welded at 0.1 mm) lying wholly inside the box moves by d
  scale:<mesh>:x0,y0,z0:x1,y1,z1:cx,cy,cz:sx,sy,sz  the same pieces scaled about c (the texture stretches with them)
  bore:<mesh>:x0,y0,z0:x1,y1,z1:cx,cy:r             the same pieces' vertices nearer than r to the axis along z through c pushed out to r
  drop:<mesh>:x0,y0,z0:x1,y1,z1[:x0,y0,z0:x1,y1,z1]  the same pieces taken off the gun (a modelled optic nobody fitted);
                                          pieces inside the second box stay
  give:<mesh>:x0,y0,z0:x1,y1,z1:<to>      the same pieces moved into the mesh <to>, where they hide and move with it (both nodes
                                          must sit at the same place, and <to> must draw a surface of the same material)
  material:<mesh>:<name>                  <mesh>'s surfaces drawn by a copy of their material under a name of its own, so the art
                                          row can tint it apart from the rest of the gun
  shift:dx,dy,dz                          every mesh and every empty (sight marks, muzzle_bore) moves by d: a re-origin, so the
                                          model's origin can be put back at its grip (the pack's rule)
Specs run in order. Frame is glTF (x right, y up, muzzle toward -Z, metres), the scene roots' frame.
Run: python3 -I tools/move_parts.py <model.glb> spec ...   (the quad launcher's grip, 2026-12-14: see its row in build_launchers.py;
     revolver.glb material:cylinder:revolver_cylinder and bullpup.glb's drop specs in seat_loose_parts.sh, 2026-12-23)"""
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
    change_part(j, binb, name, lo, hi, lambda p: p + d)


def scale_part(j, binb, name, lo, hi, c, k):
    change_part(j, binb, name, lo, hi, lambda p: c + (p - c) * k)


def bore_part(j, binb, name, lo, hi, c, r):
    def out(p):
        q = p.copy()
        off = p[:, :2] - c
        dist = np.hypot(off[:, 0], off[:, 1])
        near = (dist < r) & (dist > 1e-6)
        q[near, :2] = c + off[near] * (r / dist[near])[:, None]
        return q
    change_part(j, binb, name, lo, hi, out)


def change_part(j, binb, name, lo, hi, change):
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
                print('moved piece of %d vertices %s..%s' % (s.sum(), np.round(P[s].min(0), 3), np.round(P[s].max(0), 3)))
                P[s] = change(P[s])
                moved += 1
        write_positions(j, binb, idx, P)
    if not moved:
        sys.exit('no piece of %s lies inside the box' % name)


def drop_part(j, binb, name, lo, hi, keep_lo=None, keep_hi=None):
    meshes = [m for m in j['meshes'] if m.get('name') == name]
    if not meshes:
        sys.exit('no mesh %s' % name)
    dropped, left = 0, []
    for p in meshes[0]['primitives']:
        P = g.accessor(j, binb, p['attributes']['POSITION']).astype(np.float64)
        a = j['accessors'][p['indices']]
        I = g.accessor(j, binb, p['indices']).reshape(-1).copy()
        ids = pieces(P, I)
        gone = np.zeros(len(P), dtype=bool)
        for r in np.unique(ids[I]):
            s = ids == r
            kept = keep_lo is not None and (P[s] >= keep_lo).all() and (P[s] <= keep_hi).all()
            if (P[s] >= lo).all() and (P[s] <= hi).all() and not kept:
                print('dropped piece of %d vertices %s..%s' % (s.sum(), np.round(P[s].min(0), 3), np.round(P[s].max(0), 3)))
                gone |= s
                dropped += 1
        T = I.reshape(-1, 3)
        T = T[~gone[T[:, 0]]]
        if not len(T):
            continue
        left.append(p)
        if not gone.any():
            continue
        # The vertices go too, or they would still count in the model's bounds.
        keep = np.unique(T)
        to = np.zeros(len(P), dtype=np.int64)
        to[keep] = np.arange(len(keep))
        for idx in p['attributes'].values():
            rows = np.ascontiguousarray(g.accessor(j, binb, idx)[keep])
            append_view(j, binb, idx, rows)
            if idx == p['attributes']['POSITION']:
                j['accessors'][idx]['min'] = [float(x) for x in rows.min(0)]
                j['accessors'][idx]['max'] = [float(x) for x in rows.max(0)]
        append_view(j, binb, p['indices'], to[T].reshape(-1).astype(I.dtype))
    if not dropped:
        sys.exit('no piece of %s lies inside the box' % name)
    if not left:
        sys.exit('the box holds all of %s' % name)
    meshes[0]['primitives'] = left


def give_part(j, binb, name, lo, hi, to):
    def node(which):
        n = next((n for n in j['nodes'] if 'mesh' in n and j['meshes'][n['mesh']].get('name') == which), None)
        return n if n is not None else sys.exit('no mesh %s' % which)
    a, b = node(name), node(to)
    if any(a.get(k) != b.get(k) for k in ('translation', 'rotation', 'scale', 'matrix')):
        sys.exit('%s and %s do not sit at the same place' % (name, to))
    for p in j['meshes'][a['mesh']]['primitives']:
        P = g.accessor(j, binb, p['attributes']['POSITION']).astype(np.float64)
        T = g.accessor(j, binb, p['indices']).reshape(-1, 3)
        ids = pieces(P, T.reshape(-1))
        inside = [r for r in np.unique(ids[T]) if (P[ids == r] >= lo).all() and (P[ids == r] <= hi).all()]
        T = T[np.isin(ids[T[:, 0]], inside)]
        if not len(T):
            continue
        q = next((q for q in j['meshes'][b['mesh']]['primitives'] if q.get('material') == p.get('material')), None)
        if q is None or set(q['attributes']) != set(p['attributes']):
            sys.exit('%s has no surface like the pieces of %s' % (to, name))
        keep, at = np.unique(T, return_inverse=True)
        old = g.accessor(j, binb, q['attributes']['POSITION'])
        I = g.accessor(j, binb, q['indices']).reshape(-1)
        joined = np.concatenate([I.astype(np.uint32), (at.reshape(-1) + len(old)).astype(np.uint32)])
        for key, idx in q['attributes'].items():
            rows = np.concatenate([g.accessor(j, binb, idx), g.accessor(j, binb, p['attributes'][key])[keep]])
            append_view(j, binb, idx, np.ascontiguousarray(rows))
            if key == 'POSITION':
                j['accessors'][idx].update(min=[float(x) for x in rows.min(0)], max=[float(x) for x in rows.max(0)])
        append_view(j, binb, q['indices'], joined)
        j['accessors'][q['indices']]['componentType'] = 5125
    drop_part(j, binb, name, lo, hi)


def append_view(j, binb, idx, rows):
    while len(binb) % 4:
        binb.append(0)
    a = j['accessors'][idx]
    data = rows.tobytes()
    view = {'buffer': 0, 'byteOffset': len(binb), 'byteLength': len(data)}
    if 'target' in j['bufferViews'][a['bufferView']]:
        view['target'] = j['bufferViews'][a['bufferView']]['target']
    j['bufferViews'].append(view)
    binb += data
    a.update(bufferView=len(j['bufferViews']) - 1, byteOffset=0, count=len(rows))


def own_material(j, name, new):
    mesh = next((m for m in j['meshes'] if m.get('name') == name), None)
    if mesh is None:
        sys.exit('no mesh %s' % name)
    if any(m.get('name') == new for m in j['materials']):
        sys.exit('material %s is already there' % new)
    used = {p['material'] for p in mesh['primitives']}
    if len(used) != 1:
        sys.exit('%s draws with %d materials, not one' % (name, len(used)))
    j['materials'].append(dict(j['materials'][used.pop()], name=new))
    for p in mesh['primitives']:
        p['material'] = len(j['materials']) - 1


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
        elif f[0] == 'scale':
            scale_part(j, binb, f[1], vec(f[2]), vec(f[3]), vec(f[4]), vec(f[5]))
        elif f[0] == 'bore':
            bore_part(j, binb, f[1], vec(f[2]), vec(f[3]), vec(f[4]), float(f[5]))
        elif f[0] == 'drop':
            drop_part(j, binb, f[1], *[vec(v) for v in f[2:]])
            binb = g.compact(j, binb)
        elif f[0] == 'give':
            give_part(j, binb, f[1], vec(f[2]), vec(f[3]), f[4])
            binb = g.compact(j, binb)
        elif f[0] == 'material':
            own_material(j, f[1], f[2])
        elif f[0] == 'shift':
            shift(j, binb, vec(f[1]))
        else:
            sys.exit('unknown spec ' + spec)
    g.write_glb(path, j, binb)


if __name__ == '__main__':
    main()
