#!/usr/bin/env python3
"""Calms the soft mid-frequency patches of a baked GLB's albedo (rsi_asset_audit TEXTURE_QUALITY, `tex_blotch`) without a re-bake.
  python3 -I tools/deblotch_glb.py <strength 0..1> [--tone L] [--islands] [--clouds] <glb>...
For every base-colour image: the 3-12 px band (blur3 - blur12, the audit's `mf`) is scaled by (1 - strength) and the fine detail
(L - blur1) is left alone, so edges, screws and grain stay crisp while the mottling goes. The JPEG is re-encoded (q92) inside the GLB
and written again as the extracted `<glb stem>_<i>.jpg` beside it, which is what Godot renders when the .import extracts images.
Colour is kept: the same per-pixel gain is applied to R, G and B. --tone L (0..1) then scales the whole albedo so its mean
luminance is L: a bake that came out far lighter than its material's base colour (a launcher's parkerized steel baked at 0.33
instead of 0.10 read as pale blue-white chequer under a bright sky, its metal mirroring the sky).
--islands is for wear too coarse for the band (an SMG's worn-paint bake: 50-160 px patches in the albedo AND the metallic map,
so bare-metal flecks mirror the sky as a grey-blue mottle). Per material, every UV island (triangles joined through shared
vertices) becomes metal or polymer by its metallic map's majority and takes its median tone and roughness; the albedo keeps the
fine detail (L - blur1.5) and chroma. The normal map is untouched, so panel lines and screws stay.
--clouds also levels the broad light patches (blur40 against the image mean) of a bake whose steel looks smeared with chalk,
and fades its straight bright scratches to 30%.
Images are written as `<glb stem>_<image name or index>.jpg`, the file Godot extracts and renders. Needs numpy and PIL."""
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


def calm(img, strength, tone=None, clouds=False):
    rgb = np.asarray(img.convert("RGB"), np.float32)
    lum = rgb @ np.array([0.299, 0.587, 0.114], np.float32)
    band = gaussian_filter(lum, 3.0) - gaussian_filter(lum, 12.0)
    target = lum - strength * band
    if clouds:
        broad = gaussian_filter(lum, 40.0)
        fine = lum - gaussian_filter(lum, 1.5)
        target = np.maximum(target - (broad - broad.mean()) - 0.7 * np.maximum(fine - 2.0, 0.0), 0.0)
    gain = (target + 1.0) / (lum + 1.0)
    rgb = rgb * gain[..., None]
    if tone is not None:
        rgb = rgb * (tone * 255.0 / max(float((rgb @ np.array([0.299, 0.587, 0.114], np.float32)).mean()), 1e-3))
    out = np.clip(rgb, 0, 255).astype(np.uint8)
    return Image.fromarray(out, "RGB")


def accessor(gltf, binc, index):
    """One accessor's rows as a numpy array (floats, or unsigned indices)."""
    acc = gltf["accessors"][index]
    view = gltf["bufferViews"][acc["bufferView"]]
    width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[acc["type"]]
    dtype = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "u1"}[acc["componentType"]]
    item = np.dtype(dtype).itemsize * width
    stride = view.get("byteStride", item)
    start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    raw = np.frombuffer(binc, np.uint8, count=stride * (acc["count"] - 1) + item, offset=start)
    rows = np.lib.stride_tricks.as_strided(raw, (acc["count"], item), (stride, 1))
    return np.ascontiguousarray(rows).view(dtype).reshape(acc["count"], width)


def island_map(gltf, binc, material, size):
    """Pixel -> UV island id (-1 off every island) for one material: triangles joined through shared vertices, rasterized at size,
    then grown 4 px into the padding so mip and bilinear bleed read the island's own value."""
    from PIL import ImageDraw
    tris = []
    for mesh in gltf["meshes"]:
        for prim in mesh["primitives"]:
            if prim.get("material") != material or "TEXCOORD_0" not in prim["attributes"]:
                continue
            uv = accessor(gltf, binc, prim["attributes"]["TEXCOORD_0"])
            idx = accessor(gltf, binc, prim["indices"]).reshape(-1, 3) if "indices" in prim else np.arange(len(uv)).reshape(-1, 3)
            tris.append((uv, idx))
    w, h = size
    ids = np.full((h, w), -1, np.int32)
    base = 0
    for uv, idx in tris:
        parent = list(range(len(uv)))

        def find(x):
            while parent[x] != x:
                parent[x] = parent[parent[x]]
                x = parent[x]
            return x
        for t in idx:
            r = find(int(t[0]))
            for v in t[1:]:
                q = find(int(v))
                if q != r:
                    parent[q] = r
        img = Image.new("I", size, -1)
        draw = ImageDraw.Draw(img)
        for t in idx:
            pts = [(float(uv[v][0] % 1.0) * w, float(uv[v][1] % 1.0) * h) for v in t]
            draw.polygon(pts, fill=base + find(int(t[0])))
        drawn = np.asarray(img, np.int32)
        ids = np.where(drawn >= 0, drawn, ids)
        base += len(uv)
    for _ in range(4):
        grow = ids.copy()
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            nb = np.roll(ids, (dy, dx), (0, 1))
            grow = np.where((grow < 0) & (nb >= 0), nb, grow)
        ids = grow
    return ids


