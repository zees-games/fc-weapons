<p align="right"><a href="../README.md">← Back to README</a></p>

# Weapon animation review

One data-driven harness plays every animation of every weapon, old and new, in first person and as others see it, on the real client. There are no per-weapon scenes to write: the list is built from the weapon catalogue and the attachment catalogue, so a new weapon or attachment is covered when its row lands. The harness lives in the game (`tools/anim_review.gd`, `tools/anim_review_all.gd`, `tools/anim_review.sh`), because it drives the game's own player, view model and body; the loop, the judge and the metrics are in the game's `docs/anim-review.md`.

## Run it

From a game checkout or a worktree under `~/wt`, as the `gamedev` user:

    bash tools/anim_review.sh . m4a1,frag --all

| Argument | Meaning |
| --- | --- |
| `<weapon[,weapon]|all>` | Catalogue ids; `all` is every weapon and takes many hours. |
| `--all` | Every clip below. Without it only the short default list runs. |
| `--anim a,b` | Only these clips; `sights` expands to one ADS clip per sight, `fits` to one clip per attachment slot. |
| `--fit mount=att,...` | Attachments fitted on every clip of the run. |
| `--fps`, `--frames` | Capture rate (default 60) and the per-frame table for every clip. |
| `--soft` | Software rendering on the local machine. The default refuses it, so a pass is always a real GPU. |

The capture goes to a GPU box (staging or staging02) through the shared router, stops at its time limit, and quits on the first script error or when no new frame arrives for two minutes. It does not use the owner's station: the router only targets the staging boxes, and a run there must never take focus.

## Clips

| Clip | What is played |
| --- | --- |
| `idle`, `walk`, `sprint` | Standing, walking with sway, sprinting. |
| `draw`, `holster`, `inspect` | A real weapon switch and the inspect action. |
| `ads` | Aim in, hold, aim out on the weapon's own sights. |
| `sight_<mount>_<attachment>_ads` | The same for every sight the weapon accepts, canted sights included. |
| `single_fire`, `auto_fire`, `bolt` | One shot, held fire, and the action cycle. A mode the weapon lacks is N/A. |
| `reload_tactical`, `reload_empty` | Both reloads. |
| `alt_fire`, `melee`, `throw` | Alternate fire (the fire-mode key; an under-barrel weapon reports MISSING because the game has no alternate fire for it), melee, and throwing or placing grenades and the claymore. |
| `fit_<mount>_<attachment>_idle` | One attachment per slot, drawn on the gun. |

Third person is not a separate list: every clip is filmed from the player's camera, from behind and to the right, and from the opponent's eye.

## Output

`screenshots/anim_review/report.md` has one row per weapon and clip: PASS, FAIL (with the metric and frame), N/A (the weapon has no such thing) or MISSING (it should exist and does not). `<weapon>/` holds a contact sheet per view and clip, a side-by-side `.mp4` and the per-frame numbers.

| Failure | Meaning |
| --- | --- |
| missing animation | Nothing moved during a clip that must move. |
| hand off grip, forearm inside weapon, near plane | Hands or arms wrong for this model. |
| reload part not moving | No part of the gun or skeleton moved in a reload. |
| no muzzle flash, no casing | The shot drew none although the weapon's class has one. |
| stand-in art | A new weapon or attachment still drawn with another one's model. |
| attachment not drawn | The attachment is fitted but the gun looks the same. |

A pass is a filter, not a verdict. Judge the clips with a fresh visual judge (the game's `docs/anim-review.md`, step 3) before a Nightly `review` item or `weapon-prod-gate-1` counts the weapon as done.
