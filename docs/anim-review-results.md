# Animation review: results, 2026-12-27

`tools/anim_review.sh` in game-fatal-contact, default clip list (idle, draw, holster, fire, ads, reload x2, melee, sprint, inspect, bolt), 30 fps, on a GPU box.
Not run here: walk, auto/alternate fire, throw, per-sight ADS and per-attachment clips (`--all`; run for m4a1, knife and pistol only).
68 of 74 weapons captured. fists, shiv, hatchet, mallet, pickaxe and spade are not in the weapon lab (`unknown weapon, skipped`).
Measured on fc-weapons 85ed4a57 and game 47878cc0, before the later own-gun-model changes (Mk 14 EBR, MCX Rattler, M7, SCAR-H, MRAD); re-run those guns.

| weapon | result | clips passed | failing clips by cause |
|---|---|---|---|
| fists | NOT RUN | 0 | |
| knife | FAIL | 5/7 | hand off grip (draw, holster); hand/arm jump (holster) |
| shiv | NOT RUN | 0 | |
| hatchet | NOT RUN | 0 | |
| mallet | NOT RUN | 0 | |
| pickaxe | NOT RUN | 0 | |
| spade | NOT RUN | 0 | |
| pistol | FAIL | 9/11 | gun held too far out (melee); hand/arm jump (holster) |
| revolver | FAIL | 6/10 | gun held too far out (melee); hand/arm jump (holster); no reload part motion (reload_empty, reload_tactical) |
| machine_pistol | FAIL | 7/10 | gun held too far out (melee); hand/arm jump (holster); no action cycle (fire); weapon jump (holster) |
| derringer | FAIL | 7/10 | hand/arm jump (holster); no reload part motion (reload_empty, reload_tactical) |
| smg | FAIL | 0/11 | gun held too far out (ads, bolt, draw, fire, holster, idle, inspect, melee, reload_empty, reload_tactical, sprint); hand off grip (draw, holster); hand/arm jump (draw) |
| carbine | FAIL | 9/11 | hand off grip (draw, holster); hand/arm jump (draw, holster) |
| rifle | FAIL | 8/11 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (draw) |
| bullpup | FAIL | 6/10 | forearm in gun (sprint); hand off grip (draw, holster); hand/arm jump (draw, holster); no action cycle (fire) |
| battle_rifle | FAIL | 6/10 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (draw); no action cycle (fire) |
| burst_rifle | FAIL | 9/11 | hand off grip (draw, holster); hand/arm jump (draw, holster) |
| shotgun | FAIL | 6/11 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (draw); no reload part motion (reload_empty, reload_tactical) |
| drum_shotgun | FAIL | 7/10 | hand off grip (draw, holster); hand/arm jump (draw); no action cycle (fire) |
| marksman | FAIL | 5/11 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (ads, bolt, draw, fire) |
| sniper | FAIL | 7/11 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (bolt, draw) |
| minigun | FAIL | 6/8 | hand off grip (draw, holster); hand/arm jump (draw) |
| launcher | FAIL | 5/9 | hand off grip (draw, holster); hand/arm jump (draw); muzzle in gun (fire); no reload part motion (reload_empty) |
| beamer | FAIL | 5/8 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (draw) |
| charge_rifle | FAIL | 7/10 | hand off grip (draw, holster); hand/arm jump (ads, draw) |
| frag | FAIL | 5/7 | hand off grip (draw, holster); hand/arm jump (holster) |
| sticky | FAIL | 5/7 | hand off grip (draw, holster); hand/arm jump (holster) |
| m4a1 | FAIL | 9/11 | hand off grip (draw, holster); hand/arm jump (draw, holster) |
| ak12 | FAIL | 7/11 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (draw); weapon jump (sprint) |
| hk416a5 | FAIL | 9/11 | hand off grip (draw, holster); hand/arm jump (draw, holster) |
| m7 | FAIL | 7/11 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (draw); stand-in art (idle) |
| aug_a3 | FAIL | 6/10 | forearm in gun (sprint); hand off grip (draw, holster); hand/arm jump (draw); no action cycle (fire) |
| famas_g2 | FAIL | 5/10 | forearm in gun (sprint); hand off grip (draw, holster); hand/arm jump (draw, holster); no action cycle (fire); stand-in art (idle) |
| mcx_rattler | FAIL | 8/11 | hand off grip (draw, holster); hand/arm jump (draw, holster); stand-in art (idle) |
| bren2 | FAIL | 7/11 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (draw); stand-in art (idle) |
| rfb | FAIL | 7/10 | hand off grip (draw, holster); hand/arm jump (draw, holster); no action cycle (fire) |
| m27 | FAIL | 7/11 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (draw); stand-in art (idle) |
| mp5a5 | FAIL | 0/11 | gun held too far out (ads, bolt, draw, fire, holster, idle, inspect, melee, reload_empty, reload_tactical, sprint); hand off grip (draw, holster); hand/arm jump (draw) |
| vector45 | FAIL | 9/11 | hand off grip (draw, holster); hand/arm jump (draw, holster) |
| p90 | FAIL | 9/11 | hand off grip (draw, holster); hand/arm jump (draw, holster) |
| mp7a2 | FAIL | 9/11 | hand off grip (draw, holster); hand/arm jump (draw, holster) |
| vityaz | FAIL | 8/11 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (draw, holster) |
| apc9k | FAIL | 7/11 | gun held too far out (inspect, melee); hand off grip (draw, holster); hand/arm jump (draw) |
| mpx | FAIL | 0/11 | gun held too far out (ads, bolt, draw, fire, holster, idle, inspect, melee, reload_empty, reload_tactical, sprint); hand off grip (draw, holster); hand/arm jump (draw); stand-in art (idle) |
| m17 | FAIL | 8/11 | gun held too far out (melee); hand/arm jump (holster); stand-in art (idle) |
| glock18c | FAIL | 8/11 | gun held too far out (melee); hand/arm jump (holster); stand-in art (idle) |
| five_seven | FAIL | 10/11 | hand/arm jump (holster) |
| mk23 | FAIL | 9/11 | gun held too far out (melee); hand/arm jump (holster) |
| desert_eagle | FAIL | 9/11 | gun held too far out (melee); hand/arm jump (holster) |
| rhino60 | FAIL | 8/10 | gun held too far out (melee); hand/arm jump (holster) |
| m1014 | FAIL | 3/10 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (draw); no action cycle (fire); no reload part motion (reload_empty, reload_tactical); stand-in art (idle) |
| m590a1 | FAIL | 5/11 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (draw); no reload part motion (reload_empty, reload_tactical); stand-in art (idle) |
| saiga12k | FAIL | 6/10 | hand off grip (draw, holster); hand/arm jump (draw, holster); no action cycle (fire); stand-in art (idle) |
| ksg | FAIL | 5/11 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (draw); no reload part motion (reload_empty, reload_tactical); stand-in art (idle) |
| m26_mass | FAIL | 5/11 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (draw, reload_tactical); no reload part motion (reload_empty, reload_tactical); stand-in art (idle) |
| axmc | FAIL | 6/11 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (bolt, draw); stand-in art (idle) |
| mrad | FAIL | 6/11 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (bolt, draw); stand-in art (idle) |
| m107a1 | FAIL | 5/10 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (draw); no action cycle (fire); stand-in art (idle) |
| dvl10 | FAIL | 5/11 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (bolt, draw, reload_empty); stand-in art (idle) |
| m2010 | FAIL | 6/11 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (bolt, draw); stand-in art (idle) |
| m249 | FAIL | 7/10 | hand off grip (draw, holster); hand/arm jump (draw); no reload part motion (reload_tactical) |
| m250 | FAIL | 5/10 | hand off grip (draw, holster); hand/arm jump (draw); no reload part motion (reload_empty, reload_tactical); stand-in art (idle) |
| pkp | FAIL | 7/10 | forearm in gun (melee); hand off grip (draw, holster); hand/arm jump (draw) |
| negev_ng7 | FAIL | 5/10 | hand off grip (draw, holster); hand/arm jump (draw); no reload part motion (reload_empty, reload_tactical); stand-in art (idle) |
| scar_h | FAIL | 5/10 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (draw); no action cycle (fire); stand-in art (idle) |
| g28 | FAIL | 8/11 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (draw) |
| mk14_ebr | FAIL | 5/10 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (draw); no action cycle (fire); stand-in art (idle) |
| vss | FAIL | 7/10 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (draw) |
| sr25 | FAIL | 4/10 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (ads, draw); no action cycle (fire); stand-in art (idle) |
| carl_gustaf | FAIL | 4/9 | hand off grip (draw, holster); hand/arm jump (draw); muzzle in gun (fire); no reload part motion (reload_empty); stand-in art (idle) |
| javelin | FAIL | 4/9 | hand off grip (draw, holster); hand/arm jump (draw); muzzle in gun (fire); no reload part motion (reload_empty); stand-in art (idle) |
| stinger | FAIL | 4/9 | hand off grip (draw, holster); hand/arm jump (draw); muzzle in gun (fire); no reload part motion (reload_empty); stand-in art (idle) |
| mgl_m32 | FAIL | 5/10 | gun held too far out (melee); hand off grip (draw, holster); hand/arm jump (draw); no reload part motion (reload_tactical); stand-in art (idle) |
| claymore | FAIL | 4/7 | hand off grip (draw, holster); hand/arm jump (holster); stand-in art (idle) |

Weapons: 0 PASS, 68 FAIL, 6 not run. Clips: 422 of 695 pass.

## Shared causes

| cause | state |
|---|---|
| rifles/SMGs had no `cycle_style` | fixed for 13 rows (d09136dc) |
| laser dot counted in the gun's box ("fills the view") | fixed in the game (ef833589) |
| hand off grip, finger/arm jumps on draw and holster | open (first-person arms lane) |
| gun held too far out in melee | open (arms lane to confirm) |
| stand-in weapon art and attachment models | open (modelling) |
| no action cycle: aug_a3, rfb (bolt node is the charging handle), others listed above | open (model bolt nodes) |
| no reload part motion: shotguns, revolver, launchers, LMGs | open |
