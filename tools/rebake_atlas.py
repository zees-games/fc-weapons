#!/usr/bin/env python3
"""Bakes a gun's tiling materials onto the atlas tools/unique_atlas.py unwrapped, every texel from the face that owns it.
  python3 -I tools/rebake_atlas.py <tiling .glb> <atlas .glb>      then tools/edge_wear.py on the atlas .glb
Blender's bake runs object by object, and each object's margin is painted over the islands of the objects before it: the drum
shotgun's receiver carried patches of drum polymer. Here all faces are drawn first and only texels no face owns are filled.
Faces are matched by material and corner positions, so the two files must hold the same mesh. The mesh and its UVs are untouched;
the three images in the GLB and the extracted JPGs beside it are rewritten and the materials' aw_edge_wear mark is cleared.
Needs numpy and PIL."""
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from deblotch_glb import accessor, read_glb  # noqa: E402
from edge_wear import image_of, replace_images  # noqa: E402

SUB = 2  # samples across one texel
FILL = 64  # how far, in texels, a face's colour is carried into unowned ones (mip levels read there)


def faces(gltf, binc):
    """Per textured material: corner positions (n, 3, 3) and UVs (n, 3, 2), corners in one fixed order."""
    got = {}
    for mesh in gltf["meshes"]:
        for prim in mesh["primitives"]:
            mat = gltf["materials"][prim["material"]]
            if "baseColorTexture" not in mat.get("pbrMetallicRoughness", {}):
                continue
            ix = np.asarray(accessor(gltf, binc, prim["indices"])).reshape(-1, 3).astype(int)
            pos = np.asarray(accessor(gltf, binc, prim["attributes"]["POSITION"]), np.float64)[ix]
            uv = np.asarray(accessor(gltf, binc, prim["attributes"]["TEXCOORD_0"]), np.float64)[ix]
            key = np.round(pos * 1e5).astype(np.int64)
            order = np.array([sorted(range(3), key=lambda c: tuple(k[c])) for k in key])
            rows = np.arange(len(ix))[:, None]
            got.setdefault(mat["name"], []).append((pos[rows, order], uv[rows, order], key[rows, order]))
    return {m: [np.concatenate(p) for p in zip(*parts)] for m, parts in got.items()}


def frame(pos, uv):
    """A face's tangent and bitangent (green up) as its UVs lay them, or None for a face with no UV area."""
    e, d = pos[1:] - pos[0], uv[1:] - uv[0]
    det = d[0, 0] * d[1, 1] - d[0, 1] * d[1, 0]
    n = np.cross(e[0], e[1])
    if abs(det) < 1e-14 or np.linalg.norm(n) < 1e-14:
        return None
    t = (e[0] * d[1, 1] - e[1] * d[0, 1]) / det
    up = -(e[1] * d[0, 0] - e[0] * d[1, 0]) / det
    t /= np.linalg.norm(t)
    b = np.cross(n, t)
    b /= np.linalg.norm(b)
    return t, b if b @ up > 0 else -b


def texels(gltf, binc, mat):
    """A tiling material's base colour (factor in linear light), roughness-metal and normal as one (h, w, 8) table."""
    pbr = mat["pbrMetallicRoughness"]
    base, mr, normal = (image_of(gltf, binc, t)[1].convert("RGB") for t in
        (pbr["baseColorTexture"], pbr["metallicRoughnessTexture"], mat["normalTexture"]))
    size = base.size
    base = np.asarray(base, np.float32) / 255.0
    base = np.where(base <= 0.04045, base / 12.92, ((base + 0.055) / 1.055) ** 2.4)  # averaged as light
    base = base * np.array(pbr.get("baseColorFactor", [1, 1, 1, 1])[:3], np.float32)
    mr = np.asarray(mr.resize(size), np.float32)[..., 1:] / 255.0
    mr = mr * np.array([pbr.get("roughnessFactor", 1.0), pbr.get("metallicFactor", 1.0)], np.float32)
    return np.concatenate([base, mr, np.asarray(normal.resize(size), np.float32) / 127.5 - 1.0], -1)


