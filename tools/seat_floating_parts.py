"""Seats pieces of a baked weapon GLB that hang in the air: a bipod foot under its legs, a catch below a receiver, a rail under a pump.
Only vertex positions move (no vertex added, no UV, normal or index touched), so textures and material maps stay as they are.
No Blender needed. Run after the model's build script: python3 -I tools/seat_floating_parts.py [name...]
Idempotent: a row only picks up pieces that lie wholly inside its box, and each box is tight on the side its piece moves to, so a seated
piece has left it and a second run moves nothing."""
import json, os, struct, sys

MODELS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "addons", "fc_weapons", "assets", "models")

# name: [(box min, box max, move in metres, only vertices above this y or None)], in the model's space. A box takes every connected piece inside it.
# With a y limit the piece is stretched, not moved: the quad launcher's foregrip reaches up to the tubes and the hand's place on it stays.
ROWS = {
    "javelin": [((-0.188, -0.0840, -0.031), (0.030, 0.0833, 0.028), (0.0, 0.0058, 0.0), None),  # the two hand grips
                ((-0.188, 0.0660, -0.031), (0.030, 0.0915, 0.028), (0.0, 0.0058, 0.0), None)],  # and the bar that carries them
    "ksg": [((-0.0132, -0.0212, 0.0592), (0.0132, -0.0142, 0.0728), (0.0, 0.0070, 0.0046), None)],
    "m107a1": [((-0.0281, 0.0938, -0.2020), (-0.0232, 0.1070, -0.1869), (0.0072, -0.0058, 0.0), None),
               ((-0.0281, 0.0938, -0.1213), (-0.0232, 0.1070, -0.1062), (0.0072, -0.0058, 0.0), None)],
    "m249": [((-0.0719, -0.0878, -0.1958), (0.0867, -0.0230, -0.1935), (0.0, 0.0, 0.0033), None),
             ((-0.0719, -0.0878, -0.1304), (0.0867, -0.0230, -0.1281), (0.0, 0.0, -0.0033), None)],
    "m26_mass": [((-0.0108, -0.0011, -0.2352), (0.0108, 0.0077, -0.1598), (0.0, 0.0053, 0.0), None)],
    "pkp": [((-0.0165, 0.0010, -0.7659), (0.0163, 0.0125, -0.7569), (0.0, 0.0080, 0.0043), None)],
    "quad_rocket_launcher": [((-0.0188, -0.0350, -0.2159), (0.0188, 0.0752, -0.1598), (0.0, 0.0348, 0.0), 0.055)],
    "stinger": [((-0.0481, 0.1579, 0.0638), (-0.0239, 0.1821, 0.0852), (0.0, 0.0, -0.0048), None)],
    "vector45": [((-0.0214, -0.0155, -0.2638), (-0.0186, -0.0027, -0.2510), (0.0023, 0.0038, 0.0), None),
                 ((0.0163, -0.0155, -0.2638), (0.0191, -0.0027, -0.2510), (-0.0023, 0.0038, 0.0), None)],
}


def seat(path, rows):
    data = bytearray(open(path, "rb").read())
    jlen = struct.unpack_from("<I", data, 12)[0]
    g = json.loads(data[20:20 + jlen])
    binary = 28 + jlen
    moved = 0
    for node in g["nodes"]:
        if "mesh" not in node:
            continue
        assert not any(k in node for k in ("matrix", "rotation", "scale")), "%s: node %s is turned or scaled" % (path, node.get("name"))
        shift = node.get("translation", (0.0, 0.0, 0.0))
        for prim in g["meshes"][node["mesh"]]["primitives"]:
            acc = g["accessors"][prim["attributes"]["POSITION"]]
            view = g["bufferViews"][acc["bufferView"]]
            stride = view.get("byteStride", 12)
            start = binary + view.get("byteOffset", 0) + acc.get("byteOffset", 0)
            pos = [struct.unpack_from("<3f", data, start + i * stride) for i in range(acc["count"])]
            if "indices" in prim:
                ix = g["accessors"][prim["indices"]]
                iv = g["bufferViews"][ix["bufferView"]]
                code = {5121: "B", 5123: "H", 5125: "I"}[ix["componentType"]]
                idx = struct.unpack_from("<%d%s" % (ix["count"], code), data, binary + iv.get("byteOffset", 0) + ix.get("byteOffset", 0))
            else:
                idx = range(acc["count"])
            # Connected pieces: vertices at one place are one (flat shading splits them).
            parent = {}

            def find(a):
                while parent.setdefault(a, a) != a:
                    parent[a] = parent[parent[a]]
                    a = parent[a]
                return a

            key = [tuple(round(c / 2e-4) for c in p) for p in pos]
            for t in range(0, len(idx), 3):
                a = find(key[idx[t]])
                for other in (idx[t + 1], idx[t + 2]):
                    parent[find(key[other])] = a
            pieces = {}
            for i in set(idx):
                pieces.setdefault(find(key[i]), []).append(i)
            changed = False
            for verts in pieces.values():
                world = [[pos[i][k] + shift[k] for k in range(3)] for i in verts]
                for lo, hi, move, above in rows:
                    if all(lo[k] <= min(p[k] for p in world) and max(p[k] for p in world) <= hi[k] for k in range(3)):
                        for i, p in zip(verts, world):
                            if above is None or p[1] > above:
                                struct.pack_into("<3f", data, start + i * stride, *(pos[i][k] + move[k] for k in range(3)))
                                changed = True
                                moved += 1
                        break
            if changed:
                new = [struct.unpack_from("<3f", data, start + i * stride) for i in range(acc["count"])]
                acc["min"] = [min(p[k] for p in new) for k in range(3)]
                acc["max"] = [max(p[k] for p in new) for k in range(3)]
    if not moved:
        return 0
    js = json.dumps(g, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    rest = bytes(data[20 + jlen:])
    out = b"glTF" + struct.pack("<II", 2, 20 + len(js) + len(rest)) + struct.pack("<I", len(js)) + b"JSON" + js + rest
    open(path, "wb").write(out)
    return moved


def main():
    for name in sys.argv[1:] or sorted(ROWS):
        print(name, "moved", seat(os.path.join(MODELS, name + ".glb"), ROWS[name]), "vertices")


main()
