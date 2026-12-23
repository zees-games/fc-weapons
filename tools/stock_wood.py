#!/usr/bin/env python3
"""Walnut furniture on a stock that reads as one flat black slab: python3 -I tools/stock_wood.py <glb>

Paints wood grain into the base colour of the pump shotgun's butt stock, matching its wooden
forend. The stock is the one large dark non-metal island of the atlas, so it is found from the
textures. Marks extras.aw_stock_wood, so a rerun changes nothing."""
import os
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from edge_wear import LUM, image_of, read_glb, replace_images  # noqa: E402

WALNUT = np.array([92.0, 58.0, 36.0], np.float32)


def stock_mask(base: np.ndarray, mr: np.ndarray) -> np.ndarray:
    dark_nonmetal = (base @ LUM < 70.0) & (mr[:, :, 2] < 90.0)
    full = Image.fromarray(dark_nonmetal.astype(np.uint8) * 255)
    # Islands are told apart on a small copy, opened so thin seams do not join them.
    small = full.resize((256, 256), Image.BOX).point(lambda v: 255 if v > 160 else 0)
    small = small.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(3))
    best, best_size = None, 0
    while small.getbbox():
        seed = np.argwhere(np.asarray(small) == 255)
        if not seed.size:
            break
        ImageDraw.floodfill(small, (int(seed[0][1]), int(seed[0][0])), 128)
        island = np.asarray(small) == 128
        if island.sum() > best_size:
            best, best_size = island, int(island.sum())
        small = small.point(lambda v: 0 if v == 128 else v)
    if best is None:
        raise SystemExit("no dark non-metal island found")
    # Close over the wear flecks inside the island, then grow into the atlas gutter.
    island = Image.fromarray(best.astype(np.uint8) * 255)
    island = island.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(5)).filter(ImageFilter.MaxFilter(3))
    island = island.resize(full.size, Image.BILINEAR).point(lambda v: 255 if v > 90 else 0)
    # Never past the dark pixels themselves by more than the gutter, so no metal turns to wood.
    near = full.filter(ImageFilter.MaxFilter(9))
    return np.asarray(ImageChops.multiply(island, near)) > 127


def noise(rng: np.random.Generator, cells: tuple, size: tuple) -> np.ndarray:
    """Smooth value noise, about -2..2."""
    field = Image.fromarray(rng.standard_normal((cells[1], cells[0])).astype(np.float32))
    return np.asarray(field.resize(size, Image.BICUBIC), np.float32)


def grain(width: int, height: int) -> np.ndarray:
    """Long streaks along u (the stock's length), bent by a slow wave. 1.0 on average."""
    rng = np.random.default_rng(870)
    y, x = np.mgrid[0:height, 0:width].astype(np.float32)
    rows = y + 22.0 * noise(rng, (9, 9), (width, height)) + 8.0 * np.sin(x / 190.0)
    out = np.ones((height, width), np.float32)
    for scale, amount in ((34.0, 0.13), (9.0, 0.11), (3.0, 0.06)):
        line = rng.standard_normal(int((height + 200) / scale) + 8)
        out += amount * np.interp((rows + 100.0) / scale, np.arange(line.size), line).astype(np.float32)
    out += 0.07 * noise(rng, (width // 16, height // 2), (width, height))
    return np.clip(out, 0.55, 1.55)


def main() -> None:
    path = sys.argv[1]
    gltf, binc = read_glb(path)
    mat = next(m for m in gltf["materials"] if m.get("name") == "R870")
    if mat.get("extras", {}).get("aw_stock_wood"):
        print("already done")
        return
    pbr = mat["pbrMetallicRoughness"]
    bi, image = image_of(gltf, binc, pbr["baseColorTexture"])
    base = np.asarray(image.convert("RGB"), np.float32)
    _, mr = image_of(gltf, binc, pbr["metallicRoughnessTexture"])
    mr = np.asarray(mr.convert("RGB").resize(image.size), np.float32)
    mask = stock_mask(base, mr)
    # The atlas's own wear and edge highlights stay, as variation around the wood colour.
    lum = base @ LUM
    detail = np.clip(1.0 + (lum - np.median(lum[mask])) / 90.0, 0.7, 1.6)
    wood = np.clip(WALNUT * (grain(*image.size) * detail)[:, :, None], 0.0, 255.0)
    base[mask] = wood[mask]
    print("stock: %.1f%% of the atlas, mean luminance %.0f -> %.0f" % (
        100.0 * float(mask.mean()), float(lum[mask].mean()), float((base[mask] @ LUM).mean())))
    mat.setdefault("extras", {})["aw_stock_wood"] = True
    replace_images(path, gltf, binc, {bi: Image.fromarray(base.astype(np.uint8))})


if __name__ == "__main__":
    main()