def zone(albedo, mr, ids):
    """Flattens one material's wear per UV island: each island is metal or polymer by majority and takes its median tone and
    roughness; returns the new albedo and metallic-roughness images."""
    rgb = np.asarray(albedo.convert("RGB"), np.float32)
    m = np.asarray(mr.convert("RGB").resize(albedo.size, Image.BILINEAR), np.float32)
    lum = rgb @ np.array([0.299, 0.587, 0.114], np.float32)
    fine = lum - gaussian_filter(lum, 1.5)
    flat = lum.copy()
    rough = m[..., 1].copy()
    metal = np.zeros_like(lum)
    flat_ids = ids.ravel()
    on = flat_ids >= 0
    order = np.argsort(flat_ids[on], kind="stable")
    pix = np.flatnonzero(on)[order]
    keys, starts = np.unique(flat_ids[pix], return_index=True)
    bounds = list(starts) + [len(pix)]
    n_metal = 0
    for k in range(len(keys)):
        sel = pix[bounds[k]:bounds[k + 1]]
        is_metal = float(np.median(m[..., 2].ravel()[sel])) > 127.0
        n_metal += int(is_metal)
        flat.ravel()[sel] = float(np.median(lum.ravel()[sel]))
        rough.ravel()[sel] = float(np.median(m[..., 1].ravel()[sel]))
        metal.ravel()[sel] = 204.0 if is_metal else 0.0
    rgb = rgb + (flat + fine - lum)[..., None]
    out_mr = np.stack([np.full_like(lum, 255.0), rough, metal], -1)
    print("  %d islands, %d metal; %.0f%% of the texture on an island" % (len(keys), n_metal, 100.0 * on.mean()))
    return (Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB"),
            Image.fromarray(np.clip(out_mr, 0, 255).astype(np.uint8), "RGB").resize(mr.size, Image.BILINEAR))


def process(path, strength, tone=None, islands=False, clouds=False):
    gltf, binc = read_glb(path)
    albedo = sorted({m["pbrMetallicRoughness"]["baseColorTexture"]["index"] for m in gltf["materials"]
                     if "baseColorTexture" in m.get("pbrMetallicRoughness", {})})
    src_of = {t: gltf["textures"][t]["source"] for t in albedo}
    chunks = {}
    for i, im in enumerate(gltf["images"]):
        bv = gltf["bufferViews"][im["bufferView"]]
        chunks[i] = bytearray(binc[bv.get("byteOffset", 0):bv.get("byteOffset", 0) + bv["byteLength"]])
    new = {}
    if islands:
        for mi, mat in enumerate(gltf["materials"]):
            pbr = mat.get("pbrMetallicRoughness", {})
            if "baseColorTexture" in pbr and "metallicRoughnessTexture" in pbr:
                a = gltf["textures"][pbr["baseColorTexture"]["index"]]["source"]
                r = gltf["textures"][pbr["metallicRoughnessTexture"]["index"]]["source"]
                print(" ", mat.get("name", "?"))
                img = Image.open(io.BytesIO(bytes(chunks[a])))
                new[a], new[r] = zone(img, Image.open(io.BytesIO(bytes(chunks[r]))), island_map(gltf, binc, mi, img.size))
    for i in sorted(set(src_of.values())):
        if i not in new:
            new[i] = Image.open(io.BytesIO(bytes(chunks[i])))
        new[i] = calm(new[i], strength, tone, clouds)
    write_images(path, gltf, binc, new)


def write_images(path, gltf, binc, new):
    """Writes the GLB with the images in `new` (index -> PIL image) replaced, and each one's extracted file beside it."""
    stem = os.path.splitext(path)[0]
    chunks = {}
    for i, img in new.items():
        buf = io.BytesIO()
        img.save(buf, "JPEG", quality=92)
        chunks[i] = buf.getvalue()
        gltf["images"][i]["mimeType"] = "image/jpeg"
        # Godot extracts an embedded image as <stem>_<name>.jpg, or <stem>_<index>.jpg when it has no name.
        with open("%s_%s.jpg" % (stem, gltf["images"][i].get("name") or i), "wb") as f:
            f.write(buf.getvalue())
    # Rebuild the binary chunk: every buffer view keeps its order, the image views take their new bytes.
    img_view = {im["bufferView"]: i for i, im in enumerate(gltf["images"])}
    out = bytearray()
    for vi, bv in enumerate(gltf["bufferViews"]):
        out += b"\0" * (-len(out) % 4)
        o = bv.get("byteOffset", 0)
        raw = chunks[img_view[vi]] if img_view.get(vi) in chunks else binc[o:o + bv["byteLength"]]
        bv["byteOffset"] = len(out)
        bv["byteLength"] = len(raw)
        out += raw
    gltf["buffers"][0]["byteLength"] = len(out)
    write_glb(path, gltf, bytes(out))


if __name__ == "__main__":
    s = float(sys.argv[1])
    args = sys.argv[2:]
    tone = None
    islands = clouds = False
    while args[:1] in (["--tone"], ["--islands"], ["--clouds"]):
        if args[0] == "--tone":
            tone = float(args[1])
            args = args[2:]
        else:
            islands = islands or args[0] == "--islands"
            clouds = clouds or args[0] == "--clouds"
            args = args[1:]
    for p in args:
        process(p, s, tone, islands, clouds)
        print("calmed", p)
