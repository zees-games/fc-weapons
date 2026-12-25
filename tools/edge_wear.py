#!/usr/bin/env python3
"""Paints wear into a gun's own base colour where its shape says it goes, so an evenly grey receiver reads as worn steel.
  python3 -I tools/edge_wear.py <glb> [--wear 0..1] [--relief 0..1] [--floor L] [--metal L] [--ceil L]
    [--edge L] [--part node:r,g,b] [--mats a,b]
Convex mesh edges (a dihedral over CREASE degrees, drawn into the texture through the UVs) and the raised rims of the normal map
go to bare steel on metal and to a paler rub on polymer, broken up by seeded noise; the normal map's recesses go darker.
--floor lifts near-black texels: the darkest part (stock, grip) keeps its detail but its typical luminance is at least L (0..255).
--ceil brings metal whose broad tone is lighter than L down to it (a receiver baked in chalky patches), its detail and the wood kept.
--metal scales the metal so its typical luminance is L; --edge is a worn edge's luminance (keep it under 255 / the view tint).
--part gives one mesh node with texels of its own (a wooden pump) that colour, in both views, its detail kept.
Only for a gun whose UVs do not tile. The normal map and the mesh are untouched. Rewrites the images in the GLB and the extracted
`<glb stem>_<image name>.jpg` files Godot renders. The material's extras.aw_edge_wear marks it done: a rerun changes nothing.
A gun already worn takes one more pass of --ceil and --floor alone with --wear 0 --relief 0.
Needs numpy and PIL."""
import argparse
import io
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from deblotch_glb import accessor, gaussian_filter, read_glb, write_glb  # noqa: E402

CREASE = 28.0
LUM = np.array([0.299, 0.587, 0.114], np.float32)
STEEL = np.array([150.0, 149.0, 146.0], np.float32)  # the worn edge of a parkerized part, under the view's own tint
CEIL_KEPT = 0.2  # how much of a pale patch's excess over --ceil stays
RUB = 26.0  # how much paler a rubbed polymer edge is


def prims(gltf, material):
    for mesh in gltf["meshes"]:
        for prim in mesh["primitives"]:
            if prim.get("material") == material and "TEXCOORD_0" in prim["attributes"]:
                yield prim


def triangles(gltf, binc, prim):
    """One primitive's positions, UVs and triangle rows."""
    pos = accessor(gltf, binc, prim["attributes"]["POSITION"]).astype(np.float64)
    uv = accessor(gltf, binc, prim["attributes"]["TEXCOORD_0"]).astype(np.float64)
    idx = accessor(gltf, binc, prim["indices"]).reshape(-1, 3).astype(np.int64) if "indices" in prim else np.arange(len(pos)).reshape(-1, 3)
    return pos, uv, idx


def convex_edges(pos, idx, degrees=CREASE):
    """(triangle, corner) of every convex edge sharper than [degrees]; corner k is the edge from vertex k to k + 1."""
    _, weld = np.unique(np.round(pos / 2e-5).astype(np.int64), axis=0, return_inverse=True)
    w = weld.reshape(-1)[idx]
    p = pos[idx]
    n = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
    size = np.linalg.norm(n, axis=1)
    n /= np.maximum(size, 1e-15)[:, None]
    mid = p.mean(1)
    shared = {}
    for t in np.flatnonzero(size > 1e-14):
        for k in range(3):
            a, b = int(w[t, k]), int(w[t, (k + 1) % 3])
            shared.setdefault((min(a, b), max(a, b)), []).append((int(t), k))
    limit = np.cos(np.radians(degrees))
    out = []
    for sides in shared.values():
        if len(sides) != 2:
            continue
        (t, k), (u, _) = sides
        if n[t] @ n[u] < limit and n[t] @ (mid[u] - mid[t]) < 0.0:
            out += sides
    return out


def part_mask(gltf, binc, node_name, size):
    """True on the texels of one mesh node; stops when another node draws from the same texels."""
    masks = {}
    for node in gltf["nodes"]:
        if "mesh" not in node:
            continue
        img = Image.new("L", size, 0)
        draw = ImageDraw.Draw(img)
        for prim in gltf["meshes"][node["mesh"]]["primitives"]:
            if "TEXCOORD_0" in prim["attributes"]:
                _, uv, idx = triangles(gltf, binc, prim)
                for t in idx:
                    draw.polygon([tuple(c) for c in uv[t] * np.array(size)], fill=1)
        masks[node["name"]] = np.asarray(img) > 0
    own = masks.pop(node_name)
    shared = max([float((m & own).sum()) for m in masks.values()] or [0.0]) / max(float(own.sum()), 1.0)
    if shared > 0.01:
        sys.exit("%s shares %.0f%% of its texels with another part" % (node_name, shared * 100.0))
    return own


