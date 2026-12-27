## Modern weapon recipe

How the M249 and PKP went from a downloaded source to a gun the game draws as itself. The bar is in the
plan `fc-weapons-new.md` ("Production bar"); a downloaded model that misses a point is detailed or remodelled.

### Steps

| # | Step | Tool |
| --- | --- | --- |
| 1 | Source (CC0, CC-BY, CC-BY-SA flagged, PD, MIT) in its own directory with `source.json`; record it in `licence.json`, `CREDITS.md` and the art credits row | `tools/fetch_modern_sources.py` |
| 2 | Build the GLB: scale, axes (muzzle -Z, grip at origin), moving parts as their own nodes | `blender -b -P tools/build_modern_heavy.py -- <recipe> <scene.gltf> <dir/id.glb> [px]` |
| 3 | Copy to `addons/fc_weapons/assets/models`, then add sights | `python3 tools/add_sights.py addons/fc_weapons/assets/models <id>` |
| 4 | Split texture tiers (originals keep the big ones, the pack ships Medium at most) | `python3 tools/texture_tiers.py addons/fc_weapons` |
| 5 | Art row in `aw_weapon_art.gd`, sockets in `art/aw_attachment_sockets.gd`, HUD icon | `tools/measure_sockets.gd`, `tools/render_icons.py` |
| 6 | Import, then the weapon self-test | `godot --headless --path . --import`, `res://examples/aw_selftest.tscn` |
| 7 | Look at it in first person on a GPU box, next to the best current gun of the class | `heavy -- bash tools/fp_shot.sh lmg <id>` |

### Pitfalls

| Pitfall | What to do |
| --- | --- |
| A deployed bipod makes the gun much taller and fails `aw_selftest_hip_tall` for the sniper class, because the median height moves | Fold it in the build (`fold_bipod`) and name the node `folded_bipod`. `add_sights.py` strips `bipod_*`, and the world model only folds a node named exactly `bipod` |
| `eject_port` is a fraction of the model bounds | Re-measure it after anything changes the bounds |
| A dark source reads black in the hand and in third person | Tint the texture in the build and keep the image name, or the extracted file and its original are orphaned |
| The builder's output path has no slash | It creates a directory named after the file; pass `out/id.glb` |
| EEVEE cannot render headless on the desktop box | Render in Godot on a GPU box |
| Import rewrites `.import` files of other guns and creates `.gd.uid` files | Check `git status` and put back everything that is not this gun |
| `tools/*.sh` are not executable | Run them with `bash` |
| Grip rays measure the wrong surface on skeleton stocks and pistol grips | Set `grip_socket` in the art row and check it in a render |
