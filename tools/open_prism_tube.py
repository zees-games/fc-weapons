"""Opens the baked 3x prism's tube, so its glass looks down a hollow sight and not at the body's own end caps:
    python3 tools/open_prism_tube.py addons/fc_weapons/assets/attachments/prism_3x.glb
Plain Python. The body was baked as a closed tube: at the hip its rear cap filled the eye ring as a flat lit disc. The two caps'
triangles leave the body's index list (its material is double sided, so the bore shows its inner wall), and the undersides of the
slope and the hump are lifted to the bore's wall. UVs, textures and every other part pass through; an open tube is left alone, so it is safe to run twice."""
import json, struct, sys

AXIS_Y = 0.0395   # the optic's line (tools/make_attachments.gd PARTS)
BORE = 0.0178     # no part but the glass and the reticle comes nearer the line than this (the window is 0.0176)
HUMP_SIDE = 0.0125   # the hump's side walls start here; they stay down on the tube, outside the bore
KINDS = {5121: 'B', 5123: 'H', 5125: 'I'}


def main(path):
    raw = open(path, 'rb').read()
    size = struct.unpack_from('<I', raw, 12)[0]
    doc = json.loads(raw[20:20 + size])
    blob = bytearray(raw[20 + size + 8:])

    def place(index):
        acc = doc['accessors'][index]
        view = doc['bufferViews'][acc['bufferView']]
        assert 'byteStride' not in view
        return acc, view.get('byteOffset', 0) + acc.get('byteOffset', 0)

    def prim(name):
        node = next(n for n in doc['nodes'] if n['name'] == name)
        prims = doc['meshes'][node['mesh']]['primitives']
        assert len(prims) == 1 and not {'translation', 'rotation', 'scale', 'matrix'} & set(node), name
        return prims[0]

    body = prim('body')
    assert doc['materials'][body['material']].get('doubleSided'), 'the bore needs a double sided body'
    acc, at = place(body['attributes']['POSITION'])
    points = [struct.unpack_from('<3f', blob, at + 12 * i) for i in range(acc['count'])]
    acc, at = place(body['indices'])
    kind = KINDS[acc['componentType']]
    order = struct.unpack_from('<%d%s' % (acc['count'], kind), blob, at)
    middle = {i for i, p in enumerate(points) if p[0] ** 2 + (p[1] - AXIS_Y) ** 2 < 1e-8}
    kept = [i for t in range(0, len(order), 3) if not middle & set(order[t:t + 3]) for i in order[t:t + 3]]
    struct.pack_into('<%d%s' % (len(kept), kind), blob, at, *kept)
    acc['count'] = len(kept)
    if 'max' in acc:
        acc['min'], acc['max'] = [min(kept)], [max(kept)]

    lifted = 0
    for name, across in (('prism_slope', 1.0), ('prism_hump', HUMP_SIDE)):
        acc, at = place(prim(name)['attributes']['POSITION'])
        low = 1e9
        for i in range(acc['count']):
            x, y = struct.unpack_from('<2f', blob, at + 12 * i)
            if y < AXIS_Y + BORE - 1e-6 and abs(x) < across:
                struct.pack_into('<f', blob, at + 12 * i + 4, AXIS_Y + BORE)
                lifted += 1
            low = min(low, struct.unpack_from('<f', blob, at + 12 * i + 4)[0])
        acc['min'][1] = low

    print('%s: %d cap triangles out, %d slope and hump points lifted' % (path, (len(order) - len(kept)) // 3, lifted))
    if len(kept) == len(order) and not lifted:
        return
    text = json.dumps(doc, separators=(',', ':')).encode()
    text += b' ' * (-len(text) % 4)
    out = struct.pack('<4sII', b'glTF', 2, 12 + 8 + len(text) + 8 + len(blob))
    out += struct.pack('<I4s', len(text), b'JSON') + text + struct.pack('<I4s', len(blob), b'BIN\0') + bytes(blob)
    open(path, 'wb').write(out)


main(sys.argv[1])
