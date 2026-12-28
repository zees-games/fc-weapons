#!/usr/bin/env python3
"""Puts an untextured part (tools/build_sourced_attachments.py) on a gun as one node, in place of a node of that name.

    python3 tools/join_part.py <gun.glb> <part.glb> <node> <x> <y> <z> <out.glb>

The part\x27s surfaces are joined per material, so it costs one draw for each. The gun\x27s own surfaces and textures stay as they were.
"""
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from glb_parts import accessor, compact, read_glb, write_glb  # noqa: E402
from split_part import add_accessor, drop_unused  # noqa: E402


def drop_node(gltf, name):
    at = next((i for i, n in enumerate(gltf["nodes"]) if n.get("name") == name), None)
    if at is None:
        return
    if any(at in n.get("children", []) for n in gltf["nodes"]) or gltf["nodes"][at].get("children"):
        sys.exit("%s is not a plain top node" % name)
    mesh = gltf["nodes"].pop(at)["mesh"]
    gltf["meshes"].pop(mesh)
    for n in gltf["nodes"]:
        if n.get("mesh", -1) > mesh:
            n["mesh"] -= 1
        if "children" in n:
            n["children"] = [c - (c > at) for c in n["children"]]
    for scene in gltf["scenes"]:
        scene["nodes"] = [c - (c > at) for c in scene["nodes"] if c != at]


def main():
    gun, part, name = sys.argv[1:4]
    offset = np.array([float(v) for v in sys.argv[4:7]], dtype=np.float32)
    gltf, blob = read_glb(gun)
    pg, pb = read_glb(part)
    drop_node(gltf, name)
    prims = []
    for k, material in enumerate(pg["materials"]):
        cols, order, base = [], [], 0
        for node in pg["nodes"]:
            if any(key in node for key in ("matrix", "translation", "rotation", "scale")):
                sys.exit("%s is moved" % node.get("name"))
            for prim in pg["meshes"][node["mesh"]]["primitives"] if "mesh" in node else []:
                if prim["material"] != k:
                    continue
                points = np.asarray(accessor(pg, pb, prim["attributes"]["POSITION"]), dtype=np.float32) + offset
                cols.append((points, np.asarray(accessor(pg, pb, prim["attributes"]["NORMAL"]), dtype=np.float32)))
                order.append(np.asarray(accessor(pg, pb, prim["indices"])).reshape(-1).astype(np.uint32) + base)
                base += len(points)
        if not cols:
            continue
        gltf["materials"].append(dict(material, name="%s_%s" % (name, material["name"])))
        prims.append({"attributes": {"POSITION": add_accessor(gltf, blob, np.concatenate([c[0] for c in cols]), "VEC3", 34962),
                                     "NORMAL": add_accessor(gltf, blob, np.concatenate([c[1] for c in cols]), "VEC3", 34962)},
                      "indices": add_accessor(gltf, blob, np.concatenate(order).astype("<u4"), "SCALAR", 34963), "material": len(gltf["materials"]) - 1})
    gltf["meshes"].append({"name": name, "primitives": prims})
    gltf["nodes"].append({"name": name, "mesh": len(gltf["meshes"]) - 1})
    gltf["scenes"][gltf.get("scene", 0)]["nodes"].append(len(gltf["nodes"]) - 1)
    drop_unused(gltf)
    write_glb(sys.argv[7], gltf, compact(gltf, blob))


main()