def paint_part(base, mask, colour):
    """[base] with the texels of [mask] in [colour], light and dark kept from the picture, and streaked along the grain."""
    rgb = np.asarray(base.convert("RGB"), np.float32).copy()
    lum = rgb @ LUM
    detail = np.clip(lum / max(float(np.median(lum[mask])), 1.0), 0.45, 1.6) ** 0.6
    streak = np.asarray(Image.fromarray(cloud((base.size[0], base.size[1] // 12 + 1), 19).astype(np.float32), "F").resize(base.size, Image.BICUBIC), np.float32)
    streak = cloud(base.size, 23) * 0.4 + streak * 0.6
    soft = gaussian_filter(mask.astype(np.float32), 1.5)[..., None]
    wood = np.array(colour, np.float32) * (detail * (0.78 + 0.44 * streak))[..., None]
    grown = np.maximum(soft, mask[..., None])
    return Image.fromarray(np.clip(rgb * (1.0 - grown) + wood * grown, 0, 255).astype(np.uint8), "RGB")


def crease_mask(gltf, binc, material, size):
    """0..1: the convex edges of the mesh drawn into the texture."""
    img = Image.new("L", size, 0)
    draw = ImageDraw.Draw(img)
    scale = np.array(size, np.float64)
    for prim in prims(gltf, material):
        pos, uv, idx = triangles(gltf, binc, prim)
        for t, k in convex_edges(pos, idx):
            a, b = uv[idx[t, k]] * scale, uv[idx[t, (k + 1) % 3]] * scale
            draw.line([tuple(a), tuple(b)], fill=255, width=max(2, size[0] // 700))
    return np.asarray(img, np.float32) / 255.0


def relief(normal, size):
    """(raised, sunk), each 0..1, from a tangent-space normal map (glTF, +Y up): its divergence is how convex the surface is."""
    n = np.asarray(normal.convert("RGB").resize(size, Image.BILINEAR), np.float32) / 127.5 - 1.0
    total = np.zeros(n.shape[:2], np.float32)
    for sigma in (1.0, 3.0):
        x, y = gaussian_filter(n[..., 0], sigma), gaussian_filter(n[..., 1], sigma)
        div = (np.roll(x, -1, 1) - np.roll(x, 1, 1)) - (np.roll(y, -1, 0) - np.roll(y, 1, 0))
        total += div * sigma
    return np.clip(total / 0.35, 0.0, 1.0), np.clip(-total / 0.35, 0.0, 1.0)


def cloud(size, seed):
    """Seeded 0..1 noise with patches from a few texels to about 60, to break the wear up."""
    rng = np.random.default_rng(seed)
    out = np.zeros((size[1], size[0]), np.float32)
    for step, share in ((64, 0.4), (16, 0.35), (4, 0.25)):
        small = rng.random((size[1] // step + 2, size[0] // step + 2)).astype(np.float32)
        out += share * np.asarray(Image.fromarray(small, "F").resize(size, Image.BICUBIC), np.float32)
    low, high = np.percentile(out, (5, 95))
    return np.clip((out - low) / (high - low), 0.0, 1.0)


def paint(base, mr, normal, crease, wear, amount, floor, metal_level=0.0, edge_level=0.0, ceil=0.0):
    """The worn base colour and metallic-roughness images."""
    rgb = np.asarray(base.convert("RGB"), np.float32)
    orm = np.asarray(mr.convert("RGB").resize(base.size, Image.BILINEAR), np.float32)
    metal = np.clip(orm[..., 2] / 255.0, 0.0, 1.0)
    lum = rgb @ LUM
    steel, rub = STEEL, RUB
    if edge_level > 0.0:
        steel, rub = STEEL * edge_level / 150.0, RUB * edge_level / 150.0
    if metal_level > 0.0 and (metal > 0.5).any():
        gain = metal_level / max(float(np.median(lum[metal > 0.5])), 1.0)
        rgb = rgb * (1.0 + metal * (gain - 1.0))[..., None]
        lum = rgb @ LUM
    if ceil > 0.0:
        weight = gaussian_filter(metal, 6.0) + 1e-3
        local = gaussian_filter(lum * metal, 6.0) / weight  # the metal's own tone, not the wood beside it
        gain = np.minimum((ceil + (local - ceil) * CEIL_KEPT) / np.maximum(local, 1.0), 1.0)
        rgb = rgb * (1.0 + metal * (gain - 1.0))[..., None]
        lum = rgb @ LUM
    if floor > 0.0:
        local = gaussian_filter(lum, 12.0)
        lifted = np.maximum(local, floor)
        soft = np.clip(1.0 - local / (floor * 1.6), 0.0, 1.0)
        gain = np.minimum(lifted / np.maximum(local, 1.0), 2.0)  # the rest is added, or speckle in a black part turns to confetti
        rgb = rgb * (1.0 + soft * (gain - 1.0))[..., None] + (soft * (lifted - local * gain))[..., None]
    raised, sunk = relief(normal, base.size)
    noise = cloud(base.size, 71)
    halo = gaussian_filter(crease, 3.0)
    edge = np.clip(np.maximum(crease, halo * 1.5), 0.0, 1.0) * np.clip(0.25 + noise * 1.1, 0.0, 1.0)
    rim = raised * np.clip(noise * 1.3 - 0.1, 0.0, 1.0)
    worn = np.clip(np.maximum(edge, rim * amount), 0.0, 1.0) * wear
    rgb = rgb * (1.0 - 0.6 * amount * sunk)[..., None]
    # Broad handling tone: a few percent up and down, so a wide flat side is not one value.
    rgb = rgb * (1.0 + 0.22 * wear * (gaussian_filter(noise, 6.0) - 0.5))[..., None]
    m = (worn * metal)[..., None]
    rgb = rgb * (1.0 - m) + steel * m + (worn * (1.0 - metal) * rub)[..., None]
    orm[..., 1] = np.clip(orm[..., 1] * (1.0 - 0.35 * worn) + 30.0 * sunk * amount, 0.0, 255.0)
    return (Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB"),
            Image.fromarray(np.clip(orm, 0, 255).astype(np.uint8), "RGB").resize(mr.size, Image.BILINEAR))


def replace_images(path, gltf, binc, new):
    """Writes [new] (image index -> PIL image) into the GLB and beside it, every other buffer view kept in order."""
    stem = os.path.splitext(path)[0]
    data = {}
    for i, img in new.items():
        buf = io.BytesIO()
        img.save(buf, "JPEG", quality=92)
        data[gltf["images"][i]["bufferView"]] = buf.getvalue()
        gltf["images"][i]["mimeType"] = "image/jpeg"
        with open("%s_%s.jpg" % (stem, gltf["images"][i].get("name") or i), "wb") as f:
            f.write(buf.getvalue())
    out = bytearray()
    for vi, bv in enumerate(gltf["bufferViews"]):
        out += b"\0" * (-len(out) % 4)
        o = bv.get("byteOffset", 0)
        raw = data.get(vi) or bytes(binc[o:o + bv["byteLength"]])
        bv["byteOffset"], bv["byteLength"] = len(out), len(raw)
        out += raw
    write_glb(path, gltf, out)


def image_of(gltf, binc, texture):
    """A texture slot's image index and its picture."""
    i = gltf["textures"][texture["index"]]["source"]
    bv = gltf["bufferViews"][gltf["images"][i]["bufferView"]]
    o = bv.get("byteOffset", 0)
    return i, Image.open(io.BytesIO(bytes(binc[o:o + bv["byteLength"]])))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("glb")
    ap.add_argument("--wear", type=float, default=0.6)
    ap.add_argument("--relief", type=float, default=0.7)
    ap.add_argument("--floor", type=float, default=0.0)
    ap.add_argument("--metal", type=float, default=0.0)
    ap.add_argument("--edge", type=float, default=0.0)
    ap.add_argument("--ceil", type=float, default=0.0)
    ap.add_argument("--part", default="", help="node:r,g,b (0..255)")
    ap.add_argument("--mats", default="")
    a = ap.parse_args()
    gltf, binc = read_glb(a.glb)
    new = {}
    shared = {}  # materials on one atlas are painted once, with the edges of all of them
    for mi, mat in enumerate(gltf["materials"]):
        pbr = mat.get("pbrMetallicRoughness", {})
        if a.mats and mat["name"] not in a.mats.split(","):
            continue
        if not {"baseColorTexture", "metallicRoughnessTexture"} <= pbr.keys() or "normalTexture" not in mat:
            continue
        done = mat.get("extras", {}).get("aw_edge_wear")
        if done and (a.wear or a.relief or not a.ceil or len(done) > 5):
            print("already done", mat["name"])
            continue
        shared.setdefault(gltf["textures"][pbr["baseColorTexture"]["index"]]["source"], []).append(mi)
    for bi, group in shared.items():
        mat = gltf["materials"][group[0]]
        pbr = mat["pbrMetallicRoughness"]
        _, base = image_of(gltf, binc, pbr["baseColorTexture"])
        ri, mr = image_of(gltf, binc, pbr["metallicRoughnessTexture"])
        _, normal = image_of(gltf, binc, mat["normalTexture"])
        crease = np.maximum.reduce([crease_mask(gltf, binc, mi, base.size) for mi in group])
        before = float((np.asarray(base.convert("RGB"), np.float32) @ LUM).mean())
        new[bi], rough = paint(base, mr, normal, crease, a.wear, a.relief, a.floor, a.metal, a.edge, a.ceil)
        if a.wear or a.relief:
            new[ri] = rough
        if a.part:
            node, colour = a.part.split(":")
            new[bi] = paint_part(new[bi], part_mask(gltf, binc, node, base.size), [float(c) for c in colour.split(",")])
        for mi in group:
            marks = gltf["materials"][mi].setdefault("extras", {})
            first = (marks.get("aw_edge_wear", []) + [0.0] * 5)[:5] if not (a.wear or a.relief) else [a.wear, a.relief, a.floor, a.metal, a.edge]
            marks["aw_edge_wear"] = first + ([a.ceil, a.floor] if a.ceil else [])
        after = float((np.asarray(new[bi], np.float32) @ LUM).mean())
        print("%s %s: edges on %.1f%% of the texture, mean luminance %.0f -> %.0f" % (
            os.path.basename(a.glb), "+".join(gltf["materials"][mi]["name"] for mi in group), 100.0 * float((crease > 0).mean()), before, after))
    if new:
        replace_images(a.glb, gltf, binc, new)


if __name__ == "__main__":
    main()
