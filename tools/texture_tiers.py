#!/usr/bin/env python3
"""Writes a weapon pack's smaller texture tiers: <addon>/tiers/<tier>/<rel> from <addon>/assets/<rel>.

    python3 tools/texture_tiers.py <addon dir> [low] [medium]

Downscales only: a texture already at or under a tier's size gets no file and the game uses the original.
Each file gets its source's import settings; a Godot import pass then completes the .import.
"""
import re
import sys
from pathlib import Path

from PIL import Image

SIZES = {"low": 512, "medium": 1024}


def import_text(source_import: str, res_path: str, tier_path: str) -> str:
    params = source_import.split("[params]", 1)[1]
    params = params.replace(res_path.rsplit("/", 1)[0] + "/", tier_path.rsplit("/", 1)[0] + "/")
    return (f'[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\n'
            f'source_file="{tier_path}"\n\n[params]{params}')


def main(argv: list[str]) -> int:
    if not argv or any(tier not in SIZES for tier in argv[1:]):
        print(__doc__)
        return 2
    addon = Path(argv[0]).resolve()
    tiers = argv[1:] or ["low"]
    written = {tier: 0 for tier in tiers}
    for source in sorted((addon / "assets").rglob("*")):
        rel = source.relative_to(addon / "assets")
        sidecar = Path(f"{source}.import")
        if source.suffix not in (".jpg", ".png") or rel.parts[0] == "icons" or not sidecar.exists():
            continue
        settings = sidecar.read_text()
        res_path = re.search(r'^source_file="([^"]+)"', settings, re.M).group(1)
        for tier in tiers:
            limit = SIZES[tier]
            with Image.open(source) as image:
                if max(image.size) <= limit:
                    continue
                scale = limit / max(image.size)
                size = (round(image.width * scale), round(image.height * scale))
                if image.mode not in ("RGB", "RGBA", "L", "LA"):
                    image = image.convert("RGBA")
                small = image.resize(size, Image.LANCZOS)
            out = addon / "tiers" / tier / rel
            out.parent.mkdir(parents=True, exist_ok=True)
            small.save(out, **({"quality": 92} if out.suffix == ".jpg" else {"optimize": True}))
            tier_path = res_path.replace("/assets/", f"/tiers/{tier}/", 1)
            Path(f"{out}.import").write_text(import_text(settings, res_path, tier_path))
            written[tier] += 1
    print(" ".join(f"{tier}: {count} files" for tier, count in written.items()))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
