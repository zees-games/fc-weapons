#!/usr/bin/env python3
"""Tones saturated orange wood down to oiled walnut, in place: python3 -I tools/wood_tone.py <glb> <material> <median luminance>

A gun's `view_tints` brighten its whole atlas, so orange wood drew as a glowing slab beside its steel. Wood is found by hue on
the non-metal texels; its grain and wear stay. The same orange on metal texels (gutter bleed, tubes) goes to plain steel grey.
Give the luminance (0..255) the wood's median takes. Marks extras.aw_wood_tone, so a rerun changes nothing."""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from edge_wear import LUM, image_of, read_glb, replace_images  # noqa: E402

WALNUT = np.array([100.0, 71.0, 50.0], np.float32)  # the hue only: scaled to the luminance asked for
HUE, SATURATION = 40.0, 0.34  # wood is redder than HUE degrees and at least this saturated
CONTRAST = 0.8  # how much of the grain's contrast stays


def orange(rgb: np.ndarray) -> np.ndarray:
    """0..1, soft at the edges: the red to orange texels, closed over the dark grain lines between them."""
    high, low = rgb.max(2), rgb.min(2)
    span = np.maximum(high - low, 1.0)
    hue = 60.0 * (rgb[..., 1] - rgb[..., 2]) / span
    found = (rgb[..., 0] >= high) & (hue > 5.0) & (hue < HUE) & (span / np.maximum(high, 1.0) > SATURATION) & (high > 30.0)
    img = Image.fromarray(found.astype(np.uint8) * 255).filter(ImageFilter.MedianFilter(5))
    img = img.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.MinFilter(7)).filter(ImageFilter.GaussianBlur(1.0))
    return np.asarray(img, np.float32) / 255.0


def main() -> None:
    path, name, level = sys.argv[1], sys.argv[2], float(sys.argv[3])
    gltf, binc = read_glb(path)
    mat = next(m for m in gltf["materials"] if m.get("name") == name)
    if mat.get("extras", {}).get("aw_wood_tone"):
        print("already done")
        return
    pbr = mat["pbrMetallicRoughness"]
    index, image = image_of(gltf, binc, pbr["baseColorTexture"])
    _, maps = image_of(gltf, binc, pbr["metallicRoughnessTexture"])
    rgb = np.asarray(image.convert("RGB"), np.float32)
    metal = np.asarray(maps.convert("RGB").resize(image.size, Image.BILINEAR), np.float32)[..., 2] / 255.0
    mask, lum = orange(rgb), rgb @ LUM
    core = (mask > 0.9) & (metal < 0.5)
    if not core.any():
        sys.exit("no orange wood in %s" % name)
    middle = float(np.median(lum[core]))
    tone = level * np.clip(lum / max(middle, 1.0), 0.2, 2.2) ** CONTRAST
    wood = WALNUT / float(WALNUT @ LUM) * tone[..., None]
    grey = np.repeat(np.minimum(lum, 70.0)[..., None], 3, axis=2)
    share = np.clip((metal - 0.35) / 0.3, 0.0, 1.0)[..., None]
    out = rgb * (1.0 - mask[..., None]) + (wood * (1.0 - share) + grey * share) * mask[..., None]
    print("wood: %.1f%% of the atlas, median luminance %.0f -> %.0f" % (100.0 * core.mean(), middle, float(np.median((out @ LUM)[core]))))
    mat.setdefault("extras", {})["aw_wood_tone"] = True
    replace_images(path, gltf, binc, {index: Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))})


if __name__ == "__main__":
    main()
