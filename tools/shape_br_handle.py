"""Lowers the battle rifle's charging handle knob under the sight line: it stood 7 mm over it, 2 degrees left of the aim.
The sight cut could only take a bite out of it (a stray brown triangle), so the knob is seated lower on its stem instead:
    python3 tools/shape_br_handle.py addons/fc_weapons/assets/models/battle_rifle.glb
Plain Python. The knob is its own shell in the body mesh; it moves down whole and nothing else changes. A knob already low is
left alone, so it is safe to run twice; a model with no knob there is an error."""
import struct, sys

import add_sights

TOP = 0.1095  # the knob's new top, 2.5 mm under the sight line at 0.112
SIDE = -0.015  # the whole knob is left of this
ALONG = (-0.275, -0.245)  # and within this span along the gun
HIGH = 0.095  # its lowest point stands above this


def shells(points, faces):
    """Vertex indices grouped by shared corners (vertices at one position count as one)."""
    parent = {}

    def find(p):
        while parent.setdefault(p, p) != p:
            parent[p] = parent[parent[p]]
            p = parent[p]
        return p
    for face in faces:
        for i in face[1:]:
            parent[find(points[i])] = find(points[face[0]])
    out = {}
    for i, p in enumerate(points):
        out.setdefault(find(p), []).append(i)
    return out.values()


def values(j, blob, index, fmt):
    acc = j['accessors'][index]
    view = j['bufferViews'][acc['bufferView']]
    start = view.get('byteOffset', 0) + acc.get('byteOffset', 0)
    stride = view.get('byteStride', struct.calcsize(fmt))
    return [(start + k * stride, struct.unpack_from(fmt, blob, start + k * stride)) for k in range(acc['count'])]


def knob(j, blob):
    """The byte offsets and positions of the knob's vertices."""
    body = next(n for n in j['nodes'] if n.get('name') == 'body')
    for prim in j['meshes'][body['mesh']]['primitives']:
        verts = values(j, blob, prim['attributes']['POSITION'], '<3f')
        code = {5121: '<B', 5123: '<H', 5125: '<I'}[j['accessors'][prim['indices']]['componentType']]
        flat = [v[0] for _, v in values(j, blob, prim['indices'], code)]
        points = [tuple(round(c, 4) for c in v) for _, v in verts]
        for shell in shells(points, [flat[k:k + 3] for k in range(0, len(flat), 3)]):
            at = [points[i] for i in shell]
            if max(p[0] for p in at) < SIDE and min(p[1] for p in at) > HIGH - 0.02 and max(p[1] for p in at) > HIGH \
                    and all(ALONG[0] < p[2] < ALONG[1] for p in at):
                return [verts[i] for i in shell]
    return []


def main(path):
    j, blob = add_sights.load(path)
    spots = knob(j, blob)
    if not spots:
        raise SystemExit('shape_br_handle: %s has no handle knob there' % path)
    top = max(v[1] for _, v in spots)
    if top <= TOP + 1e-5:
        print('shape_br_handle: already lowered')
        return
    for at, v in spots:
        struct.pack_into('<f', blob, at + 4, v[1] - (top - TOP))
    add_sights.save(path, j, blob)
    print('shape_br_handle: lowered %d vertices by %.4f' % (len(spots), top - TOP))


if __name__ == '__main__':
    main(sys.argv[1])
