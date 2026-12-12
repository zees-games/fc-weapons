#!/usr/bin/env python3
"""Calms the soft mid-frequency patches of a baked GLB's albedo (rsi_asset_audit TEXTURE_QUALITY, `tex_blotch`) without a re-bake.
  python3 -I tools/deblotch_glb.py <strength 0..1> [--tone L] <glb>...
For every base-colour image: the 3-12 px band (blur3 - blur12, the audit's `mf`) is scaled by (1 - strength) and the fine detail
(L - blur1) is left alone, so edges, screws and grain stay crisp while the mottling goes. The JPEG is re-encoded (q92) inside the GLB
and written again as the extracted `<glb stem>_<i>.jpg` beside it, which is what Godot renders when the .import extracts images.
Colour is kept: the same per-pixel gain is applied to R, G and B. --tone L (0..1) then scales the whole albedo so its mean
luminance is L: a bake that came out far lighter than its material's base colour (a launcher's parkerized steel baked at 0.33
instead of 0.10 read as pale blue-white chequer under a bright sky, its metal mirroring the sky). Needs numpy and PIL."""
import io
import json
import os
import struct
import sys

import numpy as np
from PIL import Image


def gaussian_filter(a, sigma):
    r = int(sigma * 3)
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2).astype(np.float32)
    k /= k.sum()
    for ax in (0, 1):
        p = np.pad(a, [(r, r) if i == ax else (0, 0) for i in range(2)], mode="wrap")
        a = sum(w * np.take(p, range(i, i + a.shape[ax]), axis=ax) for i, w in enumerate(k))
    return a


def read_glb(path):
    data = open(path, "rb").read()
    jlen, _ = struct.unpack_from("<II", data, 12)
    gltf = json.loads(data[20:20 + jlen])
    off = 20 + jlen
    blen, _ = struct.unpack_from("<II", data, off)
    return gltf, data[off + 8:off + 8 + blen]


def write_glb(path, gltf, binc):
    js = json.dumps(gltf, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    binc += b"\0" * (-len(binc) % 4)
    total = 12 + 8 + len(js) + 8 + len(binc)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        f.write(struct.pack("<II", len(binc), 0x004E4942) + binc)


def calm(img, strength, tone=None):
    rgb = np.asarray(img.convert("RGB"), np.float32)
    lum = rgb @ np.array([0.299, 0.587, 0.114], np.float32)
    band = gaussian_filter(lum, 3.0) - gaussian_filter(lum, 12.0)
    target = lum - strength * band
    gain = (target + 1.0) / (lum + 1.0)
    rgb = rgb * gain[..., None]
    if tone is not None:
        rgb = rgb * (tone * 255.0 / max(float((rgb @ np.array([0.299, 0.587, 0.114], np.float32)).mean()), 1e-3))
    out = np.clip(rgb, 0, 255).astype(np.uint8)
    return Image.fromarray(out, "RGB")


def process(path, strength, tone=None):
    gltf, binc = read_glb(path)
    albedo = sorted({m["pbrMetallicRoughness"]["baseColorTexture"]["index"] for m in gltf["materials"]
                     if "baseColorTexture" in m.get("pbrMetallicRoughness", {})})
    src_of = {t: gltf["textures"][t]["source"] for t in albedo}
    chunks = {}
    for i, im in enumerate(gltf["images"]):
        bv = gltf["bufferViews"][im["bufferView"]]
        chunks[i] = bytearray(binc[bv.get("byteOffset", 0):bv.get("byteOffset", 0) + bv["byteLength"]])
    stem = os.path.splitext(path)[0]
    for i in sorted(set(src_of.values())):
        img = Image.open(io.BytesIO(bytes(chunks[i])))
        buf = io.BytesIO()
        calm(img, strength, tone).save(buf, "JPEG", quality=92)
        chunks[i] = bytearray(buf.getvalue())
        gltf["images"][i]["mimeType"] = "image/jpeg"
        with open("%s_%d.jpg" % (stem, i), "wb") as f:
            f.write(buf.getvalue())
    # Rebuild the binary chunk: every buffer view keeps its order, the image views take their new bytes.
    img_view = {im["bufferView"]: i for i, im in enumerate(gltf["images"])}
    out = bytearray()
    for vi, bv in enumerate(gltf["bufferViews"]):
        out += b"\0" * (-len(out) % 4)
        o = bv.get("byteOffset", 0)
        raw = bytes(chunks[img_view[vi]]) if vi in img_view else binc[o:o + bv["byteLength"]]
        bv["byteOffset"] = len(out)
        bv["byteLength"] = len(raw)
        out += raw
    gltf["buffers"][0]["byteLength"] = len(out)
    write_glb(path, gltf, bytes(out))


if __name__ == "__main__":
    s = float(sys.argv[1])
    args = sys.argv[2:]
    tone = None
    if args[:1] == ["--tone"]:
        tone = float(args[1])
        args = args[2:]
    for p in args:
        process(p, s, tone)
        print("calmed", p)
