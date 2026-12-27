# Weapon texture tiers

`texture_quality` picks the tier; gs-fx `GSFxTextureTiers` swaps the files live (`addons/fc_weapons/art/aw_texture_tiers.gd`).

| Tier | Where | Holds | Made by |
|---|---|---|---|
| Low | `tiers/low/` | every map over 512 px, at 512 | `tools/texture_tiers.py <addon>` |
| Medium (shipped) | `assets/` | the textures at 1024 px at most | `tools/texture_tiers.py <addon>` |
| High (default setting) | pack `gamemann/fc-weapon-textures-high` | the maps over 1024 px, at their High size | `tools/texture_tiers.py --pack <out> <addon>...` |
| Very High | pack `gamemann/fc-weapon-textures-very-high` | colour and normal maps with a larger original, up to 4096 | `tools/source_detail_tiers.py` |
| Ultra | pack `gamemann/fc-weapon-textures-ultra` | every map with a larger original, up to 4096 | `tools/source_detail_tiers.py` |

The packs hold both weapon addons (`fc_weapons/` and `fc_weapons_ww2/` folders). The selected tier is downloaded,
and Very High and Ultra also download High: a map they have no file for is drawn from it. Nothing is upscaled from
the shipped file.

The High originals are in `originals/<addon>/` at the repo root, which Godot and the exports skip. To change a
texture, put the new High file under `assets/` and run `tools/texture_tiers.py <addon>`: it moves the High file to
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

`gamemann/fc-weapon-textures-very-high` 1.0.0 (173 MiB) and `gamemann/fc-weapon-textures-ultra` 1.0.0 (237 MiB) are
on the prod CDN. The game asks for the id with the `gamemann/` owner prefix.

1. Build both addons into one out folder. Each `<out>/<tier>/` is a pack source project.
2. Publish each with gs-cloud's `tools/publish_pack.sh --source <out>/<tier> --id fc-weapon-textures-<tier> --version <new>`
   (`--dry-run` first; `--member-of 115`, the fc-weapons asset, so it gets no Workshop page of its own).
3. Set the new version in `PACKS` in `art/aw_texture_tiers.gd`.

Release order, while `gamemann/fc-weapon-textures-high` 1.0.0 is unpublished: publish it first, then release this
addon together with gs-fx at API level 26. With an older gs-fx, or without the pack, High players stay on Medium.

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

The published very_high and ultra 1.0.0 packs are still lossy; the next version of each gets VRAM from the tool,
which makes their downloads about four times larger.