def halved(table):
    """[table] and its half, quarter... sizes, each the mean of the one before."""
    out = [table]
    while min(out[-1].shape[:2]) > 1:
        t = out[-1][:out[-1].shape[0] // 2 * 2, :out[-1].shape[1] // 2 * 2]
        out.append((t[::2, ::2] + t[1::2, ::2] + t[::2, 1::2] + t[1::2, 1::2]) / 4.0)
    return out


def bake(old, new, px):
    """The atlas as (px, px, 8) and the share of each texel its faces cover."""
    (og, ob), (ng, nb) = old, new
    n = px * SUB
    grid = np.zeros((n, n, 8), np.float32)
    own = np.zeros((n, n), bool)
    source, target = faces(og, ob), faces(ng, nb)
    lost = 0
    for mat in og["materials"]:
        name = mat["name"]
        levels = halved(texels(og, ob, mat))
        spos, suv, skey = source[name]
        at = {k.tobytes(): i for i, k in enumerate(skey)}
        for pos, uv, key in zip(*target[name]):
            i = at.get(key.tobytes())
            if i is None:
                lost += 1
                continue
            p = uv * n - 0.5
            x0, y0 = np.maximum(np.floor(p.min(0)).astype(int), 0)
            x1, y1 = np.minimum(np.ceil(p.max(0)).astype(int), n - 1)
            a, b = p[1] - p[0], p[2] - p[0]
            det = a[0] * b[1] - a[1] * b[0]
            if abs(det) < 1e-9 or x1 < x0 or y1 < y0:
                continue
            yy, xx = np.mgrid[y0:y1 + 1, x0:x1 + 1]
            dx, dy = xx - p[0, 0], yy - p[0, 1]
            u, v = (dx * b[1] - dy * b[0]) / det, (dy * a[0] - dx * a[1]) / det
            inside = (u >= -1e-6) & (v >= -1e-6) & (u + v <= 1 + 1e-6)
            if not inside.any():
                continue
            u, v = u[inside, None], v[inside, None]
            c, d = suv[i][1] - suv[i][0], suv[i][2] - suv[i][0]
            dense = abs(c[0] * d[1] - c[1] * d[0]) * levels[0].shape[0] * levels[0].shape[1] / abs(det)
            table = levels[int(np.clip(np.ceil(0.5 * np.log2(max(dense, 1.0))), 0, len(levels) - 1))]  # no sparkle
            h, w = table.shape[:2]
            q = suv[i][0] + u * (suv[i][1] - suv[i][0]) + v * (suv[i][2] - suv[i][0])
            got = table[np.floor(q[:, 1] * h).astype(int) % h, np.floor(q[:, 0] * w).astype(int) % w].copy()
            fo, fn = frame(spos[i], suv[i]), frame(pos, uv)
            if fo and fn:  # the normal is turned from the tiling UVs' tangent frame into the atlas's
                x, y = got[:, 5].copy(), got[:, 6].copy()
                got[:, 5] = x * (fo[0] @ fn[0]) + y * (fo[1] @ fn[0])
                got[:, 6] = x * (fo[0] @ fn[1]) + y * (fo[1] @ fn[1])
            else:
                got[:, 5:] = (0, 0, 1)
            grid[yy[inside], xx[inside]] = got
            own[yy[inside], xx[inside]] = True
    print("faces without a match: %d of %d" % (lost, sum(len(t[0]) for t in target.values())))
    if lost:
        sys.exit("the two files do not hold the same mesh")
    share = own.reshape(px, SUB, px, SUB).mean((1, 3), dtype=np.float32)
    grid = grid.reshape(px, SUB, px, SUB, 8).sum((1, 3)) / np.maximum(share * SUB * SUB, 1e-9)[..., None]
    return grid, share


def fill(grid, own):
    """Carries owned texels outward, a ring at a time; what is left takes the owned mean."""
    mean = grid[own].mean(0)
    for _ in range(FILL):
        near = np.zeros_like(grid)
        count = np.zeros(own.shape, np.float32)
        for ax, step in ((0, 1), (0, -1), (1, 1), (1, -1)):
            o = np.roll(own, step, ax)
            near += np.roll(grid, step, ax) * o[..., None]
            count += o
        ring = ~own & (count > 0)
        if not ring.any():
            break
        grid[ring] = near[ring] / count[ring, None]
        own = own | ring
    grid[~own] = mean
    return grid


def main():
    old, new = read_glb(sys.argv[1]), read_glb(sys.argv[2])
    gltf, binc = new
    mats = [m for m in gltf["materials"] if "baseColorTexture" in m.get("pbrMetallicRoughness", {})]
    pbr = mats[0]["pbrMetallicRoughness"]
    bi, image = image_of(gltf, binc, pbr["baseColorTexture"])
    ri = image_of(gltf, binc, pbr["metallicRoughnessTexture"])[0]
    ni = image_of(gltf, binc, mats[0]["normalTexture"])[0]
    grid, share = bake(old, new, image.size[0])
    grid = fill(grid, share > 0)
    base = np.clip(grid[..., :3], 0, 1)
    base = np.where(base <= 0.0031308, base * 12.92, 1.055 * base ** (1 / 2.4) - 0.055)
    mr = np.concatenate([np.ones_like(share)[..., None], np.clip(grid[..., 3:5], 0, 1)], -1)
    normal = grid[..., 5:]
    normal = normal / np.maximum(np.linalg.norm(normal, axis=-1, keepdims=True), 1e-6) * 0.5 + 0.5
    for m in mats:
        m.get("extras", {}).pop("aw_edge_wear", None)
    replace_images(sys.argv[2], gltf, binc,
        {i: Image.fromarray(np.uint8(np.round(a * 255.0))) for i, a in ((bi, base), (ri, mr), (ni, normal))})
    print("baked %s: faces own %.1f%% of the atlas" % (os.path.basename(sys.argv[2]), 100.0 * float((share > 0).mean())))


if __name__ == "__main__":
    main()
