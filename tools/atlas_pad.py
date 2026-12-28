#!/usr/bin/env python3
"""Fill the unused texels of baked base colour atlases with the nearest island colour.

A baked atlas leaves black between its UV islands. That black bleeds into the mips and
drags the drawn tone of a gun down. This paints it over, in the .glb's embedded image
and in the extracted Medium, High and Low copies, so a reimport keeps it. Used texels
(rasterised from the .glb's own UVs) are not touched. Run after build_modern_*.py:

    python3 tools/atlas_pad.py [gun ...]     # no names: every .glb that needs it
"""
import io
import json
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ADDON = Path(__file__).resolve().parent.parent / "addons/fc_weapons"
MODELS = ADDON / "assets/models"
COPIES = [MODELS, Path(__file__).resolve().parent.parent / "originals/fc_weapons/models",
          ADDON / "tiers/low/models"]
# Procedurally baked albedo (build_modern_heavy.py `bake`) never goes this dark, so there a near-black texel was never
# baked, even inside an island: triangles smaller than a texel miss the bake.
BAKED = {"negev_ng7", "m107a1"}
UNBAKED = 10


def baked_only(img, mask):
    return mask & (np.asarray(img.convert("RGB")).max(2) > UNBAKED)


def read_glb(path):
    data = path.read_bytes()
    jlen = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + jlen])
    blen = struct.unpack_from("<I", data, 20 + jlen)[0]
    return doc, data[28 + jlen:28 + jlen + blen]


def view_bytes(doc, blob, index):
    v = doc["bufferViews"][index]
    start = v.get("byteOffset", 0)
    return blob[start:start + v["byteLength"]]


def accessor(doc, blob, index):
    a = doc["accessors"][index]
    v = doc["bufferViews"][a["bufferView"]]
    dtype = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[a["componentType"]]
    width = {"SCALAR": 1, "VEC2": 2}[a["type"]]
    size = np.dtype(dtype).itemsize
    stride = v.get("byteStride", size * width)
    start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    raw = np.frombuffer(blob, "u1", stride * (a["count"] - 1) + size * width, start)
    rows = np.lib.stride_tricks.sliding_window_view(raw, size * width)[::stride]
    out = np.frombuffer(rows.tobytes(), dtype).reshape(a["count"], width)
    if dtype in ("u1", "<u2") and a.get("normalized"):
        out = out / float(np.iinfo(dtype).max)
    return out


def base_images(doc):
    """image index -> primitives that sample it as base colour"""
    out = {}
    for mesh in doc.get("meshes", []):
        for prim in mesh["primitives"]:
            mat = doc.get("materials", [])[prim["material"]] if "material" in prim else {}
            tex = mat.get("pbrMetallicRoughness", {}).get("baseColorTexture")
            if tex is None or "TEXCOORD_0" not in prim["attributes"]:
                continue
            out.setdefault(doc["textures"][tex["index"]]["source"], []).append(prim)
    return out


def used_mask(doc, blob, prims, size):
    mask = Image.new("L", size, 0)
    draw = ImageDraw.Draw(mask)
    for prim in prims:
        uv = accessor(doc, blob, prim["attributes"]["TEXCOORD_0"]).astype(float)
        if uv.min() < -0.01 or uv.max() > 1.01:
            return None  # tiled: every texel is in use
        uv = uv * size
        if "indices" in prim:
            tris = accessor(doc, blob, prim["indices"]).reshape(-1, 3)
        else:
            tris = np.arange(len(uv)).reshape(-1, 3)
        for tri in tris:
            draw.polygon([tuple(uv[i]) for i in tri], fill=255, outline=255)
    return np.asarray(mask.filter(ImageFilter.MaxFilter(3))) > 0


