#!/usr/bin/env python3
"""Removes the dark sawtooth strip on the incendiary grenade's body: in the baked atlas, the edge padding of neighbouring UV
islands overwrote texels of the body islands (grey diamonds on the red paint, drawn as dark teeth beside the spoon).
Body texels that no other part's triangle covers and that are not the body's paint are refilled, in all three maps, from the
nearest clean body texel.
  python3 -I tools/grenade_depatch.py addons/fc_weapons/assets/models/incendiary_grenade.glb
Run once on the baked GLB; rerun after a rebake. Rewrites the GLB and the extracted jpg files. Needs numpy and PIL.
The smoke and flash grenades look the same before and after this repair, so their teeth are not (only) paint."""
import io
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from deblotch_glb import read_glb, write_glb  # noqa: E402

BODY_MESHES = ("body",)
TYPES = {5126: np.float32, 5123: np.uint16, 5125: np.uint32}


def accessor(gltf, binc, i):
    a = gltf["accessors"][i]
    v = gltf["bufferViews"][a["bufferView"]]
    t = TYPES[a["componentType"]]
    k = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
    off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    step = v.get("byteStride") or k * np.dtype(t).itemsize
    return np.stack([np.frombuffer(binc, t, k, off + r * step) for r in range(a["count"])])


def masks(gltf, binc, size):
    """(texels of the body islands, texels of every other part) as boolean images."""
    body = Image.new("1", size)
    other = Image.new("1", size)
    for mesh in gltf["meshes"]:
        target = ImageDraw.Draw(body if mesh.get("name") in BODY_MESHES else other)
        for prim in mesh["primitives"]:
            uv = accessor(gltf, binc, prim["attributes"]["TEXCOORD_0"]) * size
            for tri in accessor(gltf, binc, prim["indices"]).reshape(-1, 3).astype(int):
                target.polygon([tuple(uv[v]) for v in tri], fill=1)
    return np.array(body), np.array(other)


def clean_texels(albedo, body):
    """Body texels whose colour is the paint: the hue of the body's median colour, not much brighter than it."""
    weights = np.array([0.299, 0.587, 0.114], np.float32)
    paint = np.median(albedo[body], axis=0)
    hue = albedo - albedo.mean(-1, keepdims=True)
    want = paint - paint.mean()
    chroma = albedo.max(-1) - albedo.min(-1)
    return body & (hue @ want > 0.45 * (want @ want)) & (chroma > 12.0) & (albedo @ weights < 1.35 * (paint @ weights))


def main(path):
    gltf, binc = read_glb(path)
    views = gltf["bufferViews"]
    images = []
    for img in gltf["images"]:
        bv = views[img["bufferView"]]
        raw = binc[bv.get("byteOffset", 0):bv.get("byteOffset", 0) + bv["byteLength"]]
        images.append(np.asarray(Image.open(io.BytesIO(raw)).convert("RGB"), np.float32).copy())
    base = gltf["textures"][gltf["materials"][0]["pbrMetallicRoughness"]["baseColorTexture"]["index"]]["source"]
    size = (images[base].shape[1], images[base].shape[0])
    body, other = masks(gltf, binc, size)
    clean = clean_texels(images[base], body)
    bad = body & ~clean & ~other
    # Grow by two texels so the soft rim of a tooth goes too.
    for _ in range(2):
        grown = bad | np.roll(bad, 1, 0) | np.roll(bad, -1, 0) | np.roll(bad, 1, 1) | np.roll(bad, -1, 1)
        bad = grown & body & ~other
    # Nearest clean texel: the good area grows one ring at a time into the bad one, so it works for upright and lying islands.
    todo = bad.copy()
    known = good = clean & ~bad
    while todo.any():
        step = np.zeros_like(todo)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            take = todo & ~step & np.roll(known, (dy, dx), (0, 1))
            ys, xs = np.nonzero(take)
            for a in images:
                a[ys, xs] = a[ys - dy, xs - dx]
            step |= take
        if not step.any():
            break
        todo &= ~step
        known = known | step
    print("%s: %d of %d body texels repainted" % (os.path.basename(path), bad.sum(), body.sum()))
    new = {}
    for i, a in enumerate(images):
        buf = io.BytesIO()
        Image.fromarray(a.astype(np.uint8), "RGB").save(buf, "JPEG", quality=92)
        new[gltf["images"][i]["bufferView"]] = buf.getvalue()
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
    for glb in sys.argv[1:]:
        main(glb)
