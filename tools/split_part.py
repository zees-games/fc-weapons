#!/usr/bin/env python3
"""Cuts one part of a gun's `body` off into its own node at a plane across the barrel line, so an attachment can hide or
move it. Triangles on the plane are cut through, both holes are closed, and surfaces, UVs and textures stay as they were.

    python3 tools/split_part.py <gun.glb> <name> back <z> [<grip z> <grip y>] [--node body]     everything behind z
    python3 tools/split_part.py <gun.glb> <name> front <z>                                      everything in front of z

glTF coordinates: +y up, muzzle -z, metres. The optional grip box keeps what is in front of <grip z> and below <grip y>
(a pistol grip that reaches behind the cut) on the body. Prints the cut's centre and size for the attachment's socket row.
"""
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from glb_parts import accessor, compact, read_glb, write_glb  # noqa: E402

NEAR = 1e-7


def add_accessor(gltf, blob, values, kind, target):
    while len(blob) % 4:
        blob.append(0)
    if values.ndim > 1 and values.itemsize * values.shape[1] % 4:
        sys.exit('a vertex attribute is not 4-byte aligned')
    raw = values.tobytes()
    gltf['bufferViews'].append({'buffer': 0, 'byteOffset': len(blob), 'byteLength': len(raw), 'target': target})
    blob.extend(raw)
    row = {'bufferView': len(gltf['bufferViews']) - 1, 'componentType': {'f4': 5126, 'u4': 5125, 'u2': 5123, 'u1': 5121}[values.dtype.str[1:]], 'count': len(values), 'type': kind}
    if kind == 'VEC3' and values.dtype == np.float32:
        row['min'], row['max'] = values.min(0).tolist(), values.max(0).tolist()
    gltf['accessors'].append(row)
    return len(gltf['accessors']) - 1


def drop_unused(gltf):
    """Removes the accessors the uncut surfaces leave behind."""
    prims = [p for m in gltf['meshes'] for p in m['primitives']]
    used = sorted({a for p in prims for a in [*p['attributes'].values(), *([p['indices']] if 'indices' in p else [])]})
    place = {a: k for k, a in enumerate(used)}
    gltf['accessors'] = [gltf['accessors'][a] for a in used]
    for p in {id(p): p for p in prims}.values():
        p['attributes'] = {n: place[a] for n, a in p['attributes'].items()}
        if 'indices' in p:
            p['indices'] = place[p['indices']]


def clip(tri, z, front):
    """The share of one triangle (3 x attributes, position first) on one side of the plane, as triangles, and its cut edge."""
    side = (tri[:, 2] - z) * (1.0 if front else -1.0)      # below 0: kept
    out, cut = [], []
    for i in range(3):
        a, b, sa, sb = tri[i], tri[(i + 1) % 3], side[i], side[(i + 1) % 3]
        if sa <= NEAR:
            out.append(a)
        if (sa < -NEAR and sb > NEAR) or (sa > NEAR and sb < -NEAR):
            p = a + (b - a) * (sa / (sa - sb))
            p[2] = z
            out.append(p)
            cut.append(p)
        elif abs(sa) <= NEAR:
            cut.append(a)
    fan = [np.array([out[0], out[k], out[k + 1]]) for k in range(1, len(out) - 1)]
    return fan, cut[:2] if len(cut) >= 2 else None


def loops_of(edges):
    """Chains the cut edges into closed outlines (points snapped to 0.01 mm)."""
    key = lambda p: (round(p[0] * 1e5), round(p[1] * 1e5))
    links, at = {}, {}
    for a, b in edges:
        ka, kb = key(a), key(b)
        if ka == kb:
            continue
        at[ka], at[kb] = a, b
        links.setdefault(ka, set()).add(kb)
        links.setdefault(kb, set()).add(ka)
    out = []
    while links:
        k = next(iter(links))
        chain = [k]
        while links.get(k):
            n = links[k].pop()
            links[n].discard(k)
            k = n
            chain.append(k)
        for c in chain:
            if c in links and not links[c]:
                del links[c]
        if len(chain) > 3:
            out.append([at[c] for c in chain])
    return out


def cap(loop, facing):
    """A fan over one outline, facing +z or -z, coloured like the outline."""
    ring = np.array(loop)
    mid = ring.mean(0)
    out = []
    for a, b in zip(ring[:-1], ring[1:]):
        t = np.array([mid, a, b])
        area = (a[0] - mid[0]) * (b[1] - mid[1]) - (a[1] - mid[1]) * (b[0] - mid[0])
        if abs(area) < 1e-12:
            continue
        if area * facing < 0:
            t = t[[0, 2, 1]]
        t[:, 3:6] = (0.0, 0.0, facing)
        t[:, 6:] = ring[0][6:]
        out.append(t)
    return out


