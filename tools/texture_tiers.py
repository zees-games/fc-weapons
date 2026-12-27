#!/usr/bin/env python3
"""A weapon pack's texture tiers. The base ships Medium (1024) in <addon>/assets; the High originals live in
<repo>/originals/<addon folder>/<rel>, which Godot and the publish skip.

    python3 tools/texture_tiers.py <addon dir>
    python3 tools/texture_tiers.py --pack <out dir> <addon dir>...

The first form is run after any texture or model change. A texture over 1024 px in assets (or embedded in a GLB) is a new
High: it moves to originals and assets and the GLB get its 1024 copy, so no reimport brings High back. It then writes
<addon>/tiers/low. Downscales only; assets keep their .import, and a Godot import pass completes the new ones.
--pack writes <out dir>/high, the fc-weapon-textures-high content pack source for gs-cloud's tools/publish_pack.sh:
every original, imported as its assets copy is (VRAM compressed, so the GPU takes it as stored: a lossy import is
unpacked and converted on every upload and stalls a tier switch). Name every weapon addon in one run. Needs PIL.
"""
import io
import json
import re
import shutil
import struct
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageStat

BASE_PX = 1024
LOW_PX = 512
# The longest side of each downloaded tier. An original above HIGH's is cut down per tier, so each step has detail the last lacks.
PACK_PX = {"high": 2048, "very_high": 3072, "ultra": 4096}
# Mean channel difference (of 255) above which an assets texture is no longer the copy of its original.
SAME = 8.0


def import_text(source_import: str, res_path: str, tier_path: str) -> str:
    params = source_import.split("[params]", 1)[1]
    params = params.replace(res_path.rsplit("/", 1)[0] + "/", tier_path.rsplit("/", 1)[0] + "/")
    return (f'[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\n'
            f'source_file="{tier_path}"\n\n[params]{params}')


def pack_project(folder: Path, tier: str) -> None:
    folder.mkdir(parents=True, exist_ok=True)
    project = folder / "project.godot"
    if not project.exists():
        project.write_text('config_version=5\n\n[application]\n\nconfig/name="weapon textures %s"\n\n'
                           '[rendering]\n\ntextures/vram_compression/import_etc2_astc=true\n' % tier)


def originals_of(addon: Path) -> Path:
    return addon.parent.parent / "originals" / addon.name


def shrink(data: bytes, limit: int, suffix: str) -> bytes | None:
    """The bytes scaled to [param limit] on the longest side, or None when they are no larger."""
    with Image.open(io.BytesIO(data)) as image:
        if max(image.size) <= limit:
            return None
        scale = limit / max(image.size)
        size = (round(image.width * scale), round(image.height * scale))
        if image.mode not in ("RGB", "RGBA", "L", "LA"):
            image = image.convert("RGBA")
        out = io.BytesIO()
        image.resize(size, Image.LANCZOS).save(out, **({"format": "JPEG", "quality": 92} if suffix == ".jpg"
                                                       else {"format": "PNG", "optimize": True}))
        return out.getvalue()


def copy_of(small: Path, original: Path) -> bool:
    with Image.open(small) as a, Image.open(original) as b:
        scale = min(1.0, BASE_PX / max(b.size))
        if a.size != (round(b.width * scale), round(b.height * scale)):
            return False
        difference = ImageChops.difference(a.convert("RGB"), b.convert("RGB").resize(a.size, Image.LANCZOS))
        return max(ImageStat.Stat(difference).mean) <= SAME


def read_glb(path: Path) -> tuple[dict, bytes]:
    data = path.read_bytes()
    length = struct.unpack("<I", data[12:16])[0]
    return json.loads(data[20:20 + length]), data[28 + length:]


def embedded(glb: Path, doc: dict, blob: bytes):
    """(bufferView index, the file Godot extracts it to, bytes) of each embedded image; the naming is the importer's."""
    seen = set()
    for i, image in enumerate(doc.get("images", [])):
        if "bufferView" not in image:
            continue
        view = doc["bufferViews"][image["bufferView"]]
        at = view.get("byteOffset", 0)
        stem = "%s_%s" % (glb.stem, image.get("name") or i)
        stem = re.sub(r'[:/\\?*"|%<>]', "_", stem)
        if stem in seen:
            stem += "_%d" % i
        seen.add(stem)
        suffix = ".jpg" if image.get("mimeType") == "image/jpeg" else ".png"
        yield image["bufferView"], glb.with_name(stem + suffix), blob[at:at + view["byteLength"]]


def write_glb(path: Path, doc: dict, blob: bytes, replaced: dict[int, bytes]) -> None:
    packed = bytearray()
    for index, view in enumerate(doc["bufferViews"]):
        at = view.get("byteOffset", 0)
        content = replaced.get(index, blob[at:at + view["byteLength"]])
        packed += b"\0" * (-len(packed) % 4)
        view["byteOffset"] = len(packed)
        view["byteLength"] = len(content)
        packed += content
    packed += b"\0" * (-len(packed) % 4)
    doc["buffers"][0]["byteLength"] = len(packed)
    head = json.dumps(doc, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(packed))
                     + struct.pack("<I4s", len(head), b"JSON") + head
                     + struct.pack("<I4s", len(packed), b"BIN\0") + bytes(packed))


def glbs(addon: Path):
    # The opt-in *_2k models are untracked and keep their size.
    return [p for p in sorted((addon / "assets").rglob("*.glb")) if not p.stem.endswith("_2k")]


