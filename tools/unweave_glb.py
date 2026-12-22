#!/usr/bin/env python3
"""Takes the linen weave out of a baked GLB's albedo and metallic-roughness maps without a re-bake.
  python3 tools/unweave_glb.py [--measure] <glb>...
gs-weapon's texbake lays brushed streaks along V in tex_gen and along U in tex_detail; summed they read as woven cloth on a gun
seen close. Both streak layers are estimated by smearing the fine band along each axis (seams, screws and tone steps are outliers and
are left alone). The V layer goes, a quarter of the U layer stays as brushing, and wood keeps most of its V figure.
--measure only prints each map's weave (percent strength of the weaker streak direction on metal and polymer). Each image is written back
into the GLB and as the extracted `<glb stem>_<image name or index>.jpg` that Godot renders. Needs numpy, scipy and PIL."""
import io
import os
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, gaussian_filter1d

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from deblotch_glb import read_glb, write_glb  # noqa: E402

SMEAR = 16.0  # px a streak must run to count as one, at 1024
EDGE = 0.30  # a fine-band step above this is a seam or an edge, never a streak
KEEP_U = 0.25
KEEP_WOOD = 0.55
WOOD_CORD = 0.5  # share of wood's 1-6 px band taken off: its even ripple reads as corduroy


def streaks(field, axis, size):
    """The part of a field's fine band that runs straight along one axis."""
    k = size / 1024.0
    fine = field - gaussian_filter(field, 5.0 * k)
    calm = (np.abs(fine) < EDGE).astype(np.float32)
    run = gaussian_filter1d(fine * calm, SMEAR * k, axis=axis) / np.maximum(gaussian_filter1d(calm, SMEAR * k, axis=axis), 0.2)
    return run * np.exp(-(run / (EDGE * 0.6)) ** 2)


def split(field):
    """The two streak layers: along U (axis 1), then along V (axis 0) in what is left."""
    size = field.shape[0]
    along_u = streaks(field, 1, size)
    return along_u, streaks(field - along_u, 0, size)


def weave_of(along_u, along_v):
    """Percent strength of the weaker layer; medians, so island borders do not count."""
    return 148.0 * min(float(np.median(np.abs(along_u))), float(np.median(np.abs(along_v))))


def wood_of(rgb):
    top, low = rgb.max(2), rgb.min(2)
    return gaussian_filter(np.clip(((top - low) / np.maximum(top, 1.0) - 0.28) * 6.0, 0, 1), 2.0)


def unweave_albedo(rgb):
    lum = np.log(rgb @ np.array([0.299, 0.587, 0.114], np.float32) + 4.0)
    wood = wood_of(rgb)
    along_u, along_v = split(lum)
    cut = along_u * (1.0 - KEEP_U * (1.0 - wood)) + along_v * (1.0 - KEEP_WOOD * wood)
    left = lum - cut
    cut = cut + WOOD_CORD * wood * (gaussian_filter(left, 1.0) - gaussian_filter(left, 6.0))
    plain = wood < 0.2
    return rgb * np.exp(-cut)[..., None], weave_of(along_u[plain], along_v[plain])


def unweave_surface(mr):
    out, worst = mr.copy(), 0.0
    for c in (1, 2):
        along_u, along_v = split(mr[..., c] / 255.0)
        out[..., c] -= 255.0 * (along_u * (1.0 - KEEP_U) + along_v)
        worst = max(worst, weave_of(along_u, along_v))
    return out, worst


def process(path, measure):
    gltf, binc = read_glb(path)
    use = {}
    for mat in gltf["materials"]:
        pbr = mat.get("pbrMetallicRoughness", {})
        for key, fix in (("baseColorTexture", unweave_albedo), ("metallicRoughnessTexture", unweave_surface)):
            if key in pbr:
                use[gltf["textures"][pbr[key]["index"]]["source"]] = fix
    new, report = {}, []
    for i, fix in sorted(use.items()):
        view = gltf["bufferViews"][gltf["images"][i]["bufferView"]]
        start = view.get("byteOffset", 0)
        img = Image.open(io.BytesIO(binc[start:start + view["byteLength"]]))
        if img.size[0] != img.size[1] or img.mode not in ("RGB", "RGBA"):
            report.append("%d:skip %s %s" % (i, img.mode, img.size))
            continue
        px = np.asarray(img.convert("RGB"), np.float32)
        out, weave = fix(px)
        report.append("%d:%.2f" % (i, weave) + ("" if measure else "->%.2f" % fix(np.clip(out, 0, 255))[1]))
        if not measure:
            buf = io.BytesIO()
            Image.fromarray(np.clip(out + 0.5, 0, 255).astype(np.uint8), "RGB").save(buf, "JPEG", quality=92)
            new[i] = buf.getvalue()
    print(os.path.basename(path), " ".join(report), flush=True)
    if new:
        store(path, gltf, binc, new)


def store(path, gltf, binc, new):
    stem = os.path.splitext(path)[0]
    by_view = {}
    for i, data in new.items():
        gltf["images"][i]["mimeType"] = "image/jpeg"
        by_view[gltf["images"][i]["bufferView"]] = data
        with open("%s_%s.jpg" % (stem, gltf["images"][i].get("name") or i), "wb") as f:
            f.write(data)
    out = bytearray()
    for vi, view in enumerate(gltf["bufferViews"]):
        out += b"\0" * (-len(out) % 4)
        start = view.get("byteOffset", 0)
        raw = by_view.get(vi, binc[start:start + view["byteLength"]])
        view["byteOffset"], view["byteLength"] = len(out), len(raw)
        out += raw
    gltf["buffers"][0]["byteLength"] = len(out)
    write_glb(path, gltf, bytes(out))


if __name__ == "__main__":
    only = "--measure" in sys.argv
    for p in [a for a in sys.argv[1:] if a != "--measure"]:
        process(p, only)