def padded(img, mask):
    """every unused texel takes the colour of the islands around it"""
    px = np.asarray(img.convert("RGB"), dtype=np.float32)
    levels = [(px * mask[..., None], mask.astype(np.float32))]
    while min(levels[-1][1].shape) > 1:
        c, w = levels[-1]
        h, k = (w.shape[0] + 1) // 2 * 2, (w.shape[1] + 1) // 2 * 2
        c = np.pad(c, ((0, h - w.shape[0]), (0, k - w.shape[1]), (0, 0)))
        w = np.pad(w, ((0, h - w.shape[0]), (0, k - w.shape[1])))
        c = c.reshape(h // 2, 2, k // 2, 2, 3).sum((1, 3))
        w = w.reshape(h // 2, 2, k // 2, 2).sum((1, 3))
        levels.append((c, w))
    fill = levels[-1][0] / np.maximum(levels[-1][1], 1e-6)[..., None]
    for c, w in reversed(levels[:-1]):
        up = fill.repeat(2, 0).repeat(2, 1)[:w.shape[0], :w.shape[1]]
        fill = np.where((w > 0)[..., None], c / np.maximum(w, 1e-6)[..., None], up)
    fill[mask] = px[mask]
    return Image.fromarray(np.clip(fill + 0.5, 0, 255).astype(np.uint8))


def is_black_padded(img, mask):
    free = ~mask
    if free.mean() < 0.05:
        return False
    px = np.asarray(img.convert("RGB"))
    return (px[free].max(1) <= UNBAKED).mean() > 0.8


def encode(img, mime):
    buf = io.BytesIO()
    if mime == "image/png":
        img.save(buf, "PNG", optimize=True)
    else:
        img.save(buf, "JPEG", quality=92, subsampling=0)
    return buf.getvalue()


def write_glb(path, doc, blob, swapped):
    order = sorted(range(len(doc["bufferViews"])), key=lambda i: doc["bufferViews"][i].get("byteOffset", 0))
    out = bytearray()
    pieces = {i: swapped.get(i, view_bytes(doc, blob, i)) for i in order}
    for i in order:
        out += b"\0" * (-len(out) % 4)
        doc["bufferViews"][i]["byteOffset"] = len(out)
        doc["bufferViews"][i]["byteLength"] = len(pieces[i])
        out += pieces[i]
    out += b"\0" * (-len(out) % 4)
    doc["buffers"][0]["byteLength"] = len(out)
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(out))
                     + struct.pack("<I4s", len(js), b"JSON") + js
                     + struct.pack("<I4s", len(out), b"BIN\0") + bytes(out))


def pad(path):
    doc, blob = read_glb(path)
    swapped = {}
    done = []
    for index, prims in base_images(doc).items():
        image = doc["images"][index]
        if "bufferView" not in image:
            continue
        img = Image.open(io.BytesIO(view_bytes(doc, blob, image["bufferView"])))
        mask = used_mask(doc, blob, prims, img.size)
        baked = path.stem in BAKED
        if mask is None or not (baked or is_black_padded(img, mask)):
            continue
        if baked:
            mask = baked_only(img, mask)
        swapped[image["bufferView"]] = encode(padded(img, mask), image["mimeType"])
        ext = ".png" if image["mimeType"] == "image/png" else ".jpg"
        name = "%s_%s%s" % (path.stem, image.get("name", str(index)), ext)
        files = []
        for folder in COPIES:
            copy = folder / name
            if not copy.exists():
                continue
            other = Image.open(copy)
            other_mask = used_mask(doc, blob, prims, other.size)
            if baked:
                other_mask = baked_only(other, other_mask)
            fixed = encode(padded(other, other_mask), "image/png" if ext == ".png" else "image/jpeg")
            copy.write_bytes(fixed)
            files.append(str(copy.parent.parent.name + "/" + copy.parent.name))
        done.append("%s unused %.2f -> %s" % (name, 1 - mask.mean(), ",".join(files)))
    if swapped:
        write_glb(path, doc, blob, swapped)
    return done


def main():
    names = sys.argv[1:]
    paths = [MODELS / (n + ".glb") for n in names] if names else sorted(MODELS.glob("*.glb"))
    total = 0
    for path in paths:
        for line in pad(path):
            print(line)
            total += 1
    print("padded %d atlases" % total)


if __name__ == "__main__":
    main()
