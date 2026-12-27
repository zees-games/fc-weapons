# Weapon texture tiers

`texture_quality` picks the tier; gs-fx `GSFxTextureTiers` swaps the files live (`addons/fc_weapons/art/aw_texture_tiers.gd`).

| Tier | Where | Holds | Made by |
|---|---|---|---|
| Low | `tiers/low/` | every map over 512 px, at 512 | `tools/texture_tiers.py <addon> low` |
| Medium (web default) | `tiers/medium/` | every map over 1024 px, at 1024 | `tools/texture_tiers.py <addon> medium` |
| High | `assets/` | the shipped textures | |
| Very High | pack `gamemann/fc-weapon-textures-very-high` | colour and normal maps with a larger original, up to 4096 | `tools/source_detail_tiers.py` |
| Ultra | pack `gamemann/fc-weapon-textures-ultra` | every map with a larger original, up to 4096 | `tools/source_detail_tiers.py` |

Both packs hold both weapon addons (`fc_weapons/` and `fc_weapons_ww2/` folders). Only the selected tier is
downloaded. A map with no larger original has no file and stays on High; nothing is upscaled from the shipped file.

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

The packs import lossy (`compress/mode=1`, quality 0.9) to keep the download small. The GPU then holds them
uncompressed, about 89 MB for one 4096 map with mipmaps, while Very High or Ultra is selected.

## Slimming the base web download (not done)

`assets/` still holds High, and `tiers/medium/` adds to the base until this is done. The order matters:

1. Publish a `fc-weapon-textures-high` pack (the current `assets/` textures) and add it to `PACKS`.
2. Only then, in one change: replace the `assets/` textures with the `tiers/medium/` files, remove `tiers/medium/`,
   set gs-fx `base_tier` to `medium`, and release. Doing this before step 1 leaves High players on Medium.
3. Keep the High originals in the repo or a source store; the tools read them.
