#!/usr/bin/env python3
"""Repaints the carbine black. The CC-BY source wears a tan desert paint with 50-200 px dark blotches, which in game read as
stone or plaster. The albedo becomes a flat parkerized steel where the metallic map says metal and a flat black polymer elsewhere;
only the fine detail (L - blur4: grooves, screws, seams, scratches) is kept, so the blotches and the tan go. Roughness is flattened
the same way. The normal map is untouched.
  python3 -I tools/carbine_parkerize.py addons/fc_weapons/assets/models/carbine.glb
Run once on the source paint. Rewrites the GLB and the extracted `carbine_<image name>.jpg` files. Needs numpy and PIL."""
import io
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from deblotch_glb import gaussian_filter, read_glb, write_glb  # noqa: E402

STEEL = (84.0, 85.0, 88.0)
POLYMER = (44.0, 45.0, 47.0)
STEEL_ROUGH = 0.44
POLYMER_ROUGH = 0.66
STEEL_METAL = 0.75
DETAIL = 0.45  # share of the source's fine luminance detail that survives on the darker paint


def paint(albedo, mr):
    rgb = np.asarray(albedo.convert("RGB"), np.float32)
    m = np.asarray(mr.convert("RGB").resize(albedo.size, Image.BILINEAR), np.float32)
    lum = rgb @ np.array([0.299, 0.587, 0.114], np.float32)
    fine = np.clip((lum - gaussian_filter(lum, 4.0)) * DETAIL, -22.0, 30.0)
    steel = np.clip((gaussian_filter(m[..., 2], 1.0) - 64.0) / 128.0, 0.0, 1.0)[..., None]
    base = np.array(POLYMER, np.float32) * (1.0 - steel) + np.array(STEEL, np.float32) * steel
    out = base + fine[..., None]
    steel = steel[..., 0]
    rough = 255.0 * (POLYMER_ROUGH * (1.0 - steel) + STEEL_ROUGH * steel) - fine * 0.8
    out_mr = np.stack([m[..., 0], rough, 255.0 * STEEL_METAL * steel], -1)
    return (Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGB"),
            Image.fromarray(np.clip(out_mr, 0, 255).astype(np.uint8), "RGB").resize(mr.size, Image.BILINEAR))


def main(path):
    gltf, binc = read_glb(path)
    views = gltf["bufferViews"]

    def chunk(i):
        bv = views[gltf["images"][i]["bufferView"]]
        return binc[bv.get("byteOffset", 0):bv.get("byteOffset", 0) + bv["byteLength"]]

    pbr = gltf["materials"][0]["pbrMetallicRoughness"]
    a = gltf["textures"][pbr["baseColorTexture"]["index"]]["source"]
    r = gltf["textures"][pbr["metallicRoughnessTexture"]["index"]]["source"]
    new = {}
    for i, img in zip((a, r), paint(Image.open(io.BytesIO(chunk(a))), Image.open(io.BytesIO(chunk(r))))):
        buf = io.BytesIO()
        img.save(buf, "JPEG", quality=92)
        new[gltf["images"][i]["bufferView"]] = buf.getvalue()
        gltf["images"][i]["mimeType"] = "image/jpeg"
        with open("%s_%s.jpg" % (os.path.splitext(path)[0], gltf["images"][i].get("name") or i), "wb") as f:
            f.write(buf.getvalue())
    out = bytearray()
    for vi, bv in enumerate(views):
        out += b"\0" * (-len(out) % 4)
        o = bv.get("byteOffset", 0)
        raw = new.get(vi, binc[o:o + bv["byteLength"]])
        bv["byteOffset"] = len(out)
        bv["byteLength"] = len(raw)
        out += raw
    out += b"\0" * (-len(out) % 4)
    gltf["buffers"][0]["byteLength"] = len(out)
    write_glb(path, gltf, bytes(out))


if __name__ == "__main__":
    main(sys.argv[1])
