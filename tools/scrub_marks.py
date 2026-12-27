#!/usr/bin/env python3
"""Paint third-party logos, lettering and unpainted white patches out of a gun's base colour.

    python3 tools/scrub_marks.py <id> && heavy -- python3 tools/texture_tiers.py addons/fc_weapons

Run after every rebuild of the model: it reads the 4096 original, paints, and puts that back into the GLB, which
texture_tiers then splits into the tiers again. Needs Pillow and numpy."""
import io
import sys
from pathlib import Path

import numpy
from PIL import Image, ImageFilter

from texture_tiers import embedded, read_glb, write_glb

ADDON = Path(__file__).resolve().parent.parent / "addons" / "fc_weapons"
ORIGINALS = ADDON.parent.parent / "originals" / "fc_weapons" / "models"
DARK = (52, 52, 56)
# id -> (base colour file, [(box in 4096 px, which pixels are the mark, fill or None for the box's own median)])
MARKS = {
    "m249": ("m249_m249_diy_2_1_baseColor.jpg", [
        ((2915, 360, 3305, 800), lambda r, g, b, lum: (r - g > 18) | (lum > 105), None),
        ((310, 770, 470, 890), lambda r, g, b, lum: r - g > 8, None),
        ((335, 595, 445, 695), lambda r, g, b, lum: (lum > 75) | (r - b > 15), None),
        ((2750, 1770, 3320, 1905), lambda r, g, b, lum: lum > 165, DARK),
        ((0, 2340, 280, 2520), lambda r, g, b, lum: lum > 140, DARK),
    ]),
    # "HK 416" on the magazine well and a modeller's mark on the handguard rail.
    "m27": ("m27_material_baseColor.jpg", [
        ((1825, 1490, 1975, 1555), lambda r, g, b, lum: lum > 55, None),
        ((345, 2228, 560, 2285), lambda r, g, b, lum: lum > 55, None),
    ]),
    # KOMRAD lettering on both handguard flats and the barrel strip, its K USA stamp on the magazine, "HG-12" on the old brace strut.
    "saiga12k": ("saiga12k_saiga12k_albedo.jpg", [
        ((1420, 1485, 1516, 1882), lambda r, g, b, lum: lum > 62, None),
        ((2944, 1395, 3034, 1766), lambda r, g, b, lum: lum > 62, None),
        ((3026, 3379, 3064, 3789), lambda r, g, b, lum: lum > 62, None),
        ((780, 3340, 866, 3460), lambda r, g, b, lum: lum > 55, None),
    ]),
}


def scrub(image: Image.Image, marks: list) -> Image.Image:
    pixels = numpy.array(image.convert("RGB"), dtype=numpy.int16)
    noise = numpy.random.default_rng(1)
    for (x0, y0, x1, y1), rule, fill in marks:
        part = pixels[y0:y1, x0:x1]
        hit = rule(part[..., 0], part[..., 1], part[..., 2], part.mean(axis=2))
        grown = Image.fromarray((hit * 255).astype(numpy.uint8)).filter(ImageFilter.MaxFilter(11))
        hit = numpy.array(grown) > 0
        colour = numpy.array(fill or numpy.median(part[~hit], axis=0))
        grain = noise.normal(0.0, 3.0, (int(hit.sum()), 1))
        part[hit] = numpy.clip(colour + grain, 0, 255).astype(numpy.int16)
    return Image.fromarray(pixels.astype(numpy.uint8))


def main(gun: str) -> None:
    name, marks = MARKS[gun]
    out = io.BytesIO()
    scrub(Image.open(ORIGINALS / name), marks).save(out, "JPEG", quality=93)
    glb = ADDON / "assets" / "models" / f"{gun}.glb"
    doc, blob = read_glb(glb)
    replaced = {view: out.getvalue() for view, beside, _data in embedded(glb, doc, blob) if beside.name == name}
    assert replaced, f"{glb.name} embeds no {name}"
    write_glb(glb, doc, blob, replaced)
    print(f"SCRUBBED {gun}: {len(marks)} marks")


if __name__ == "__main__":
    main(sys.argv[1])
