#!/usr/bin/env python3
"""Bakes the submachine gun (assets/models/smg.glb) from its CC BY source scene (CREDITS.md, licence.json).

    python3 -I tools/build_smg.py <source dir holding scene.gltf> <out.glb> [--px 2048] [--maps <dir>]

The source is one skinned mesh per texture sheet with every vertex on one bone; the bones name the moving parts, so they
become plain nodes: body, bolt and magazine. Its five sheets become two materials: the receiver and barrel keep a whole
sheet, and the stock, grip, handguard and magazine share a 2x2 atlas. Islands are only moved and halved, never turned, so
the normal maps stay valid and no two islands overlap (a painted skin lands on one place only).
--maps also writes the full-size maps, the source of the very high and ultra tiers (tools/source_detail_tiers.py).
Afterwards: tools/add_sights.py, tools/texture_tiers.py. Needs numpy and PIL."""
import argparse
import io
import json
import struct
from pathlib import Path

import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None
SHEET = 4096
SCALE = 0.852  # to the real 0.68 m
OFFSET = np.array((0.0, 0.0125, -0.0405), np.float32)  # the grip at the origin, as the hands and views expect
KINDS = ("baseColor", "metallicRoughness", "normal")
# Source sheet: the baked material, its place in that material's sheet (u, v, size).
SHEETS = {
    "MP5_Part_2": ("smg_receiver", (0.0, 0.0, 1.0)),
    "MP5_Part_1": ("smg_furniture", (0.0, 0.0, 0.5)),
    "MP5_Part_3": ("smg_furniture", (0.5, 0.0, 0.5)),
    "MP5_Part_4": ("smg_furniture", (0.0, 0.5, 0.5)),
    "MP5_Mag": ("smg_furniture", (0.5, 0.5, 0.5)),
}
# The source is near black (polymer sRGB 35), which reads as a silhouette on a dark map. Gain on linear light, with the
# highlights held, so the markings and the wear keep their contrast.
GAIN = {"MP5_Part_2": 1.45, "MP5_Part_1": 2.7, "MP5_Part_3": 2.7, "MP5_Part_4": 2.7, "MP5_Mag": 2.5}
# The source's rear drum has a 4 mm hole, unreadable at the game's eye distance: add_sights.py seats a ghost ring there.
BONES = {"Rear Aim Sight_06": "", "Bolt_02": "bolt", "MP5 Mag_03": "magazine", "MP5 Mag Spring_04": "magazine"}
NODES = ("body", "bolt", "magazine")
TYPES = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def accessor(doc, blob, index):
    a = doc["accessors"][index]
    view = doc["bufferViews"][a["bufferView"]]
    kind = np.dtype(TYPES[a["componentType"]])
    n = WIDTH[a["type"]]
    at = view.get("byteOffset", 0) + a.get("byteOffset", 0)
    return np.ndarray((a["count"], n), kind, blob, at, (view.get("byteStride", kind.itemsize * n), kind.itemsize)).copy()


def lift(image, gain):
    c = np.asarray(image, np.float32) / 255
    linear = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    linear = 1 - (1 - linear) ** gain
    c = np.where(linear <= 0.0031308, linear * 12.92, 1.055 * linear ** (1 / 2.4) - 0.055)
    return Image.fromarray((c * 255 + 0.5).astype(np.uint8))


def bake_maps(textures):
    maps = {}
    for kind in KINDS:
        for sheet, (material, (u, v, size)) in SHEETS.items():
            image = Image.open(textures / f"{sheet}_{kind}.png").convert("RGB")
            if kind == "baseColor":
                image = lift(image, GAIN[sheet])
            side = round(SHEET * size)
            if image.size != (side, side):
                image = image.resize((side, side), Image.LANCZOS)
            out = maps.setdefault((material, kind), Image.new("RGB", (SHEET, SHEET)))
            out.paste(image, (round(u * SHEET), round(v * SHEET)))
    return maps


def parts(doc, blob):
    """{node: {material: [(positions, normals, tangents, uvs, triangles)]}}"""
    out = {n: {} for n in NODES}
    for node in doc["nodes"]:
        if "skin" not in node or "mesh" not in node:
            continue
        joints = [doc["nodes"][j]["name"] for j in doc["skins"][node["skin"]]["joints"]]
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            at = prim["attributes"]
            pos, nor, tan, uv, bone, weight = (accessor(doc, blob, at[k]) for k in (
                "POSITION", "NORMAL", "TANGENT", "TEXCOORD_0", "JOINTS_0", "WEIGHTS_0"))
            tris = accessor(doc, blob, prim["indices"]).reshape(-1, 3)
            assert weight.max(1).min() > 0.99, "a vertex on two bones cannot be split"
            assert uv.min() >= -1e-4 and uv.max() <= 1.0001, "a sheet that tiles cannot go in the atlas"
            owner = np.array([BONES.get(j, "body") for j in joints])[bone[np.arange(len(bone)), weight.argmax(1)]]
            material, (u, v, size) = SHEETS[doc["materials"][prim["material"]]["name"]]
            pos = pos * np.float32(SCALE) + OFFSET
            uv = uv * np.float32(size) + np.array((u, v), np.float32)
            for name in NODES:
                mine = tris[(owner[tris] == name).all(1)]
                if len(mine):
                    used, index = np.unique(mine, return_inverse=True)
                    out[name].setdefault(material, []).append(
                        (pos[used], nor[used], tan[used], uv[used], index.reshape(-1, 3)))
    return out