def welded(tris):
    rows = np.concatenate(tris).astype(np.float32)
    return np.unique(rows, axis=0, return_inverse=True)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    node_name = 'body'
    if '--node' in sys.argv:
        node_name = sys.argv[sys.argv.index('--node') + 1]
        args.remove(node_name)
    path, name, way, z = args[0], args[1], args[2], float(args[3])
    box = (float(args[4]), float(args[5])) if len(args) > 5 else None
    front = way == 'front'
    gltf, blob = read_glb(path)
    if any(n.get('name') == name for n in gltf['nodes']):
        sys.exit('%s already has a node %s' % (path, name))
    at = next(i for i, n in enumerate(gltf['nodes']) if n.get('name') == node_name)
    node = gltf['nodes'][at]
    if any(k in node for k in ('matrix', 'translation', 'rotation', 'scale')):
        sys.exit('%s has a moved %s' % (path, node_name))
    new_prims, outline, moved = [], [], 0
    for prim in gltf['meshes'][node['mesh']]['primitives']:
        if 'targets' in prim:
            sys.exit('a surface with blend shapes cannot be cut')
        names = sorted(prim['attributes'], key=lambda n: (['POSITION', 'NORMAL'].index(n) if n in ('POSITION', 'NORMAL') else 2, n))
        if names[:2] != ['POSITION', 'NORMAL']:
            sys.exit('no normals')
        cols = [np.asarray(accessor(gltf, blob, prim['attributes'][n]), dtype=np.float64) for n in names]
        types = [accessor(gltf, blob, prim['attributes'][n]).dtype for n in names]
        flags = [gltf['accessors'][prim['attributes'][n]].get('normalized') for n in names]
        rows = np.concatenate(cols, 1)
        index = np.asarray(accessor(gltf, blob, prim['indices'])).reshape(-1) if 'indices' in prim else np.arange(len(rows))
        tris = rows[index.astype(int)].reshape(-1, 3, rows.shape[1])
        keep, take, edges = [], [], []
        for t in tris:
            mid = t[:, :3].mean(0)
            if box and mid[2] < box[0] and mid[1] < box[1]:
                keep.append(t)
                continue
            lo, hi = t[:, 2].min(), t[:, 2].max()
            if hi <= z + NEAR:
                (take if front else keep).append(t)
            elif lo >= z - NEAR:
                (keep if front else take).append(t)
            else:
                a, cut = clip(t, z, True)
                b, _ = clip(t, z, False)
                (take if front else keep).extend(a)
                (keep if front else take).extend(b)
                if cut:
                    edges.append(cut)
        if not take:
            continue
        for loop in loops_of(edges):
            outline.extend(loop)
            keep.extend(cap(loop, -1.0 if front else 1.0))
            take.extend(cap(loop, 1.0 if front else -1.0))
        moved += len(take)
        for k, share in enumerate((keep, take)):
            if not share:
                sys.exit('nothing is left of a surface')
            points, order = welded(share)
            attributes, c = {}, 0
            for n, col, kind, flag in zip(names, cols, types, flags):
                w = col.shape[1]
                values = points[:, c:c + w] if kind == np.float32 else np.rint(points[:, c:c + w])
                attributes[n] = add_accessor(gltf, blob, np.ascontiguousarray(values).astype(kind), 'VEC%d' % w, 34962)
                if flag:
                    gltf['accessors'][attributes[n]]['normalized'] = True
                c += w
            put = {'attributes': attributes, 'indices': add_accessor(gltf, blob, order.reshape(-1).astype('<u4'), 'SCALAR', 34963)}
            if k == 0:
                prim.update(put)
            else:
                new_prims.append(dict(prim, **put))
    if not new_prims or not outline:
        sys.exit('%s: nothing on that side of the plane, or nothing cut' % path)
    gltf['meshes'].append({'name': name, 'primitives': new_prims})
    gltf['nodes'].append({'name': name, 'mesh': len(gltf['meshes']) - 1})
    owner = next((n for n in gltf['nodes'] if at in n.get('children', [])), None)
    (owner['children'] if owner else gltf['scenes'][gltf.get('scene', 0)]['nodes']).append(len(gltf['nodes']) - 1)
    drop_unused(gltf)
    write_glb(path, gltf, compact(gltf, blob))
    ring = np.array(outline)[:, :2]
    lo, hi = ring.min(0), ring.max(0)
    print('%s: %s %d triangles; cut centre %.4f %.4f %.4f size %.4f %.4f' % (Path(path).stem, name, moved, *((lo + hi) / 2), z, *(hi - lo)))


if __name__ == '__main__':
    main()