def textures(addon: Path):
    for source in sorted((addon / "assets").rglob("*")):
        rel = source.relative_to(addon / "assets")
        if source.suffix in (".jpg", ".png") and rel.parts[0] != "icons" and not source.stem.endswith("_2k") \
                and Path(f"{source}.import").exists():
            yield source, rel


def build(addon: Path) -> None:
    originals = originals_of(addon)
    originals.mkdir(parents=True, exist_ok=True)
    (originals.parent / ".gdignore").touch()
    # A rebaked GLB holds the new High; the file beside it is still the old one until Godot reimports.
    for glb in glbs(addon):
        for _view, beside, data in embedded(glb, *read_glb(glb)):
            if beside.exists() and shrink(data, BASE_PX, beside.suffix) is not None:
                beside.write_bytes(data)
    moved = low = 0
    kept = set()
    for source, rel in textures(addon):
        original = originals / rel
        data = source.read_bytes()
        small = shrink(data, BASE_PX, source.suffix)
        if small is not None:
            original.parent.mkdir(parents=True, exist_ok=True)
            original.write_bytes(data)
            source.write_bytes(small)
            moved += 1
        # The exact shrink of its original is its copy: chroma subsampling moves a noisy data map further than SAME allows.
        elif original.exists() and data != shrink(original.read_bytes(), BASE_PX, source.suffix) and not copy_of(source, original):
            print(f"{rel}: replaced by a texture of {BASE_PX} px or less, dropping its original")
            original.unlink()
        if original.exists():
            kept.add(original)
        best = original if original.exists() else source
        out = addon / "tiers" / "low" / rel
        tiny = shrink(best.read_bytes(), LOW_PX, source.suffix)
        if tiny is None:
            continue
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_bytes(tiny)
        settings = Path(f"{source}.import").read_text()
        res_path = re.search(r'^source_file="([^"]+)"', settings, re.M).group(1)
        if not Path(f"{out}.import").exists():
            Path(f"{out}.import").write_text(import_text(settings, res_path, res_path.replace("/assets/", "/tiers/low/", 1)))
        low += 1
    for orphan in sorted(originals.rglob("*")):
        if orphan.is_file() and orphan not in kept:
            print(f"{orphan.relative_to(originals)}: no such texture in assets, removing")
            orphan.unlink()
    rewritten = 0
    for glb in glbs(addon):
        doc, blob = read_glb(glb)
        replaced = {}
        for view, beside, data in embedded(glb, doc, blob):
            small = shrink(data, BASE_PX, beside.suffix)
            if small is not None:
                replaced[view] = beside.read_bytes() if beside.exists() else small
        if replaced:
            write_glb(glb, doc, blob, replaced)
            rewritten += 1
    print(f"{addon.name}: {moved} textures moved to originals, {low} low files, {rewritten} GLBs rewritten")


def licence_rows(addon: Path, files: list[str]) -> list[dict]:
    """The pack's licence rows for [param files] (pack paths), from the repo's licence.json."""
    out = []
    prefix = f"addons/{addon.name}/assets/"
    for row in json.loads((addon.parent.parent / "licence.json").read_text()):
        paths = []
        for path in row["paths"]:
            if not path.startswith(prefix):
                continue
            path = f"{addon.name}/{path[len(prefix):]}"
            if any(f.startswith(path) for f in files):
                paths.append(path)
        if paths:
            out.append(dict(row, paths=paths))
    return out


def pack(out: Path, addons: list[Path]) -> None:
    for tier in PACK_PX:
        if (out / tier).exists():
            shutil.rmtree(out / tier)
        pack_project(out / tier, tier)
    rows = [{"paths": [""], "licence": "CC-BY-4.0", "title": "FC weapon textures",
             "author": "The model authors listed in the fc-weapons and fc-weapons-ww2 CREDITS.md",
             "url": "https://github.com/zees-games/fc-weapons/blob/main/CREDITS.md"}]
    totals = dict.fromkeys(PACK_PX, 0)
    counts = dict.fromkeys(PACK_PX, 0)
    for addon in addons:
        originals = originals_of(addon)
        files = []
        for original in sorted(originals.rglob("*")):
            if not original.is_file():
                continue
            rel = original.relative_to(originals)
            name = f"{addon.name}/{rel.as_posix()}"
            settings = (addon / "assets" / f"{rel}.import").read_text()
            res_path = re.search(r'^source_file="([^"]+)"', settings, re.M).group(1)
            data = original.read_bytes()
            with Image.open(io.BytesIO(data)) as image:
                side = max(image.size)
            for tier, limit in PACK_PX.items():
                # Above High, only a larger original has anything to add.
                if tier != "high" and side <= PACK_PX["high"]:
                    continue
                target = out / tier / name
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(shrink(data, limit, original.suffix.lower()) or data)
                Path(f"{target}.import").write_text(import_text(settings, res_path, "res://" + name))
                totals[tier] += target.stat().st_size
                counts[tier] += 1
            files.append(name)
        rows += licence_rows(addon, files)
    for tier in PACK_PX:
        (out / tier / "licence.json").write_text(json.dumps(rows, indent=2) + "\n")
        print(f"{out / tier}: {counts[tier]} textures, {totals[tier]} source bytes")


def main(argv: list[str]) -> int:
    out = None
    if argv[:1] == ["--pack"] and len(argv) > 2:
        out, argv = Path(argv[1]).resolve(), argv[2:]
    if not argv or (out is None and len(argv) != 1) or not all((Path(a) / "assets").is_dir() for a in argv):
        print(__doc__)
        return 2
    addons = [Path(a).resolve() for a in argv]
    if out is None:
        build(addons[0])
    else:
        pack(out, addons)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
