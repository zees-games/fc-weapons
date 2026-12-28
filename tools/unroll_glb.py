#!/usr/bin/env python3
"""Rotate a model's own meshes about an axis along Z, for a source that was posed canted.

    unroll_glb.py MODEL.glb --deg -12.42 --pivot -0.008 0.041 --node body --node bolt [--point X Y Z]...

The pivot (a point of the barrel's axis) ends at x = 0 with its height kept. Sight parts and marks
(tools/add_sights.py) are seated upright already, so they are left out of --node. `--point` prints where
a number written against the old model is now (grip, sockets, anchors); `--dry` changes nothing.
"""
import argparse, json, math, struct

p = argparse.ArgumentParser()
p.add_argument("model")
p.add_argument("--deg", type=float, required=True)
p.add_argument("--pivot", type=float, nargs=2, required=True)
p.add_argument("--node", action="append", default=[])
p.add_argument("--point", type=float, nargs=3, action="append", default=[])
p.add_argument("--dry", action="store_true")
a = p.parse_args()
c, s = math.cos(math.radians(a.deg)), math.sin(math.radians(a.deg))


def turn(x, y, ox, oy, nx):
    return (x - ox) * c - (y - oy) * s + nx, (x - ox) * s + (y - oy) * c + oy


for x, y, z in a.point:
    nx, ny = turn(x, y, a.pivot[0], a.pivot[1], 0.0)
    print(f"({x}, {y}, {z}) -> ({nx:.4f}, {ny:.4f}, {z})")
raw = bytearray(open(a.model, "rb").read())
size = struct.unpack_from("<I", raw, 12)[0]
doc = json.loads(raw[20:20 + size])
base = 20 + size + 8
done = set()
for node in doc["nodes"]:
    if node.get("name") not in a.node or "mesh" not in node:
        continue
    assert not any(k in node for k in ("translation", "rotation", "scale", "matrix")), node["name"]
    for prim in doc["meshes"][node["mesh"]]["primitives"]:
        for kind, index in prim["attributes"].items():
            if kind not in ("POSITION", "NORMAL", "TANGENT") or index in done:
                continue
            done.add(index)
            acc = doc["accessors"][index]
            view = doc["bufferViews"][acc["bufferView"]]
            start = base + view.get("byteOffset", 0) + acc.get("byteOffset", 0)
            stride = view.get("byteStride") or (16 if kind == "TANGENT" else 12)
            where = (a.pivot[0], a.pivot[1], 0.0) if kind == "POSITION" else (0.0, 0.0, 0.0)
            out = []
            for i in range(acc["count"]):
                x, y = struct.unpack_from("<2f", raw, start + i * stride)
                x, y = turn(x, y, *where)
                struct.pack_into("<2f", raw, start + i * stride, x, y)
                out.append((x, y, struct.unpack_from("<f", raw, start + i * stride + 8)[0]))
            if "min" in acc and kind == "POSITION":
                acc["min"] = [min(v[k] for v in out) for k in range(3)]
                acc["max"] = [max(v[k] for v in out) for k in range(3)]
text = json.dumps(doc, separators=(",", ":")).encode()
text += b" " * (-len(text) % 4)
tail = raw[20 + size:]
head = struct.pack("<4sII", b"glTF", 2, 20 + len(text) + len(tail)) + struct.pack("<II", len(text), 0x4E4F534A)
if not a.dry:
    open(a.model, "wb").write(head + text + tail)
    print("turned", len(done), "attributes")
