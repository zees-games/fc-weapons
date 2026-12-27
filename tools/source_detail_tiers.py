#!/usr/bin/env python3
"""Builds the very_high and ultra model textures from the original downloads: the shipped map (with every recolour and wear
pass in it) plus the detail only the larger original holds.
  python3 -I tools/source_detail_tiers.py <pack dir> <sources dir> <out dir> [--report FILE.tsv] [--only NAME,...]
<pack dir> holds assets/models and assets/attachments. <sources dir> holds one folder per weapon (its model name, a prefix of the texture's file name)
with the original images, unpacked. Writes <out>/<tier>/<pack folder name>/<models|attachments>/<file> with its import settings, each <out>/<tier> a
content pack source for gs-cloud's tools/publish_pack.sh: very_high holds colour and normal maps,
ultra every map, each at the original's size up to 4096. A map gets a file only when a larger original matches it by content;
nothing is made from the shipped pixels alone. Where the shipped map no longer follows its original (a painted-out decal, a
repaint) the added detail is zero. Needs numpy and PIL."""
import os
import re
import sys

import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from texture_tiers import import_text  # noqa: E402

Image.MAX_IMAGE_PIXELS = None
CAP = 4096
TIERS = ("very_high", "ultra")
IMAGES = (".png", ".jpg", ".jpeg", ".tga", ".tif", ".tiff", ".bmp")
MATCH_MIN = 0.45  # high-pass correlation at the shipped size
COVER_MIN = 0.25  # share of the textured blocks that must still follow the original
BLOCK = 32


def rgb(path):
    im = Image.open(path)
    if im.mode in ("I;16", "I"):
        im = im.point(lambda v: v / 256).convert("L")
    return im.convert("RGB")


def arr(im):
    return np.asarray(im, np.float32)


def highpass(a):
    im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
    return a - arr(im.filter(ImageFilter.GaussianBlur(3)))


def kind_of(name, image=None):
    low = name.lower()
    if "normal" in low or "nor_gl" in low:
        return "normal"
    # A map extracted from a model is only numbered: a tangent-space normal map is told by its colour.
    if image is not None:
        r, g, b = arr(image.resize((64, 64))).reshape(-1, 3).mean(axis=0)
        if b > 200 and abs(r - 128) < 24 and abs(g - 128) < 24:
            return "normal"
    if "metallicroughness" in low or "_rough" in low or "_metal" in low:
        return "orm"
    return "color"


def features(a, kind):
    """The channels that say which original a map came from."""
    if kind == "normal":
        return a[..., :2]
    if kind == "orm":
        return a[..., 1:2]
    return a.mean(axis=2, keepdims=True)


def corr(x, y):
    x = x - x.mean(axis=(0, 1))
    y = y - y.mean(axis=(0, 1))
    n = np.sqrt((x * x).sum(axis=(0, 1)) * (y * y).sum(axis=(0, 1)))
    n[n == 0] = 1.0
    return float(np.abs((x * y).sum(axis=(0, 1)) / n).mean())


def gain_map(s, d):
    """Per block and channel: how strongly the shipped detail follows the original's, and whether it does at all."""
    hs, hd = highpass(s), highpass(d)
    h, w = s.shape[0] // BLOCK, s.shape[1] // BLOCK
    cut = lambda a: a[:h * BLOCK, :w * BLOCK].reshape(h, BLOCK, w, BLOCK, 3).transpose(0, 2, 1, 3, 4)
    x, y = cut(hd), cut(hs)
    x = x - x.mean(axis=(2, 3), keepdims=True)
    y = y - y.mean(axis=(2, 3), keepdims=True)
    cov, vx, vy = (x * y).sum(axis=(2, 3)), (x * x).sum(axis=(2, 3)), (y * y).sum(axis=(2, 3))
    r = cov / np.sqrt(np.maximum(vx * vy, 1e-6))
    gain = np.where(np.abs(r) > 0.45, cov / np.maximum(vx, 1e-6), 0.0)
    textured = vx > BLOCK * BLOCK * 2.0  # flat blocks have no detail to add either way
    cover = float((np.abs(r) > 0.45)[textured].mean()) if textured.any() else 0.0
    return np.clip(gain, -1.5, 1.5).astype(np.float32), cover


def resize(a, size, how=Image.BICUBIC):
    return np.stack([np.asarray(Image.fromarray(a[..., c].astype(np.float32), "F").resize(size, how), np.float32)
                     for c in range(a.shape[2])], axis=2)


def build(shipped, original, kind, gain):
    s = arr(rgb(shipped))
    side = min(CAP, max(original.size))
    scale = side / max(s.shape[1], s.shape[0])
    size = (round(s.shape[1] * scale), round(s.shape[0] * scale))
    src = arr(original.resize(size, Image.LANCZOS) if original.size != size else original)
    low = arr(Image.fromarray(src.astype(np.uint8)).resize((s.shape[1], s.shape[0]), Image.LANCZOS))
    residual = src - resize(low, size)
    out = resize(s, size) + resize(gain, size, Image.BILINEAR) * residual
    if kind == "normal":
        n = out / 127.5 - 1.0
        n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-6)
        out = (n + 1.0) * 127.5
    return Image.fromarray(np.clip(out + 0.5, 0, 255).astype(np.uint8))


