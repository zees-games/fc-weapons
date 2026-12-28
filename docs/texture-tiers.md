# Weapon texture tiers

`texture_quality` picks the tier; gs-fx `GSFxTextureTiers` swaps the files live (`addons/fc_weapons/art/aw_texture_tiers.gd`).

| Tier | Where | Holds | Made by |
|---|---|---|---|
| Low | `tiers/low/` | every map over 512 px, at 512 | `tools/texture_tiers.py <addon>` |
| Medium (shipped) | `assets/` | the textures at 1024 px at most | `tools/texture_tiers.py <addon>` |
| High (default setting) | pack `gamemann/fc-weapon-textures-high` | every map over 1024 px, at 2048 at most | `tools/texture_tiers.py --pack <out> <addon>...` |
| Very High | pack `gamemann/fc-weapon-textures-very-high` | every map of originals over 2048, at 3072 | `tools/texture_tiers.py --pack`, then `tools/source_detail_tiers.py` for sourced models |
| Ultra | pack `gamemann/fc-weapon-textures-ultra` | every map of originals over 2048, at up to 4096 | `tools/texture_tiers.py --pack`, then `tools/source_detail_tiers.py` for sourced models |

A model authored from a 4096 source therefore steps 512, 1024, 2048, 3072, 4096. Run `--pack` first: it replaces all three tier folders, and `source_detail_tiers.py` then adds its files to the same `<out>`.

The packs hold both weapon addons (`fc_weapons/` and `fc_weapons_ww2/` folders). The selected tier is downloaded,
and Very High and Ultra also download High: a map they have no file for is drawn from it. Nothing is upscaled from
the shipped file.

The full-size originals are in `originals/<addon>/` at the repo root, which Godot and the exports skip. To change a
texture, put the new full-size file under `assets/` and run `tools/texture_tiers.py <addon>`: it moves that file to
`originals/` and leaves the 1024 px one in `assets/`.

## How the higher files are made

`source_detail_tiers.py` keeps the shipped look (recolour, edge wear, finish) and adds the detail the original
holds above the shipped size: `bicubic(shipped) + gain * (original - upscale(downscale(original)))`. The original is
matched to the shipped file by content.

The own-work models (rifle, knife, grenades, launchers, rocket round, attachments) have no file above High. Their
shipped maps were finished after the bake (repaints, grid removal, wear), and a plain `tex_pipeline.sh` rebake at
twice the size did not line up with them (13 tried), so no detail could be transferred. Lifting them needs the bake and
every finishing pass redone together, and new shipped maps at every tier.

Sources go in one folder per weapon id. Credits and licences are in `CREDITS.md`.

## Publishing

`gamemann/fc-weapon-textures-high`, `-very-high` and `-ultra` 1.1.0 (1.4, 2.8 and 3.6 GiB for all platforms; one
platform downloads less) are on the prod CDN. The game asks for the id with the `gamemann/` owner prefix.

1. Build both addons into one out folder (`--pack`, then `source_detail_tiers.py`). Each `<out>/<tier>/` is a pack source project.
2. Publish each with gs-cloud's `tools/publish_pack.sh --source <out>/<tier> --id fc-weapon-textures-<tier> --version <new>`
   (`--dry-run` first; `--member-of 115`, the fc-weapons asset, so it gets no Workshop page of its own).
3. Set the new version in `PACKS` in `art/aw_texture_tiers.gd`.

Never republish a version: shipped builds stay pinned to the one they name. A replaced model gets new texture names, so
an older pack leaves it on Medium instead of drawing the old gun's maps on it.

Pack textures import VRAM compressed, with the same `.import` settings as their `assets` copies: the GPU takes the
stored blocks as they are, so a tier switch has nothing to decode or convert. A lossy import (`compress/mode=1`) is a
third of the High download but is unpacked and converted from RGB8 on the main thread for every texture, which froze
the game on each switch. A client downloads only its GPU's variant (s3tc/bptc or etc2/astc; gs-cloud
`GSCloudFile.is_unread_texture`). High measured on a GTX 1660 Ti (167 textures, Forward+):

| Import | Download (MB, zstd) | Video memory (MB) | Switch (s) | Worst frame, repeat switch (ms) |
|---|---|---|---|---|
| lossy | 95 | 3443 | 10.8 | 59 |
| Basis Universal, no RDO | 488 | 871 | 9.6 | 40 |
| VRAM, per platform | about 290 | 534 | 1.7 | 26 |

Very High and Ultra, on an RTX 2070 (129 and 181 textures). "Main thread" is the old loader, which drew one frame
for the whole switch; the rest are the threaded loader in gs-fx level 26:

| Tier, import, loader | Download per platform (MB, zstd) | Video memory (MB) | Switch first / repeat (s) | Worst frame first / repeat (ms) |
|---|---|---|---|---|
| very_high lossy, main thread | 181 | 9496 | 45 / 38 | 44980 / 38359 |
| very_high lossy | 181 | 9496 | 22 / 19 | 229 / 189 |
| very_high Basis | 1060 | 2374 | 23 / 23 | 40 / 30 |
| very_high Basis, RDO 2.0 | 712 | 2374 | 26 / 24 | 39 / 40 |
| very_high VRAM | about 770 | 1675 | 2.7 / 0.9 | 54 / 21 |
| ultra lossy, main thread | 248 | 12991 | 57 / 58 | 56507 / 58397 |
| ultra lossy | 248 | 12991 | 29 / 29 | 109 / 163 |
| ultra Basis | 1611 | 3248 | 43 / 38 | 51 / 42 |
| ultra VRAM | about 1000 | 2112 | 3.3 / 1.4 | 54 / 30 |

The 1.0.0 very_high and ultra packs were lossy; 1.1.0 ships VRAM.

## Audit

`python3 tools/texture_audit.py [--packs DIR] [--table FILE.tsv] addons/fc_weapons` lists, per model and map, the size and file the game draws at each tier, and exits 1 while any step is missing (same file as the tier below) or fake (bigger but with no detail of its own, such as an upscale). Roughness/metal maps and flat maps (one value, such as a black emissive) are judged on size and identity only. `--packs` takes a folder holding the built `high/`, `very_high/` and `ultra/` packs; build a fresh High with `texture_tiers.py --pack` first so new guns are counted. `texture-tiers-audit.tsv` is the last run, over both weapon repositories. It fails today, so no push hook runs it.