def write(path, nodes, maps, px):
    blob = bytearray()
    doc = {"asset": {"version": "2.0", "generator": "build_smg.py"}, "scene": 0, "scenes": [{"nodes": []}], "nodes": [],
           "meshes": [], "materials": [], "textures": [], "images": [], "samplers": [{"magFilter": 9729, "minFilter": 9987}],
           "accessors": [], "bufferViews": [], "buffers": [{}]}

    def view(data, **extra):
        blob.extend(b"\0" * (-len(blob) % 4))
        doc["bufferViews"].append(dict(buffer=0, byteOffset=len(blob), byteLength=len(data), **extra))
        blob.extend(data)
        return len(doc["bufferViews"]) - 1

    def add(array, kind, component, target, **extra):
        doc["accessors"].append(dict(bufferView=view(array.tobytes(), target=target), componentType=component,
                                     count=len(array), type=kind, **extra))
        return len(doc["accessors"]) - 1

    materials = {}
    for material in dict.fromkeys(m for m, _ in SHEETS.values()):
        slot = {}
        for kind in KINDS:
            image = maps[material, kind]
            if px < SHEET:
                image = image.resize((px, px), Image.LANCZOS)
            data = io.BytesIO()
            image.save(data, format="JPEG", quality=93, subsampling=0)
            doc["images"].append({"name": f"{material[4:]}_{kind}", "mimeType": "image/jpeg", "bufferView": view(data.getvalue())})
            doc["textures"].append({"sampler": 0, "source": len(doc["images"]) - 1})
            slot[kind] = {"index": len(doc["textures"]) - 1}
        materials[material] = len(doc["materials"])
        doc["materials"].append({"name": material, "normalTexture": slot["normal"], "occlusionTexture": slot["metallicRoughness"],
                                 "pbrMetallicRoughness": {"baseColorTexture": slot["baseColor"],
                                                          "metallicRoughnessTexture": slot["metallicRoughness"]}})
    for name, surfaces in nodes.items():
        prims = []
        for material, chunks in surfaces.items():
            pos, nor, tan, uv = (np.concatenate([c[i] for c in chunks]).astype("<f4") for i in range(4))
            starts = np.cumsum([0] + [len(c[0]) for c in chunks[:-1]])
            tris = np.concatenate([c[4] + s for c, s in zip(chunks, starts)]).astype("<u4").reshape(-1, 1)
            prims.append({"material": materials[material], "indices": add(tris, "SCALAR", 5125, 34963), "attributes": {
                "POSITION": add(pos, "VEC3", 5126, 34962, min=pos.min(0).tolist(), max=pos.max(0).tolist()),
                "NORMAL": add(nor, "VEC3", 5126, 34962), "TANGENT": add(tan, "VEC4", 5126, 34962),
                "TEXCOORD_0": add(uv, "VEC2", 5126, 34962)}})
            print(f"{name} {material}: {len(tris) // 3} triangles, {pos.min(0).round(4)} to {pos.max(0).round(4)}")
        doc["meshes"].append({"name": name, "primitives": prims})
        doc["nodes"].append({"name": name, "mesh": len(doc["meshes"]) - 1})
        doc["scenes"][0]["nodes"].append(len(doc["nodes"]) - 1)
    blob.extend(b"\0" * (-len(blob) % 4))
    doc["buffers"][0]["byteLength"] = len(blob)
    head = json.dumps(doc, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(blob)) + struct.pack("<I4s", len(head), b"JSON")
                     + head + struct.pack("<I4s", len(blob), b"BIN\0") + bytes(blob))


def main():
    options = argparse.ArgumentParser()
    options.add_argument("source", type=Path)
    options.add_argument("out", type=Path)
    options.add_argument("--px", type=int, default=2048)
    options.add_argument("--maps", type=Path)
    args = options.parse_args()
    doc = json.loads((args.source / "scene.gltf").read_text())
    maps = bake_maps(args.source / "textures")
    write(args.out, parts(doc, (args.source / "scene.bin").read_bytes()), maps, args.px)
    if args.maps:
        args.maps.mkdir(parents=True, exist_ok=True)
        for (material, kind), image in maps.items():
            image.save(args.maps / f"{material}_{kind}.png")


if __name__ == "__main__":
    main()
