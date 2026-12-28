"""Audits the texture tiers of every weapon and attachment map and fails on a missing or fake tier.
Usage: python3 tools/texture_audit.py [--packs DIR] [--table FILE.tsv] addons/fc_weapons [addons/fc_weapons_ww2 ...]
DIR holds the built packs (high/, very_high/, ultra/); without it High is originals/ and Very High and Ultra are not checked.
A tier is missing when the game draws the same file as the tier below; fake when it is bigger or different but holds no detail of its
own (under FAKE_RMS grey levels at its own resolution in the 90th-percentile block, e.g. an upscale). A model with no map fails too.
Roughness/metal maps and flat maps (one value, e.g. a black emissive) are judged on size and identity only."""
import argparse
import hashlib
import sys
from pathlib import Path

import numpy as np
from PIL import Image

from texture_tiers import read_glb

TIERS = ("low", "medium", "high", "very_high", "ultra")
FAKE_RMS = 2.0
BLOCK = 32
FLAT_RANGE = 6  # grey levels between the 1st and 99th percentile
Image.MAX_IMAGE_PIXELS = None


def role_of(name):
    low = name.lower()
    if "normal" in low or "_nrm" in low:
        return "normal"
    if any(k in low for k in ("orm", "metal", "rough", "specular")):
        return "orm"
    return "color"


def numbered_roles(glb):
    """`<stem>_<image name>.<ext>` -> role, from the GLB's materials (extracted files with numeric names)."""
    doc, _ = read_glb(glb)
    roles = {}
    textures, images = doc.get("textures", []), doc.get("images", [])
    for mat in doc.get("materials", []):
        pbr = mat.get("pbrMetallicRoughness", {})
        for slot, role in ((pbr.get("baseColorTexture"), "color"), (pbr.get("metallicRoughnessTexture"), "orm"),
                           (mat.get("occlusionTexture"), "orm"), (mat.get("normalTexture"), "normal")):
            if slot:
                at = textures[slot["index"]].get("source", -1)
                if at >= 0:
                    name = images[at].get("name", str(at))
                    roles["%s_%s" % (glb.stem, name)] = role
                    roles["%s_%d" % (glb.stem, at)] = role
    return roles


def tier_files(addon, packs, rel):
    """The file the game draws at each tier, as (label, path); None for a tier that cannot be checked."""
    medium = ("assets", addon / "assets" / rel)
    low_file = addon / "tiers" / "low" / rel
    low = ("tiers/low", low_file) if low_file.exists() else medium
    original = addon.parent.parent / "originals" / addon.name / rel
    high = medium
    if packs and (packs / "high" / addon.name / rel).exists():
        high = ("pack high", packs / "high" / addon.name / rel)
    elif not packs and original.exists():
        high = ("originals", original)
    out = [low, medium, high]
    for tier in ("very_high", "ultra"):
        if not packs:
            out.append(None)
            continue
        path = packs / tier / addon.name / rel
        out.append(("pack " + tier, path) if path.exists() else high)
    return out


def own_detail(path, smaller):
    """90th-percentile block RMS of what [path] holds that [smaller]'s size cannot."""
    image = Image.open(path).convert("RGB")
    back = image.resize(smaller, Image.LANCZOS).resize(image.size, Image.BICUBIC)
    diff = np.asarray(image, np.float32) - np.asarray(back, np.float32)
    h, w = diff.shape[0] // BLOCK * BLOCK, diff.shape[1] // BLOCK * BLOCK
    if not h or not w:
        return float(np.sqrt((diff ** 2).mean()))
    blocks = (diff[:h, :w] ** 2).reshape(h // BLOCK, BLOCK, w // BLOCK, BLOCK, 3).mean(axis=(1, 3, 4))
    return float(np.sqrt(np.percentile(blocks, 90)))


def is_flat(path):
    """One value all over: it has no detail at any size, so none can be missing."""
    pixels = np.asarray(Image.open(path).convert("RGB")).reshape(-1, 3)
    low, high = np.percentile(pixels, (1, 99), axis=0)
    return float((high - low).max()) <= FLAT_RANGE


def audit_map(files, role):
    cells, faults, below = [], [], None
    for tier, found in zip(TIERS, files):
        if found is None:
            cells.append("not checked")
            continue
        label, path = found
        size = Image.open(path).size
        digest = hashlib.sha1(path.read_bytes()).digest()
        note = ""
        if below:
            if digest == below[1]:
                note = "MISSING"
            elif max(size) <= max(below[0]):
                note = "FAKE not bigger"
            else:
                rms = own_detail(path, below[0])
                # A roughness or metal map is flat by nature; only its size and identity are judged.
                if role != "orm" and rms < FAKE_RMS and not is_flat(path):
                    note = "FAKE upscale rms %.1f" % rms
                else:
                    note = "rms %.1f" % rms
        if note.startswith(("MISSING", "FAKE")):
            faults.append(tier)
        cells.append("%dx%d %s %s" % (size[0], size[1], label, note))
        below = (size, digest)
    return cells, faults


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("addons", nargs="+", type=Path)
    ap.add_argument("--packs", type=Path)
    ap.add_argument("--table", type=Path)
    args = ap.parse_args()
    rows, models, bad_models = [], 0, set()
    per_tier = dict.fromkeys(TIERS, 0)
    for addon in (a.resolve() for a in args.addons):
        assets = addon / "assets"
        glbs = sorted(list(assets.glob("models/*.glb")) + list(assets.glob("attachments/*.glb")))
        for glb in glbs:
            models += 1
            others = [g.stem for g in glbs if g.parent == glb.parent and len(g.stem) > len(glb.stem)]
            maps = [p for p in sorted(glb.parent.glob(glb.stem + "_*")) if p.suffix in (".jpg", ".png")
                    and not any(p.name.startswith(o + "_") for o in others) and Path(str(p) + ".import").exists()]
            if not maps:
                rows.append([addon.name, glb.stem, "-", "-"] + ["MISSING no map"] * len(TIERS))
                bad_models.add((addon.name, glb.stem))
                for tier in TIERS:
                    per_tier[tier] += 1
                continue
            roles = numbered_roles(glb)
            for path in maps:
                role = roles.get(path.stem, role_of(path.stem[len(glb.stem):]))
                cells, faults = audit_map(tier_files(addon, args.packs, path.relative_to(assets)), role)
                rows.append([addon.name, glb.stem, path.name, role] + cells)
                for tier in faults:
                    per_tier[tier] += 1
                    bad_models.add((addon.name, glb.stem))
    if args.table:
        lines = ["\t".join(("addon", "model", "map", "role") + TIERS)] + ["\t".join(r) for r in rows]
        args.table.write_text("\n".join(lines) + "\n")
    print("maps and mapless models: %d, models: %d, models with a fault: %d" % (len(rows), models, len(bad_models)))
    print("faults per tier: " + ", ".join("%s %d" % item for item in per_tier.items()))
    return 1 if bad_models else 0


if __name__ == "__main__":
    sys.exit(main())