def sources(root):
    found = []
    for base, _dirs, files in os.walk(root):
        for f in sorted(files):
            if f.lower().endswith(IMAGES):
                found.append(os.path.join(base, f))
    return sorted(found)


def write_tier(image, out_root, tier, shipped, rel):
    """One file of a pack source project, imported the way the shipped file is."""
    target = os.path.join(out_root, tier, rel)
    os.makedirs(os.path.dirname(target), exist_ok=True)
    image.save(target, **({"quality": 92} if target.lower().endswith(".jpg") else {}))
    project = os.path.join(out_root, tier, "project.godot")
    if not os.path.exists(project):
        with open(project, "w") as handle:
            handle.write('config_version=5\n\n[application]\n\nconfig/name="weapon textures %s"\n\n'
                         '[rendering]\n\ntextures/vram_compression/import_etc2_astc=true\n' % tier)
    if os.path.exists(shipped + ".import"):
        with open(shipped + ".import") as handle:
            settings = handle.read()
        res_path = re.search(r'^source_file="([^"]+)"', settings, re.M).group(1)
        with open(target + ".import", "w") as handle:
            handle.write(lossy(import_text(settings, res_path, "res://" + rel)))


def lossy(settings):
    """VRAM compression stores the pixels once per platform format and made these packs 3 GB; lossy (WebP) is a
    fifteenth of that to download, at the price of uncompressed GPU memory while the tier is on."""
    settings = re.sub(r"^compress/mode=.*$", "compress/mode=1", settings, flags=re.M)
    return re.sub(r"^compress/lossy_quality=.*$", "compress/lossy_quality=0.9", settings, flags=re.M)


def main(argv):
    opts = {}
    args = []
    it = iter(argv)
    for a in it:
        if a.startswith("--"):
            opts[a[2:]] = next(it)
        else:
            args.append(a)
    pack, src_root, out_root = (os.path.abspath(a) for a in args)
    weapons = sorted((d for d in os.listdir(src_root) if os.path.isdir(os.path.join(src_root, d))), key=len, reverse=True)
    only = set(opts.get("only", "").split(",")) - {""}
    rows = ["file\tkind\tshipped\toriginal\tmatch\tcoverage\tultra\tfrom"]
    cache = {}
    textures = [(folder, f) for folder in ("models", "attachments")
                if os.path.isdir(os.path.join(pack, "assets", folder))
                for f in sorted(os.listdir(os.path.join(pack, "assets", folder)))]
    for folder, f in textures:
        if not f.lower().endswith((".jpg", ".png")):
            continue
        weapon = next((w for w in weapons if f.startswith(w + "_")), None)
        if weapon is None or (only and weapon not in only):
            continue
        path = os.path.join(pack, "assets", folder, f)
        s_im = rgb(path)
        kind = kind_of(f, s_im)
        if weapon not in cache:
            cache = {weapon: sources(os.path.join(src_root, weapon))}
        s_feat = features(highpass(arr(s_im)), kind)
        best = (0.0, None, 0)
        biggest = 0
        for cand in cache[weapon]:
            try:
                im = Image.open(cand)
                wh = im.size
            except OSError:
                continue
            biggest = max(biggest, max(wh))
            if abs(wh[0] / wh[1] - s_im.width / s_im.height) > 0.01 or max(wh) < max(s_im.size):
                continue
            d = arr(rgb(cand).resize(s_im.size, Image.LANCZOS))
            score = corr(s_feat, features(highpass(d), kind))
            # Of two originals that match as well, the larger one.
            if score > best[0] + 0.01 or (score > best[0] - 0.01 and max(wh) > best[2]):
                best = (max(score, best[0]), cand, max(wh))
        score, cand, side = best
        made, cover = 0, 0.0
        if cand is not None and score >= MATCH_MIN and min(side, CAP) > max(s_im.size):
            original = rgb(cand)
            d = arr(original.resize(s_im.size, Image.LANCZOS))
            gain, cover = gain_map(arr(s_im), d)
            if cover >= COVER_MIN:
                out = build(path, original, kind, gain)
                made = max(out.size)
                for tier in TIERS:
                    if tier == "very_high" and kind == "orm":
                        continue
                    write_tier(out, out_root, tier, path, "/".join((os.path.basename(pack), folder, f)))
        rows.append("\t".join(str(v) for v in (f, kind, max(s_im.size), side or biggest, "%.2f" % score, "%.2f" % cover,
                                                made or "-", os.path.relpath(cand, src_root) if cand else "-")))
        print(rows[-1], flush=True)
    if "report" in opts:
        with open(opts["report"], "w") as handle:
            handle.write("\n".join(rows) + "\n")


if __name__ == "__main__":
    main(sys.argv[1:])
