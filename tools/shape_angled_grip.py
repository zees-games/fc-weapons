"""Shapes the baked angled grip into a flat wedge along the rail. tools/build_small_parts.py models its ramp, nose and ribs as
boxes turned -28 degrees about X (the PARTS table); run this after the texture bake on the shipped glb:
    python3 tools/shape_angled_grip.py addons/fc_weapons/assets/attachments/angled_grip.glb
Plain Python. Only those four parts' positions and normals change; UVs, textures and every other part pass through. A grip
already shaped is left alone, so it is safe to run twice; a part that is neither is an error."""
import json, math, struct, sys

TURN = math.radians(-28)
# part -> (box centre (y, z), box half sizes (y, z), wedge corners (y, z) for the box's (-y -z), (-y +z), (+y -z), (+y +z))
WEDGE = {
    'ramp': ((-0.034, 0.004), (0.023, 0.040), ((-0.046, -0.042), (-0.019, 0.046), (-0.009, -0.046), (-0.009, 0.046))),
    'nose': ((-0.058, -0.036), (0.011, 0.009), ((-0.055, -0.050), (-0.055, -0.038), (-0.009, -0.050), (-0.009, -0.038))),
    'rib_a': ((-0.026, -0.010), (0.002, 0.004), ((-0.03181, -0.01256), (-0.02982, -0.00457), (-0.01401, -0.01424), (-0.01357, -0.00603))),
    'rib_b': ((-0.037, 0.010), (0.002, 0.004), ((-0.02650, 0.00874), (-0.02451, 0.01672), (-0.01284, 0.00766), (-0.01240, 0.01588))),
}


def unturn(y, z):
    c, s = math.cos(TURN), math.sin(TURN)
    return c * y + s * z, -s * y + c * z


def wedge_point(corners, u, v):
    """Bilinear point of the four corners and its Jacobian over (u, v) in 0..1."""
    a, b, c, d = corners
    point, du, dv = [], [], []
    for i in (0, 1):
        point.append((1 - u) * ((1 - v) * a[i] + v * b[i]) + u * ((1 - v) * c[i] + v * d[i]))
        du.append((1 - v) * (c[i] - a[i]) + v * (d[i] - b[i]))
        dv.append((1 - u) * (b[i] - a[i]) + u * (d[i] - c[i]))
    return point, du, dv


def vec3s(gltf, blob, index):
    acc = gltf['accessors'][index]
    view = gltf['bufferViews'][acc['bufferView']]
    at = view.get('byteOffset', 0) + acc.get('byteOffset', 0)
    stride = view.get('byteStride', 12)
    return [at + k * stride for k in range(acc['count'])]


def shape_part(gltf, blob, prim, name):
    """Returns False when the part is already the wedge."""
    (cy, cz), (hy, hz), corners = WEDGE[name]
    pos_index = prim['attributes']['POSITION']
    positions = vec3s(gltf, blob, pos_index)
    old = [struct.unpack_from('<3f', blob, at) for at in positions]
    local = [unturn(p[1] - cy, p[2] - cz) for p in old]
    reach = [max(abs(q[i]) for q in local) for i in (0, 1)]
    if abs(reach[0] - hy) > 1e-4 or abs(reach[1] - hz) > 1e-4:
        for i in (0, 1):
            want = (min(c[i] for c in corners), max(c[i] for c in corners))
            have = (min(p[i + 1] for p in old), max(p[i + 1] for p in old))
            if max(abs(want[0] - have[0]), abs(want[1] - have[1])) > 1e-3:
                raise SystemExit('shape_angled_grip: %s is neither the turned box nor the wedge' % name)
        return False
    new = []
    normals = vec3s(gltf, blob, prim['attributes']['NORMAL'])
    for at, nat, p, (ly, lz) in zip(positions, normals, old, local):
        point, du, dv = wedge_point(corners, (ly / hy + 1) / 2, (lz / hz + 1) / 2)
        new.append((p[0], point[0], point[1]))
        struct.pack_into('<3f', blob, at, *new[-1])
        # normals go through the inverse transpose of d(new y, z) / d(local y, z)
        j00, j10 = du[0] / (2 * hy), du[1] / (2 * hy)
        j01, j11 = dv[0] / (2 * hz), dv[1] / (2 * hz)
        n = struct.unpack_from('<3f', blob, nat)
        ny, nz = unturn(n[1], n[2])
        det = j00 * j11 - j01 * j10
        out = (n[0], (j11 * ny - j10 * nz) / det, (j00 * nz - j01 * ny) / det)
        length = math.sqrt(sum(x * x for x in out))
        struct.pack_into('<3f', blob, nat, *[x / length for x in out])
    acc = gltf['accessors'][pos_index]
    acc['min'] = [min(p[i] for p in new) for i in range(3)]
    acc['max'] = [max(p[i] for p in new) for i in range(3)]
    return True


def main(path):
    data = open(path, 'rb').read()
    size = struct.unpack_from('<I', data, 12)[0]
    gltf = json.loads(data[20:20 + size])
    blob = bytearray(data[28 + size:])
    parts = {n['name']: n['mesh'] for n in gltf['nodes'] if n.get('name') in WEDGE}
    if len(parts) != len(WEDGE):
        raise SystemExit('shape_angled_grip: %s lacks some of %s' % (path, sorted(WEDGE)))
    shaped = [name for name, mesh in parts.items() if shape_part(gltf, blob, gltf['meshes'][mesh]['primitives'][0], name)]
    if not shaped:
        print('shape_angled_grip: already a wedge')
        return
    text = json.dumps(gltf, separators=(',', ':')).encode()
    text += b' ' * (-len(text) % 4)
    body = struct.pack('<II', len(text), 0x4E4F534A) + text + struct.pack('<II', len(blob), 0x004E4942) + bytes(blob)
    open(path, 'wb').write(struct.pack('<III', 0x46546C67, 2, 12 + len(body)) + body)
    print('shape_angled_grip: shaped %s' % ', '.join(sorted(shaped)))


if __name__ == '__main__':
    main(sys.argv[1])
