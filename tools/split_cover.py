#!/usr/bin/env python3
"""Gives a belt gun's feed cover its own surface: the body triangles whose centre lies in a box get a copy of the gun's
material named `feed_cover`, which view/aw_feed_cover.gd swings open in the reload. Same vertices and textures.

    python3 tools/split_cover.py <gun.glb> x0 y0 z0 x1 y1 z1     (glTF coordinates: +y up, muzzle -z)
"""
import json
import struct
import sys

path, box = sys.argv[1], [float(v) for v in sys.argv[2:8]]
data = open(path, 'rb').read()
jlen = struct.unpack_from('<I', data, 12)[0]
gltf = json.loads(data[20:20 + jlen])
blob = bytearray(data[28 + jlen:28 + jlen + struct.unpack_from('<I', data, 20 + jlen)[0]])
if any(m['name'] == 'feed_cover' for m in gltf['materials']):
    sys.exit('%s already has a feed_cover surface' % path)


def read(i):
    a = gltf['accessors'][i]
    v = gltf['bufferViews'][a['bufferView']]
    n = {'SCALAR': 1, 'VEC3': 3}[a['type']]
    code = {5123: 'H', 5125: 'I', 5126: 'f'}[a['componentType']]
    step = v.get('byteStride') or n * struct.calcsize(code)
    at = v.get('byteOffset', 0) + a.get('byteOffset', 0)
    return [struct.unpack_from('<%d%s' % (n, code), blob, at + k * step) for k in range(a['count'])]


mesh = next(m for m in gltf['meshes'] if m['name'] == 'body')
prim = mesh['primitives'][0]
points = read(prim['attributes']['POSITION'])
index = [t[0] for t in read(prim['indices'])]
parts = [[], []]
for f in range(0, len(index), 3):
    tri = index[f:f + 3]
    mid = [sum(points[i][k] for i in tri) / 3 for k in range(3)]
    parts[all(box[k] <= mid[k] <= box[k + 3] for k in range(3))].extend(tri)
if not parts[0] or not parts[1]:
    sys.exit('the box takes %d of %d triangles' % (len(parts[1]) // 3, len(index) // 3))


def add(indices):
    while len(blob) % 4:
        blob.append(0)
    gltf['bufferViews'].append({'buffer': 0, 'byteOffset': len(blob), 'byteLength': 4 * len(indices), 'target': 34963})
    blob.extend(struct.pack('<%dI' % len(indices), *indices))
    gltf['accessors'].append({'bufferView': len(gltf['bufferViews']) - 1, 'componentType': 5125, 'count': len(indices), 'type': 'SCALAR'})
    return len(gltf['accessors']) - 1


# The old index list stays in the buffer unused; its accessor is pointed at the body's share so none is left over.
old = prim['indices']
body = add(parts[0])
gltf['accessors'][old] = gltf['accessors'].pop(body)
lid = add(parts[1])
gltf['materials'].append(dict(gltf['materials'][prim['material']], name='feed_cover'))
mesh['primitives'].append(dict(prim, indices=lid, material=len(gltf['materials']) - 1))
while len(blob) % 4:
    blob.append(0)
gltf['buffers'][0]['byteLength'] = len(blob)
head = json.dumps(gltf, separators=(',', ':')).encode()
head += b' ' * (-len(head) % 4)
with open(path, 'wb') as out:
    out.write(struct.pack('<III', 0x46546C67, 2, 28 + len(head) + len(blob)))
    out.write(struct.pack('<II', len(head), 0x4E4F534A) + head)
    out.write(struct.pack('<II', len(blob), 0x004E4942) + bytes(blob))
print('%s: feed_cover %d of %d triangles' % (path, len(parts[1]) // 3, len(index) // 3))
