![FC Weapons banner](https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/banner.png)

Seventy-four weapons for [Fatal Contact](https://github.com/zees-games/game-fatal-contact) (FC): 27 core weapons, from a knife to a minigun, a rail rifle and five kinds of grenade, plus 47 [modern weapons](#modern-weapons). Every number below is a default read straight from the pack's data that a game or server can change without touching the pack.

### In GameSpice and Fatal Contact

- **[GameSpice](https://gamespice.net)**: the pack is published to the Workshop as `gamemann/fc-weapons`. Fatal Contact servers load it through the pack overlay, so players get it with the server and there is nothing to install. Other games and servers add it to their pack list to get the same weapons.
- **Fatal Contact:** FC requires this pack and loads it by default. Its weapons fill the melee, sidearm, primary, heavy and thrown slots, and server owners retune them in `cfg/addons/fc_weapons/weapon/<id>.yml`.
- **Your own Godot game:** link or copy `addons/fc_weapons` beside gs-weapon and use the code in [Using it](#using-it).

The pack holds the weapon definitions (stats, ammunition, reloads, view and aim holds), 3D models, sounds and the runtime that draws and fires them in first and third person.

Models are CC0 and CC BY assets, baked to one contract: origin at the grip, muzzle toward -Z, metres. The code is MIT. See [CREDITS.md](CREDITS.md) for every asset and its licence.

Pack id: `gamemann/fc-weapons`. The addon directory is `addons/fc_weapons` and its classes start with `Aw`.

<!-- gen_readme:summary -->
| | Weapon | Class | Damage | Fire rate |
| --- | --- | --- | --- | --- |
| <a href="#knife"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/knife_thumb.webp" width="160" alt="Knife"></a> | [Knife](#knife) | Melee | 45 | one swing every 0.41 s |
| <a href="#pistol"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/pistol_thumb.webp" width="160" alt="Pistol"></a> | [Pistol](#pistol) | Pistol | 20 | one shot every 0.16 s |
| <a href="#revolver"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/revolver_thumb.webp" width="160" alt="Revolver"></a> | [Revolver](#revolver) | Pistol | 45 | one shot every 0.41 s |
| <a href="#machine-pistol"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/machine_pistol_thumb.webp" width="160" alt="Machine Pistol"></a> | [Machine Pistol](#machine-pistol) | Pistol | 13 | 960 rpm |
| <a href="#derringer"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/derringer_thumb.webp" width="160" alt="Derringer"></a> | [Derringer](#derringer) | Pistol | 62 | one shot every 0.67 s |
| <a href="#smg"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/smg_thumb.webp" width="160" alt="SMG"></a> | [SMG](#smg) | SMG | 16 | 768 rpm |
| <a href="#carbine"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/carbine_thumb.webp" width="160" alt="Carbine"></a> | [Carbine](#carbine) | Assault rifle | 21 | 640 rpm |
| <a href="#assault-rifle"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/rifle_thumb.webp" width="160" alt="Assault Rifle"></a> | [Assault Rifle](#assault-rifle) | Assault rifle | 23 | 640 rpm |
| <a href="#bullpup"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/bullpup_thumb.webp" width="160" alt="Bullpup"></a> | [Bullpup](#bullpup) | Assault rifle | 20 | 768 rpm |
| <a href="#battle-rifle"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/battle_rifle_thumb.webp" width="160" alt="Battle Rifle"></a> | [Battle Rifle](#battle-rifle) | Battle rifle | 36 | one shot every 0.2 s |
| <a href="#burst-rifle"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/burst_rifle_thumb.webp" width="160" alt="Burst Rifle"></a> | [Burst Rifle](#burst-rifle) | Burst rifle | 24 | one shot every 0.25 s |
| <a href="#shotgun"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/shotgun_thumb.webp" width="160" alt="Shotgun"></a> | [Shotgun](#shotgun) | Shotgun | 12 x 9 | one shot every 0.8 s |
| <a href="#drum-shotgun"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/drum_shotgun_thumb.webp" width="160" alt="Drum Shotgun"></a> | [Drum Shotgun](#drum-shotgun) | Shotgun | 8 x 7 | one shot every 0.31 s |
| <a href="#marksman-rifle"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/marksman_thumb.webp" width="160" alt="Marksman Rifle"></a> | [Marksman Rifle](#marksman-rifle) | Marksman rifle | 58 | one shot every 1 s |
| <a href="#light-machine-gun"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/lmg_thumb.webp" width="160" alt="Light Machine Gun"></a> | [Light Machine Gun](#light-machine-gun) | LMG | 21 | 768 rpm |
| <a href="#sniper-rifle"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/sniper_thumb.webp" width="160" alt="Sniper Rifle"></a> | [Sniper Rifle](#sniper-rifle) | Sniper rifle | 118 | one shot every 1.33 s |
| <a href="#minigun"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/minigun_thumb.webp" width="160" alt="Minigun"></a> | [Minigun](#minigun) | Heavy | 11 | 1280 rpm |
| <a href="#rocket-launcher"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/launcher_thumb.webp" width="160" alt="Rocket Launcher"></a> | [Rocket Launcher](#rocket-launcher) | Launcher | 32 | one shot every 0.86 s |
| <a href="#quad-rocket-launcher"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/quad_launcher_thumb.webp" width="160" alt="Quad Rocket Launcher"></a> | [Quad Rocket Launcher](#quad-rocket-launcher) | Launcher | 24 | one shot every 0.25 s |
| <a href="#grenade-launcher"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/grenade_launcher_thumb.webp" width="160" alt="Grenade Launcher"></a> | [Grenade Launcher](#grenade-launcher) | Launcher | 20 | one shot every 0.67 s |
| <a href="#plasma-beamer"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/beamer_thumb.webp" width="160" alt="Plasma Beamer"></a> | [Plasma Beamer](#plasma-beamer) | Energy | 9 | 960 rpm |
| <a href="#rail-rifle"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/charge_rifle_thumb.webp" width="160" alt="Rail Rifle"></a> | [Rail Rifle](#rail-rifle) | Energy | 105 | one shot every 0.67 s |
| <a href="#frag-grenade"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/frag_thumb.webp" width="160" alt="Frag Grenade"></a> | [Frag Grenade](#frag-grenade) | Grenade | 130 splash | one throw every 1 s |
| <a href="#sticky-grenade"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/sticky_thumb.webp" width="160" alt="Sticky Grenade"></a> | [Sticky Grenade](#sticky-grenade) | Grenade | 135 splash | one throw every 1 s |
| <a href="#flashbang"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/flash_thumb.webp" width="160" alt="Flashbang"></a> | [Flashbang](#flashbang) | Grenade | - | one throw every 1 s |
| <a href="#smoke-grenade"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/smoke_thumb.webp" width="160" alt="Smoke Grenade"></a> | [Smoke Grenade](#smoke-grenade) | Grenade | - | one throw every 1 s |
| <a href="#incendiary-grenade"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/incendiary_thumb.webp" width="160" alt="Incendiary Grenade"></a> | [Incendiary Grenade](#incendiary-grenade) | Grenade | 25 splash | one throw every 1 s |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*
<!-- /gen_readme:summary -->

## Download / Getting started

This is a content pack for a GameSpice game, not a standalone download. Install [Godot 4.7](https://godotengine.org/download), then let [gs-bootstrap](https://github.com/gamespice-platform/bootstrap) clone the game and link this pack into it:

```bash
git clone https://github.com/gamespice-platform/bootstrap.git
cd bootstrap
./bootstrap.sh
```

The large content files are not in git: `./fetch-content.sh` here (or bootstrap) fetches them as pinned in `content.lock.json`.

A ready-to-play bundle is not available yet; it is planned with the games' next release.

## What's in it

| What | Count | Which |
| --- | --- | --- |
| Core weapons (`weapons/*.tres`) | 27 | [The weapons](#the-weapons) |
| Modern weapons | 47 | [Modern weapons](#modern-weapons) |
| Attachments | 46 | [Attachments](#attachments): optics, muzzles, barrels, grips, lasers, lights, magazines, stocks, ammo types |

## Using it

FC requires this pack. It registers the weapons under plain ids (`rifle`) and runs them on this pack's runtime. A game that mixes several weapon packs (zombie-zone, Playlot) calls `weapon_defs()`, `art_rows()` and `spawn_entries()` on `AwSpawnProvider` and gets ids with an `aw_` prefix. `role_art()` dresses a game's own weapons by role.

Link `addons/fc_weapons` into your project, or let `gs-bootstrap` do it. The current API level is 114 (see `addons/fc_weapons/fc_weapons_api.gd`, which also lists what each level added). It needs gs-weapon API 91 or newer (`AwWeaponRig.setup()` fails with a message on an older one). gs-weapon runs hitscan only in [gs-sim](https://github.com/gamespice-platform/sim), GameSpice's native extension, so a game needs it too.

## Weapons

The core weapons by slot.

| Slot | Weapons |
| --- | --- |
| 1 melee | `knife` |
| 2 sidearm | `pistol`, `revolver`, `machine_pistol`, `derringer` |
| 3 primary | `smg`, `carbine`, `rifle`, `bullpup`, `battle_rifle`, `burst_rifle`, `shotgun`, `drum_shotgun`, `marksman`, `lmg` |
| 4 heavy | `sniper`, `minigun`, `launcher`, `quad_launcher`, `grenade_launcher`, `beamer`, `charge_rifle` |
| 5 thrown | `frag`, `sticky`, plus `flash`, `smoke` and `incendiary` utility grenades |

Models for ammo boxes, extra grenades and rounds also ship, for a game's pickups and effects.

## Settings

Every stat of every weapon is tunable in `cfg/addons/fc_weapons/weapon/<id>.yml` (through gs-weapon's `GSWeaponProfiles`). Nothing is fixed in code: set a value in the file to change it.

Bullet flight (`muzzle_velocity`, drag, drop, falloff, penetration, tracers) comes from `content/aw_ballistics.gd`, for this pack's guns and any other registered pack's. It applies only with `sv_ballistics_enabled` on; the rail rifle stays instant.

| Setting | What it does |
| --- | --- |
| `fire_modes` | Fire modes of a weapon. The first entry is the starting mode. Automatic guns also fire semi. SMGs, carbines and rifles also burst. |
| `sv_grenade_*` cvars | Grenade flight, bounce, stick and fuse rules (`GSGrenadeRules`) |

The host binds `GSWeaponCommand.BUTTON_FIRE_MODE` to switch modes.

## What is in the pack

| Path | Contents |
| --- | --- |
| `addons/fc_weapons/aw_weapon_pack.gd` | `AwWeaponPack`, the weapon definitions |
| `addons/fc_weapons/aw_weapon_art.gd` | `AwWeaponArt`, the only file that names a model |
| `addons/fc_weapons/spawn_provider.gd` | `AwSpawnProvider`, the contract a game uses |
| `addons/fc_weapons/assets/` | Models (`models/`), attachment models, per-gun sounds |
| `weapons/*.tres` | Weapon resources |
| `groups.json` | Download groups, one per weapon (`weapon-<id>`) |
| `tools/` | Baking and measuring scripts (Blender models, sight points, attachments) |
| `examples/aw_selftest.tscn` | The headless test suite |
| `examples/aw_selftest_ads.tscn` | Checks motion down the sights and through a scope |
| `examples/aw_selftest_flash_light.tscn` | Checks the first-person flash light sits in the fire, off a pistol's slide |
| `examples/aw_selftest_attach_visible.tscn` | Checks every gun x attachment is drawn in first and third person, seated on the gun with no piece adrift, every socket on the gun's surface, red dots show a lit dot, and every mount seen on a gun's model offers a part |
| `examples/aw_selftest_attach_reload.tscn` | Steps every gun x attachment through its reload and measures the gap under each fitted part in every phase (at most 4 mm), also when a feed cover opens |

## Features for a host game

- **Grenades and utility zones.** `GSUtilityZones` runs flash, smoke and incendiary grenades. The game calls `detonate(grenade, def)` when one goes off and `tick(delta)` once per game tick, and supplies its combat rules (`victims`, `los`, `damage`) so friendly fire and armour stay its own. On the client `AwGrenadeFx` plays the effects. Needs gs-fx.
- **Attachments.** 46 parts (`att_<id>`), from red dots to drum magazines and 40 mm rounds. Each gun offers the parts that fit the mounts its model has (`AwAttachmentSockets`); a `mounts:` list in a gun's cfg file overrides them. The server checks a fitting with `validate_fitting`.
- **Sounds.** Each gun has its own layered shot sound in `assets/sounds/`. Other sounds (reload, dry click, equip) come from gs-audio's stock by sound class (`AwSpawnProvider.sound_classes()`).
- **Inspect and holster.** `AwViewModel.inspect()` plays a look-over of the gun. It moves only the view, never the shot or the net.
- **Knife throw and sprint.** Each frame the game passes the throw meter to `AwViewModel.on_windup(charge)` (gs-weapon's `charge_of`: 0 to 1 while winding up, below 0 when not); the hand draws back past the ear and the throw releases from there. A blade pumps with the stride on a sprint; arms that show the free hand read `AwViewModel.run_amount()` and `run_phase()` to pump it.
- **Effects pool.** `AwFxPool` builds shot effects ahead of time under a loading cover, so the first remote shot does not stall a tick. An empty pool is not an error.
- **Download groups.** A web shell sets `GSCloudAddonSet.groups` to `AwWeaponGroups.groups_for(ids)` for the weapons its loadout can hand out. List every weapon a player can receive, because a deferred group cannot be added at runtime.
- **Builds without models.** A build that leaves `assets/` out (the web shell) can draw models from a mounted pack: call `AwModelCache.add_fallback_root(...)` after mounting and `remove_fallback_root` when leaving. Until then each weapon still fires and is drawn invisible, with one warning per model.

## Tests

Open `examples/aw_selftest.tscn` headless in Godot for the main suite, and `examples/aw_selftest_ads.tscn` for the aiming checks. Fatal Contact's own test run covers them too.

<!-- gen_readme:weapons -->
## The weapons

### Knife

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/knife.webp" width="1280" alt="Knife, studio render">

**Melee** `knife`. Always in hand and always ready. A quick stab with a short reach that rewards getting behind someone.

| Default | |
| --- | --- |
| Damage | 45 (strike) |
| Fire rate | one swing every 0.41 s |
| Fire modes | semi |
| Reach | 1.9 m |
| Swing arc | 24 deg |
| Draw time | 0.16 s |
| Weight | 0.4 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Pistol

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/pistol.webp" width="1280" alt="Pistol, studio render">

**Pistol** `pistol`. The dependable sidearm. Accurate, quick to draw and fast to reload, with enough rounds to finish what the main gun started.

| Default | |
| --- | --- |
| Damage | 20 (dart) |
| Fire rate | one shot every 0.16 s |
| Fire modes | semi |
| Magazine | 15 + 60 reserve |
| Reload | 1.59 s |
| Spread | 0.35 deg standing, 1.5 moving, 0.5 crouched, 4 airborne |
| Bloom | +0.3 deg per shot, up to 2.6 |
| Recoil | 0.5 deg up, 0.15 deg side |
| Range | 120 m |
| Draw time | 0.22 s |
| Weight | 1 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Revolver

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/revolver.webp" width="1280" alt="Revolver, studio render">

**Pistol** `revolver`. Six heavy rounds and a stiff kick. Two clean hits drop most targets, so every trigger pull counts.

| Default | |
| --- | --- |
| Damage | 45 (dart) |
| Fire rate | one shot every 0.41 s |
| Fire modes | semi |
| Magazine | 6 + 36 reserve |
| Reload | 2.41 s |
| Spread | 0.2 deg standing, 2 moving, 0.3 crouched, 5 airborne |
| Bloom | +1.2 deg per shot, up to 4 |
| Recoil | 2.2 deg up, 0.3 deg side |
| Range | 140 m |
| Draw time | 0.3 s |
| Weight | 1.2 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Machine Pistol

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/machine_pistol.webp" width="1280" alt="Machine Pistol, studio render">

**Pistol** `machine_pistol`. A pocket bullet hose. The fastest cyclic rate in the pack outside the minigun, with burst and semi for when spraying is not the answer.

| Default | |
| --- | --- |
| Damage | 13 (dart) |
| Fire rate | 960 rpm |
| Fire modes | auto, semi, burst |
| Burst | 3 rounds |
| Magazine | 25 + 100 reserve |
| Reload | 1.91 s |
| Spread | 0.9 deg standing, 3.2 moving, 0.7 crouched, 6 airborne |
| Bloom | +0.32 deg per shot, up to 5.5 |
| Recoil | 0.3 deg up, 0.18 deg side |
| Range | 70 m |
| Draw time | 0.25 s |
| Weight | 1.4 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Derringer

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/derringer.webp" width="1280" alt="Derringer, studio render">

**Pistol** `derringer`. Two barrels, two shots, big damage at arm's length. A last-ditch backup that wins a corner fight and little else.

| Default | |
| --- | --- |
| Damage | 62 (dart) |
| Fire rate | one shot every 0.67 s |
| Fire modes | semi |
| Magazine | 2 + 12 reserve |
| Reload | 2 s |
| Spread | 2.2 deg standing, 5 moving, 2 crouched, 6 airborne |
| Recoil | 3.2 deg up, 0.2 deg side |
| Range | 18 m |
| Draw time | 0.19 s |
| Weight | 0.5 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### SMG

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/smg.webp" width="1280" alt="SMG, studio render">

**SMG** `smg`. Light, fast and steady on the move. The pick for clearing rooms and running between them.

| Default | |
| --- | --- |
| Damage | 16 (dart) |
| Fire rate | 768 rpm |
| Fire modes | auto, semi, burst |
| Burst | 3 rounds |
| Magazine | 30 + 120 reserve |
| Reload | 1.8 s |
| Spread | 0.7 deg standing, 2.4 moving, 0.6 crouched, 5 airborne |
| Bloom | +0.26 deg per shot, up to 4.5 |
| Recoil | 0.26 deg up, 0.14 deg side |
| Range | 80 m |
| Draw time | 0.27 s |
| Weight | 2.8 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Carbine

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/carbine.webp" width="1280" alt="Carbine, studio render">

**Assault rifle** `carbine`. A short rifle that handles like an SMG and still reaches across a map. Auto, semi and burst.

| Default | |
| --- | --- |
| Damage | 21 (dart) |
| Fire rate | 640 rpm |
| Fire modes | auto, semi, burst |
| Burst | 3 rounds |
| Magazine | 24 + 96 reserve |
| Reload | 2 s |
| Spread | 0.5 deg standing, 2.1 moving, 0.55 crouched, 4.5 airborne |
| Bloom | +0.28 deg per shot, up to 4.2 |
| Recoil | 0.34 deg up, 0.14 deg side |
| Range | 140 m |
| Draw time | 0.3 s |
| Weight | 3.4 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Assault Rifle

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/rifle.webp" width="1280" alt="Assault Rifle, studio render">

**Assault rifle** `rifle`. The all-rounder. A full 30-round magazine, a clean recoil pattern and the range to hold a long lane.

| Default | |
| --- | --- |
| Damage | 23 (dart) |
| Fire rate | 640 rpm |
| Fire modes | auto, semi, burst |
| Burst | 3 rounds |
| Magazine | 30 + 120 reserve |
| Reload | 2.2 s |
| Spread | 0.45 deg standing, 2.2 moving, 0.5 crouched, 4.8 airborne |
| Bloom | +0.27 deg per shot, up to 4.6 |
| Recoil | 0.36 deg up, 0.15 deg side |
| Range | 180 m |
| Draw time | 0.31 s |
| Weight | 3.8 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Bullpup

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/bullpup.webp" width="1280" alt="Bullpup, studio render">

**Assault rifle** `bullpup`. A compact bullpup with an SMG's fire rate and a rifle's magazine. Tight up close, controllable at range.

| Default | |
| --- | --- |
| Damage | 20 (dart) |
| Fire rate | 768 rpm |
| Fire modes | auto, semi, burst |
| Burst | 3 rounds |
| Magazine | 32 + 128 reserve |
| Reload | 2.41 s |
| Spread | 0.5 deg standing, 1 moving, 0.45 crouched, 3.4 airborne |
| Bloom | +0.3 deg per shot, up to 4 |
| Recoil | 0.32 deg up, 0.2 deg side |
| Range | 150 m |
| Draw time | 0.34 s |
| Weight | 4.2 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Battle Rifle

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/battle_rifle.webp" width="1280" alt="Battle Rifle, studio render">

**Battle rifle** `battle_rifle`. Semi-automatic and hard hitting. Three hits finish most targets, and it holds its accuracy out to 200 m.

| Default | |
| --- | --- |
| Damage | 36 (dart) |
| Fire rate | one shot every 0.2 s |
| Fire modes | semi |
| Magazine | 20 + 80 reserve |
| Reload | 2.3 s |
| Spread | 0.25 deg standing, 2.6 moving, 0.4 crouched, 5 airborne |
| Bloom | +0.7 deg per shot, up to 4 |
| Recoil | 1.1 deg up, 0.2 deg side |
| Range | 200 m |
| Draw time | 0.36 s |
| Weight | 4.4 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Burst Rifle

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/burst_rifle.webp" width="1280" alt="Burst Rifle, studio render">

**Burst rifle** `burst_rifle`. Three-round bursts by default, with light recoil that keeps the whole burst on target at mid range.

| Default | |
| --- | --- |
| Damage | 24 (dart) |
| Fire rate | one shot every 0.25 s |
| Fire modes | burst, semi, auto |
| Burst | 3 rounds |
| Magazine | 30 + 90 reserve |
| Reload | 2.09 s |
| Spread | 0.3 deg standing, 1.8 moving, 4.5 airborne |
| Bloom | +0.2 deg per shot, up to 2 |
| Recoil | 0.55 deg up, 0.12 deg side |
| Range | 160 m |
| Draw time | 0.3 s |
| Weight | 3.6 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Shotgun

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/shotgun.webp" width="1280" alt="Shotgun, studio render">

**Shotgun** `shotgun`. A pump gun loaded a shell at a time. Nine pellets at close range end most arguments in one shot.

| Default | |
| --- | --- |
| Damage | 12 x 9 pellets (dart) |
| Fire rate | one shot every 0.8 s |
| Fire modes | semi |
| Magazine | 8 + 32 reserve |
| Reload | 0.42 s per round |
| Spread | 4.2 deg standing, 0.5 moving, 4.2 airborne |
| Recoil | 2.4 deg up, 0.2 deg side |
| Range | 26 m |
| Draw time | 0.38 s |
| Weight | 3.6 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Drum Shotgun

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/drum_shotgun.webp" width="1280" alt="Drum Shotgun, studio render">

**Shotgun** `drum_shotgun`. A fully automatic shotgun with a 20-round drum. Devastating in a doorway, slow to reload once it runs dry.

| Default | |
| --- | --- |
| Damage | 8 x 7 pellets (dart) |
| Fire rate | one shot every 0.31 s |
| Fire modes | auto, semi |
| Magazine | 20 + 40 reserve |
| Reload | 4 s |
| Spread | 5.4 deg standing, 1.2 moving, 5.4 airborne |
| Recoil | 1.1 deg up, 0.2 deg side |
| Range | 20 m |
| Draw time | 0.42 s |
| Weight | 4.6 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Marksman Rifle

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/marksman.webp" width="1280" alt="Marksman Rifle, studio render">

**Marksman rifle** `marksman`. A fast bolt-action precision rifle with sniper reach, one round and a breath to the next.

| Default | |
| --- | --- |
| Damage | 58 (dart) |
| Fire rate | one shot every 1 s |
| Fire modes | semi |
| Magazine | 10 + 40 reserve |
| Reload | 2.59 s |
| Spread | 0.08 deg standing, 4.5 moving, 0.3 crouched, 8 airborne |
| Bloom | +1.4 deg per shot, up to 6 |
| Recoil | 3 deg up, 0.2 deg side |
| Range | 400 m |
| Draw time | 0.45 s |
| Weight | 5 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Light Machine Gun

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/lmg.webp" width="1280" alt="Light Machine Gun, studio render">

**LMG** `lmg`. A 100-round belt and a bipod-steady crouched spread. Lock down a lane and keep the trigger held.

| Default | |
| --- | --- |
| Damage | 21 (dart) |
| Fire rate | 768 rpm |
| Fire modes | auto, semi |
| Magazine | 100 + 200 reserve |
| Reload | 4.59 s |
| Spread | 0.9 deg standing, 3.8 moving, 0.6 crouched, 6.5 airborne |
| Bloom | +0.18 deg per shot, up to 3.6 |
| Recoil | 0.3 deg up, 0.2 deg side |
| Range | 170 m |
| Draw time | 0.7 s |
| Weight | 7 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Sniper Rifle

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/sniper.webp" width="1280" alt="Sniper Rifle, studio render">

**Sniper rifle** `sniper`. One shot, one kill at any range, provided you are standing still. It punishes movement hard.

| Default | |
| --- | --- |
| Damage | 118 (dart) |
| Fire rate | one shot every 1.33 s |
| Fire modes | semi |
| Magazine | 5 + 25 reserve |
| Reload | 3.2 s |
| Spread | 0 deg standing, 8 moving, 14 airborne |
| Recoil | 4 deg up, 0.2 deg side |
| Range | 1000 m |
| Draw time | 0.7 s |
| Weight | 6 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Minigun

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/minigun.webp" width="1280" alt="Minigun, studio render">

**Heavy** `minigun`. Spins up to the highest fire rate in the pack and never needs a reload. Slow to draw and hard to aim on the run.

| Default | |
| --- | --- |
| Damage | 11 (dart) |
| Fire rate | 1280 rpm |
| Fire modes | auto, semi |
| Spread | 2.4 deg standing, 4.5 moving, 2 crouched, 7 airborne |
| Bloom | +0.08 deg per shot, up to 2 |
| Recoil | 0.12 deg up, 0.1 deg side |
| Range | 110 m |
| Draw time | 1.09 s |
| Weight | 9 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Rocket Launcher

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/launcher.webp" width="1280" alt="Rocket Launcher, studio render">

**Launcher** `launcher`. A single-shot rocket launcher with a wide blast. Aim at the feet and let the splash do the work.

| Default | |
| --- | --- |
| Damage | 32 (blast) |
| Splash | 88 within 5.5 m |
| Fire rate | one shot every 0.86 s |
| Fire modes | semi |
| Magazine | 1 + 12 reserve |
| Reload | 2.8 s |
| Recoil | 3 deg up, 0.2 deg side |
| Projectile speed | 44 m/s |
| Draw time | 0.5 s |
| Weight | 6.5 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Quad Rocket Launcher

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/quad_launcher.webp" width="1280" alt="Quad Rocket Launcher, studio render">

**Launcher** `quad_launcher`. Four rockets in quick succession. Smaller blasts than the single launcher, but far more of them.

| Default | |
| --- | --- |
| Damage | 24 (blast) |
| Splash | 62 within 3.6 m |
| Fire rate | one shot every 0.25 s |
| Fire modes | semi |
| Magazine | 4 + 8 reserve |
| Reload | 4.2 s |
| Spread | 1.2 deg standing, 0 crouched |
| Recoil | 3 deg up, 0.2 deg side |
| Projectile speed | 44 m/s |
| Draw time | 0.5 s |
| Weight | 8 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Grenade Launcher

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/grenade_launcher.webp" width="1280" alt="Grenade Launcher, studio render">

**Launcher** `grenade_launcher`. Lobs bouncing grenades in an arc. Clears corners and covers ground you cannot see.

| Default | |
| --- | --- |
| Damage | 20 (blast) |
| Splash | 95 within 4 m |
| Fire rate | one shot every 0.67 s |
| Fire modes | semi |
| Magazine | 6 + 18 reserve |
| Reload | 3.41 s |
| Recoil | 3 deg up, 0.2 deg side |
| Projectile speed | 28 m/s |
| Draw time | 0.5 s |
| Weight | 5.5 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Plasma Beamer

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/beamer.webp" width="1280" alt="Plasma Beamer, studio render">

**Energy** `beamer`. A continuous plasma beam. Low damage per tick at a very high rate, so it melts anything you can keep it on.

| Default | |
| --- | --- |
| Damage | 9 (energy) |
| Fire rate | 960 rpm |
| Fire modes | hold |
| Range | 40 m |
| Draw time | 0.41 s |
| Weight | 6 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Rail Rifle

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/charge_rifle.webp" width="1280" alt="Rail Rifle, studio render">

**Energy** `charge_rifle`. Hold to charge, release to fire a rail slug that crosses the map instantly. A full charge hits harder than the sniper.

| Default | |
| --- | --- |
| Damage | 105 (energy) |
| Uncharged damage | 33 % |
| Full charge | 1.09 s |
| Fire rate | one shot every 0.67 s |
| Fire modes | charge |
| Magazine | 4 + 24 reserve |
| Reload | 2.59 s |
| Spread | 0 deg standing, 3 moving, 6 airborne |
| Recoil | 2.6 deg up, 0.2 deg side |
| Range | 500 m |
| Draw time | 0.5 s |
| Weight | 6 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Frag Grenade

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/frag.webp" width="1280" alt="Frag Grenade, studio render">

**Grenade** `frag`. The classic stick grenade. Cook it, throw it and clear the room.

| Default | |
| --- | --- |
| Splash | 130 within 9 m |
| Fire rate | one throw every 1 s |
| Fire modes | charge |
| Carried | 2 (max 4) |
| Recoil | 0.4 deg up, 0.15 deg side |
| Projectile speed | 16 m/s |
| Fuse | 3 s |
| Draw time | 0.34 s |
| Weight | 0.4 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Sticky Grenade

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/sticky.webp" width="1280" alt="Sticky Grenade, studio render">

**Grenade** `sticky`. Sticks to whatever it hits, then detonates with the biggest blast of any grenade in the pack.

| Default | |
| --- | --- |
| Splash | 135 within 4 m |
| Fire rate | one throw every 1 s |
| Fire modes | charge |
| Carried | 2 (max 4) |
| Recoil | 0.4 deg up, 0.15 deg side |
| Projectile speed | 17 m/s |
| Fuse | 2.2 s |
| Draw time | 0.34 s |
| Weight | 0.4 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Flashbang

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/flash.webp" width="1280" alt="Flashbang, studio render">

**Grenade** `flash`. Blinds everyone facing it. Throw it ahead of a push and walk in while they recover.

| Default | |
| --- | --- |
| Fire rate | one throw every 1 s |
| Fire modes | charge |
| Carried | 2 (max 4) |
| Recoil | 0.4 deg up, 0.15 deg side |
| Projectile speed | 15 m/s |
| Fuse | 1.59 s |
| Draw time | 0.34 s |
| Weight | 0.3 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Smoke Grenade

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/smoke.webp" width="1280" alt="Smoke Grenade, studio render">

**Grenade** `smoke`. Pops a thick smoke screen to cut a sightline or cover a crossing.

| Default | |
| --- | --- |
| Fire rate | one throw every 1 s |
| Fire modes | charge |
| Carried | 2 (max 4) |
| Recoil | 0.4 deg up, 0.15 deg side |
| Projectile speed | 15 m/s |
| Fuse | 1.2 s |
| Draw time | 0.34 s |
| Weight | 0.3 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*

### Incendiary Grenade

<img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/incendiary.webp" width="1280" alt="Incendiary Grenade, studio render">

**Grenade** `incendiary`. Sets an area on fire. Low damage on impact, but nobody wants to stand in it.

| Default | |
| --- | --- |
| Splash | 25 within 3 m |
| Fire rate | one throw every 1 s |
| Fire modes | charge |
| Carried | 2 (max 4) |
| Recoil | 0.4 deg up, 0.15 deg side |
| Projectile speed | 15 m/s |
| Fuse | 3 s |
| Draw time | 0.34 s |
| Weight | 0.4 kg |

*Rates are the time between shots and ignore reloading; rpm is the cyclic rate of an automatic weapon.*
<!-- /gen_readme:weapons -->

<!-- gen_readme:modern -->
## Modern weapons

47 real-world guns, launchers and a mine, kept as one data row each in `addons/fc_weapons/modern/`. Real-world figures and sources are in [docs/modern-weapons.md](docs/modern-weapons.md).

### Assault rifles and carbines

| | Gun | Damage | Fire rate | Magazine | Reload | Weight |
| --- | --- | --- | --- | --- | --- | --- |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m4a1.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m4a1_thumb.webp" width="160" alt="M4A1"></a> | M4A1<br>`m4a1` | 22 | 850 rpm | 30 + 120 | 2.2 s | 3.1 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/ak12.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/ak12_thumb.webp" width="160" alt="AK-12"></a> | AK-12<br>`ak12` | 23 | 700 rpm | 30 + 120 | 2.4 s | 3.7 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/hk416a5.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/hk416a5_thumb.webp" width="160" alt="HK416 A5"></a> | HK416 A5<br>`hk416a5` | 22 | 850 rpm | 30 + 120 | 2.3 s | 3.5 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m7.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m7_thumb.webp" width="160" alt="M7"></a> | M7<br>`m7` | 31 | 750 rpm | 20 + 100 | 2.5 s | 3.8 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/aug_a3.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/aug_a3_thumb.webp" width="160" alt="AUG A3"></a> | AUG A3<br>`aug_a3` | 22 | 720 rpm | 30 + 120 | 2.5 s | 3.6 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/famas_g2.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/famas_g2_thumb.webp" width="160" alt="FAMAS G2"></a> | FAMAS G2<br>`famas_g2` | 21 | 1100 rpm | 30 + 120 | 2.6 s | 3.8 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/mcx_rattler.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/mcx_rattler_thumb.webp" width="160" alt="MCX Rattler"></a> | MCX Rattler<br>`mcx_rattler` | 26 | 850 rpm | 30 + 120 | 2.1 s | 2.6 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/bren2.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/bren2_thumb.webp" width="160" alt="BREN 2"></a> | BREN 2<br>`bren2` | 22 | 850 rpm | 30 + 120 | 2.2 s | 2.9 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/rfb.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/rfb_thumb.webp" width="160" alt="RFB"></a> | RFB<br>`rfb` | 36 | one shot every 0.13 s | 20 + 80 | 2.6 s | 3.7 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m27.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m27_thumb.webp" width="160" alt="M27 IAR"></a> | M27 IAR<br>`m27` | 23 | 850 rpm | 30 + 150 | 2.3 s | 3.6 kg |

### Battle and designated marksman rifles

| | Gun | Damage | Fire rate | Magazine | Reload | Weight |
| --- | --- | --- | --- | --- | --- | --- |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/scar_h.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/scar_h_thumb.webp" width="160" alt="SCAR-H"></a> | SCAR-H<br>`scar_h` | 36 | 600 rpm | 20 + 80 | 2.6 s | 3.6 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/g28.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/g28_thumb.webp" width="160" alt="G28"></a> | G28<br>`g28` | 55 | one shot every 0.25 s | 20 + 80 | 2.7 s | 5.8 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/mk14_ebr.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/mk14_ebr_thumb.webp" width="160" alt="Mk 14 EBR"></a> | Mk 14 EBR<br>`mk14_ebr` | 37 | 725 rpm | 20 + 80 | 2.8 s | 5.1 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/vss.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/vss_thumb.webp" width="160" alt="VSS Vintorez"></a> | VSS Vintorez<br>`vss` | 38 | 800 rpm | 10 + 60 | 2.4 s | 2.6 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/sr25.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/sr25_thumb.webp" width="160" alt="SR-25"></a> | SR-25<br>`sr25` | 56 | one shot every 0.25 s | 20 + 80 | 2.7 s | 4.9 kg |

### Submachine guns

| | Gun | Damage | Fire rate | Magazine | Reload | Weight |
| --- | --- | --- | --- | --- | --- | --- |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/mp5a5.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/mp5a5_thumb.webp" width="160" alt="MP5A5"></a> | MP5A5<br>`mp5a5` | 16 | 800 rpm | 30 + 120 | 2 s | 3.1 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/vector45.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/vector45_thumb.webp" width="160" alt="Vector .45"></a> | Vector .45<br>`vector45` | 20 | 1200 rpm | 25 + 125 | 1.9 s | 2.7 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/p90.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/p90_thumb.webp" width="160" alt="P90"></a> | P90<br>`p90` | 17 | 900 rpm | 50 + 150 | 2.8 s | 2.6 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/mp7a2.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/mp7a2_thumb.webp" width="160" alt="MP7A2"></a> | MP7A2<br>`mp7a2` | 16 | 950 rpm | 40 + 160 | 1.8 s | 1.9 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/vityaz.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/vityaz_thumb.webp" width="160" alt="PP-19-01 Vityaz"></a> | PP-19-01 Vityaz<br>`vityaz` | 16 | 800 rpm | 30 + 120 | 2.1 s | 2.9 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/apc9k.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/apc9k_thumb.webp" width="160" alt="APC9K"></a> | APC9K<br>`apc9k` | 15 | 1080 rpm | 30 + 120 | 1.8 s | 2.5 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/mpx.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/mpx_thumb.webp" width="160" alt="MPX"></a> | MPX<br>`mpx` | 16 | 850 rpm | 30 + 120 | 1.8 s | 2.7 kg |

### Machine guns

| | Gun | Damage | Fire rate | Magazine | Reload | Weight |
| --- | --- | --- | --- | --- | --- | --- |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m249.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m249_thumb.webp" width="160" alt="M249"></a> | M249<br>`m249` | 22 | 850 rpm | 200 + 200 | 5.5 s | 7.5 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m250.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m250_thumb.webp" width="160" alt="M250"></a> | M250<br>`m250` | 30 | 800 rpm | 100 + 200 | 5 s | 5.9 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/pkp.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/pkp_thumb.webp" width="160" alt="PKP Pecheneg"></a> | PKP Pecheneg<br>`pkp` | 31 | 700 rpm | 100 + 200 | 6 s | 8.2 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/negev_ng7.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/negev_ng7_thumb.webp" width="160" alt="Negev NG-7"></a> | Negev NG-7<br>`negev_ng7` | 32 | 700 rpm | 125 + 250 | 5.6 s | 7.6 kg |

### Sniper rifles

| | Gun | Damage | Fire rate | Magazine | Reload | Weight |
| --- | --- | --- | --- | --- | --- | --- |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/axmc.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/axmc_thumb.webp" width="160" alt="AXMC .338"></a> | AXMC .338<br>`axmc` | 135 | one shot every 1.33 s | 10 + 30 | 3.4 s | 6.8 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/mrad.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/mrad_thumb.webp" width="160" alt="Mk22 MRAD"></a> | Mk22 MRAD<br>`mrad` | 130 | one shot every 1.33 s | 10 + 30 | 3.4 s | 6.6 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m107a1.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m107a1_thumb.webp" width="160" alt="M107A1"></a> | M107A1<br>`m107a1` | 165 | one shot every 0.67 s | 10 + 30 | 4 s | 12.9 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/dvl10.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/dvl10_thumb.webp" width="160" alt="DVL-10 M2"></a> | DVL-10 M2<br>`dvl10` | 105 | one shot every 1.33 s | 10 + 40 | 3 s | 4.8 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m2010.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m2010_thumb.webp" width="160" alt="M2010 ESR"></a> | M2010 ESR<br>`m2010` | 120 | one shot every 1.33 s | 5 + 30 | 3.2 s | 5.5 kg |

### Shotguns

| | Gun | Damage | Fire rate | Magazine | Reload | Weight |
| --- | --- | --- | --- | --- | --- | --- |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m1014.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m1014_thumb.webp" width="160" alt="M1014"></a> | M1014<br>`m1014` | 12 x 9 | one shot every 0.33 s | 7 + 32 | 0.45 s per round | 3.8 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m590a1.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m590a1_thumb.webp" width="160" alt="M590A1"></a> | M590A1<br>`m590a1` | 13 x 9 | one shot every 0.86 s | 8 + 32 | 0.5 s per round | 3.4 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/saiga12k.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/saiga12k_thumb.webp" width="160" alt="Saiga-12K"></a> | Saiga-12K<br>`saiga12k` | 11 x 9 | one shot every 0.3 s | 8 + 32 | 2.8 s | 3.5 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/ksg.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/ksg_thumb.webp" width="160" alt="KSG"></a> | KSG<br>`ksg` | 12 x 9 | one shot every 0.92 s | 14 + 28 | 0.5 s per round | 3.1 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m26_mass.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m26_mass_thumb.webp" width="160" alt="M26 MASS"></a> | M26 MASS<br>`m26_mass` | 12 x 9 | one shot every 1.2 s | 5 + 25 | 2.4 s | 2.3 kg |

### Sidearms

| | Gun | Damage | Fire rate | Magazine | Reload | Weight |
| --- | --- | --- | --- | --- | --- | --- |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m17.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/m17_thumb.webp" width="160" alt="M17"></a> | M17<br>`m17` | 20 | one shot every 0.15 s | 17 + 68 | 1.5 s | 0.83 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/glock18c.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/glock18c_thumb.webp" width="160" alt="Glock 18C"></a> | Glock 18C<br>`glock18c` | 18 | 1100 rpm | 19 + 95 | 1.6 s | 0.62 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/five_seven.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/five_seven_thumb.webp" width="160" alt="Five-seveN"></a> | Five-seveN<br>`five_seven` | 21 | one shot every 0.14 s | 20 + 80 | 1.6 s | 0.61 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/mk23.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/mk23_thumb.webp" width="160" alt="Mk 23"></a> | Mk 23<br>`mk23` | 28 | one shot every 0.18 s | 12 + 48 | 1.8 s | 1.2 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/desert_eagle.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/desert_eagle_thumb.webp" width="160" alt="Desert Eagle .50"></a> | Desert Eagle .50<br>`desert_eagle` | 55 | one shot every 0.33 s | 7 + 35 | 2 s | 2 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/rhino60.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/rhino60_thumb.webp" width="160" alt="Rhino 60DS"></a> | Rhino 60DS<br>`rhino60` | 45 | one shot every 0.4 s | 6 + 36 | 2.6 s | 0.94 kg |

### Launchers and explosives

| | Gun | Damage | Fire rate | Magazine | Reload | Weight |
| --- | --- | --- | --- | --- | --- | --- |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/carl_gustaf.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/carl_gustaf_thumb.webp" width="160" alt="Carl Gustaf M4"></a> | Carl Gustaf M4<br>`carl_gustaf` | 32 | one shot every 6 s | 1 + 6 | 5 s | 6.6 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/javelin.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/javelin_thumb.webp" width="160" alt="FGM-148 Javelin"></a> | FGM-148 Javelin<br>`javelin` | 32, 200 splash | one shot every 10 s | 1 + 2 | 8 s | 22.3 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/stinger.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/stinger_thumb.webp" width="160" alt="FIM-92 Stinger"></a> | FIM-92 Stinger<br>`stinger` | 32, 110 splash | one shot every 10 s | 1 + 2 | 7 s | 15.2 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/mgl_m32.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/mgl_m32_thumb.webp" width="160" alt="M32 MGL"></a> | M32 MGL<br>`mgl_m32` | 20, 95 splash | one shot every 0.4 s | 6 + 18 | 6 s | 5.3 kg |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/claymore.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/claymore_thumb.webp" width="160" alt="M18A1 Claymore"></a> | M18A1 Claymore<br>`claymore` | 160 splash | one shot every 1 s | 2 carried | - | 1.6 kg |
<!-- /gen_readme:modern -->

<!-- gen_readme:attachments -->
## Attachments

46 parts from `addons/fc_weapons/content/aw_attachment_pack.gd`. A gun offers only the parts that fit the mounts its model has. `x0.75` means the gun's own value times 0.75.

### Optics

| | Attachment | Effect | Fits |
| --- | --- | --- | --- |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_red_dot.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_red_dot_thumb.webp" width="120" alt="Red Dot"></a> | Red Dot<br>`att_red_dot` | aiming optic | any gun with the mount |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_holo.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_holo_thumb.webp" width="120" alt="Holographic Sight"></a> | Holographic Sight<br>`att_holo` | aiming optic | any gun with the mount |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_holo_mag.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_holo_mag_thumb.webp" width="120" alt="Holo + Magnifier"></a> | Holo + Magnifier<br>`att_holo_mag` | draw time x1.1, switchable magnification | not sidearms |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_prism_3x.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_prism_3x_thumb.webp" width="120" alt="3x Prism"></a> | 3x Prism<br>`att_prism_3x` | aiming optic | not sidearms |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_prism_4x.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_prism_4x_thumb.webp" width="120" alt="4x Prism"></a> | 4x Prism<br>`att_prism_4x` | aiming optic | not sidearms |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_lpvo_1_10.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_lpvo_1_10_thumb.webp" width="120" alt="1-10x LPVO"></a> | 1-10x LPVO<br>`att_lpvo_1_10` | switchable magnification | not sidearms |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_scope_6x.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_scope_6x_thumb.webp" width="120" alt="6x Scope"></a> | 6x Scope<br>`att_scope_6x` | aiming optic | not sidearms |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_scope_7_35.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_scope_7_35_thumb.webp" width="120" alt="7-35x Scope"></a> | 7-35x Scope<br>`att_scope_7_35` | switchable magnification | not sidearms |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_thermal.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_thermal_thumb.webp" width="120" alt="Thermal Sight"></a> | Thermal Sight<br>`att_thermal` | draw time x1.15, thermal view | not sidearms |

### Canted sight

| | Attachment | Effect | Fits |
| --- | --- | --- | --- |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_canted_dot.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_canted_dot_thumb.webp" width="120" alt="Canted Dot"></a> | Canted Dot<br>`att_canted_dot` | angled backup sight | not sidearms |

### Muzzle

| | Attachment | Effect | Fits |
| --- | --- | --- | --- |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_suppressor.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_suppressor_thumb.webp" width="120" alt="Suppressor"></a> | Suppressor<br>`att_suppressor` | damage x0.92, vertical recoil x0.9, muzzle velocity x0.97, suppressed | any gun with the mount |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_compensator.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_compensator_thumb.webp" width="120" alt="Compensator"></a> | Compensator<br>`att_compensator` | vertical recoil x0.75, side recoil x0.8, sway x0.9 | any gun with the mount |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_muzzle_brake.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_muzzle_brake_thumb.webp" width="120" alt="Muzzle Brake"></a> | Muzzle Brake<br>`att_muzzle_brake` | vertical recoil x0.65, side recoil x0.9, louder | not shotguns |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_flash_hider.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_flash_hider_thumb.webp" width="120" alt="Flash Hider"></a> | Flash Hider<br>`att_flash_hider` | vertical recoil x0.95, no muzzle flash | not shotguns |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_breacher.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_breacher_thumb.webp" width="120" alt="Breacher"></a> | Breacher<br>`att_breacher` | breaching charge | shotguns only |

### Barrels

| | Attachment | Effect | Fits |
| --- | --- | --- | --- |
| no model | Short Barrel<br>`att_barrel_short` | draw time x0.85, weight x0.95, vertical recoil x1.12, falloff distance x0.8, muzzle velocity x0.9, sway x1.1 | not sidearms, shotguns |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_barrel_heavy.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_barrel_heavy_thumb.webp" width="120" alt="Heavy Barrel"></a> | Heavy Barrel<br>`att_barrel_heavy` | draw time x1.15, weight x1.08, falloff distance x1.2, muzzle velocity x1.1, sway x0.85 | not sidearms, shotguns |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_barrel_suppressed.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_barrel_suppressed_thumb.webp" width="120" alt="Integral Suppressor"></a> | Integral Suppressor<br>`att_barrel_suppressed` | damage x0.85, vertical recoil x0.85, muzzle velocity x0.4, falloff distance x0.7, suppressed, subsonic | not sidearms, shotguns |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_barrel_fluted.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_barrel_fluted_thumb.webp" width="120" alt="Fluted Barrel"></a> | Fluted Barrel<br>`att_barrel_fluted` | falloff distance x1.08, muzzle velocity x1.04, weight x0.98, sway x0.92 | not sidearms, shotguns |

### Underbarrel

| | Attachment | Effect | Fits |
| --- | --- | --- | --- |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_vertical_grip.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_vertical_grip_thumb.webp" width="120" alt="Vertical Grip"></a> | Vertical Grip<br>`att_vertical_grip` | vertical recoil x0.8, sway x0.65 | any gun with the mount |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_angled_grip.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_angled_grip_thumb.webp" width="120" alt="Angled Grip"></a> | Angled Grip<br>`att_angled_grip` | side recoil x0.7, moving spread x0.85, sway x0.75 | any gun with the mount |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_stubby_grip.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_stubby_grip_thumb.webp" width="120" alt="Stubby Grip"></a> | Stubby Grip<br>`att_stubby_grip` | draw time x0.85, moving spread x0.75, sway x0.85 | any gun with the mount |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_bipod.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_bipod_thumb.webp" width="120" alt="Bipod"></a> | Bipod<br>`att_bipod` | weight x1.06, braced recoil x0.55, braces on a bipod | not sidearms, SMGs |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_gl_m320.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_gl_m320_thumb.webp" width="120" alt="M320 Launcher"></a> | M320 Launcher<br>`att_gl_m320` | weight x1.15, draw time x1.1, second fire mode | not sidearms, SMGs, shotguns, machine guns, sniper rifles |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_masterkey.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_masterkey_thumb.webp" width="120" alt="Masterkey Shotgun"></a> | Masterkey Shotgun<br>`att_masterkey` | weight x1.12, draw time x1.1, second fire mode | not sidearms, SMGs, shotguns, machine guns, sniper rifles |

### Side rail

| | Attachment | Effect | Fits |
| --- | --- | --- | --- |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_laser.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_laser_thumb.webp" width="120" alt="Laser Sight"></a> | Laser Sight<br>`att_laser` | spread x0.8, moving spread x0.85, sway x0.85 | any gun with the mount |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_laser_ir.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_laser_ir_thumb.webp" width="120" alt="IR Laser"></a> | IR Laser<br>`att_laser_ir` | spread x0.85, moving spread x0.9, sway x0.9, infrared (no visible beam) | any gun with the mount |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_flashlight.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_flashlight_thumb.webp" width="120" alt="Flashlight"></a> | Flashlight<br>`att_flashlight` | light | any gun with the mount |

### Magazines

| | Attachment | Effect | Fits |
| --- | --- | --- | --- |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_extended_mag.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_extended_mag_thumb.webp" width="120" alt="Extended Magazine"></a> | Extended Magazine<br>`att_extended_mag` | magazine x1.5, reload time x1.15, sway x1.1 | any gun with the mount |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_drum_mag.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_drum_mag_thumb.webp" width="120" alt="Drum Magazine"></a> | Drum Magazine<br>`att_drum_mag` | magazine x2.4, reload time x1.45, weight x1.12, sway x1.2 | not sidearms, sniper rifles |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_fast_mag.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_fast_mag_thumb.webp" width="120" alt="Fast Magazine"></a> | Fast Magazine<br>`att_fast_mag` | reload time x0.75 | any gun with the mount |

### Stocks

| | Attachment | Effect | Fits |
| --- | --- | --- | --- |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_stock_skeleton.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_stock_skeleton_thumb.webp" width="120" alt="Skeleton Stock"></a> | Skeleton Stock<br>`att_stock_skeleton` | weight x0.92, draw time x0.85, vertical recoil x1.1, sway x1.12 | not sidearms |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_stock_precision.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_stock_precision_thumb.webp" width="120" alt="Precision Stock"></a> | Precision Stock<br>`att_stock_precision` | weight x1.1, draw time x1.15, vertical recoil x0.85, sway x0.7 | not sidearms |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_stock_none.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_stock_none_thumb.webp" width="120" alt="No Stock"></a> | No Stock<br>`att_stock_none` | weight x0.85, draw time x0.75, vertical recoil x1.4, side recoil x1.3, moving spread x0.8, sway x1.3 | not sidearms |

### Grip

| | Attachment | Effect | Fits |
| --- | --- | --- | --- |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_grip_stippled.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_grip_stippled_thumb.webp" width="120" alt="Stippled Grip"></a> | Stippled Grip<br>`att_grip_stippled` | draw time x0.88, side recoil x0.88 | any gun with the mount |

### Ammunition

| Attachment | Effect | Fits |
| --- | --- | --- |
| Armour-Piercing<br>`att_ammo_ap` | damage x0.92, penetration x1.8, drag x0.9 | not shotguns, 40 mm launchers, recoilless launchers |
| Hollow Point<br>`att_ammo_jhp` | damage x1.2, penetration x0.35, drag x1.15 | not shotguns, machine guns, 40 mm launchers, recoilless launchers |
| Subsonic<br>`att_ammo_subsonic` | damage x0.88, muzzle velocity x0.4, falloff distance x0.75, vertical recoil x0.9, subsonic | not shotguns, machine guns, 40 mm launchers, recoilless launchers |
| Slug<br>`att_ammo_slug` | one slug instead of pellets, damage x5, spread x0.2, moving spread x0.4, falloff distance x2.5, penetration x1.5 | shotguns only |
| Dragon's Breath<br>`att_ammo_dragon` | damage x0.6, falloff distance x0.6, range x0.3, penetration x0.2, sets targets alight | shotguns only |
| Flechette<br>`att_ammo_flechette` | damage x0.8, spread x0.6, moving spread x0.7, penetration x2.5, drag x0.6, falloff distance x1.4 | shotguns only |
| HEAT<br>`att_ammo_heat` | damage x1.6, splash radius x0.6, penetration x3 | recoilless launchers only |
| Smoke<br>`att_ammo_smoke` | damage x0.1, splash damage x0.001 | 40 mm launchers or recoilless launchers only |
| Illumination<br>`att_ammo_illum` | damage x0.1, splash damage x0.001 | 40 mm launchers or recoilless launchers only |
| 40 mm Buckshot<br>`att_ammo_buck40` | - | 40 mm launchers only |

### Warhead

| | Attachment | Effect | Fits |
| --- | --- | --- | --- |
| <a href="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_rocketjump.webp"><img src="https://raw.githubusercontent.com/zees-games/fc-weapons/main/docs/img/att_rocketjump_thumb.webp" width="120" alt="Rocketjump"></a> | Rocketjump<br>`att_rocketjump` | cuts self damage for rocket jumps | any gun with the mount |
<!-- /gen_readme:attachments -->

<!-- gen_readme:quality -->
## Quality and ongoing improvement

The models, textures, animations, sounds and maps in this pack are improved automatically and recursively by AI agents. [Nightly](https://github.com/gamemann/nightly) keeps a board of improvement items. Agents pick up an item, make the change, render fresh frames and check them with a visual judge. Judge findings become new items, and the loop repeats until the result is production quality. Improvements ship as new pack versions, and the screenshots in this README are re-shot each time. Some assets are still low quality today.
<!-- /gen_readme:quality -->

## Documentation

- [`docs/anim-review-results.md`](docs/anim-review-results.md): tools/anim_review.sh in game-fatal-contact, default clip list (idle, draw, holster, fire, ads, reload x2, melee, sprint, inspect, bolt), 30 fps,...
- [`docs/modern-model-candidates-heavy.md`](docs/modern-model-candidates-heavy.md): Candidate models for the modern machine guns, sniper rifles, shotguns, pistols and launchers, searched 2026-12-27.
- [`docs/modern-model-candidates-rifles.md`](docs/modern-model-candidates-rifles.md): Candidate models for the modern rifles, SMGs and attachments, searched 2026-12-27.
- [`docs/modern-weapon-recipe.md`](docs/modern-weapon-recipe.md): How the M249 and PKP went from a downloaded source to a gun the game draws as itself.
- [`docs/modern-weapons.md`](docs/modern-weapons.md): The 47 guns in addons/fc_weapons/modern/, one data file per class.
- [`docs/runtime-split.md`](docs/runtime-split.md): Decision (2026-11-03, from the owner's orders of 2026-10-29/30): fc-weapons carries its own runtime.
- [`docs/texture-tiers.md`](docs/texture-tiers.md): texture_quality picks the tier; gs-fx GSFxTextureTiers swaps the files live (addons/fc_weapons/art/aw_texture_tiers.gd).
- [`docs/weapon-animation-review.md`](docs/weapon-animation-review.md): One data-driven harness plays every animation of every weapon, old and new, in first person and as others see it, on the real client.
- [`docs/weapon-model-candidates.md`](docs/weapon-model-candidates.md): Why: the current weapon art is 1024 px upstream art (Styloo, Polyy); the texture-import quality change made no visible difference, so the art is...
- [`docs/weapon-review.md`](docs/weapon-review.md): A review by eye of the frames tools/anim_review.sh of the game writes, first person (FP) and third person (TP),.

## Status

- This pack is still a big work in progress and in development. A lot of it works, but it is not ready for general release or use yet.
- [GameSpice](https://gamespice.net) and the games together are now over 1.5 million lines of code as a whole. There is a lot to it, and that is a big part of why things take time.
- It is developed by one person right now, [gamemann](https://github.com/gamemann).
- Expect rough edges, crashes and breaking changes.
- Report problems on the [issue tracker](https://github.com/zees-games/fc-weapons/issues).

## Credits

| What | Author | Licence |
| --- | --- | --- |
| Most primary guns, the RPG-7 launcher, plasma rifle and AA-12 | Sketchfab authors listed in CREDITS.md (Naudaff3D, Manny Ruiz, paolinorenzo and others) | CC BY 4.0 |
| Pistol, sniper, rifle, stick grenade | Mateusz Sadek, Lamoot, singaii | CC0 1.0 |
| Attachments, finishing and wear maps | TMC (own work) | CC0 1.0 |
| Modern gun and attachment models | Sketchfab authors listed in CREDITS.md | CC BY 4.0, CC0 1.0 |
| Per-gun shot sounds | Free Firearm Sound Library authors, Michel Baradari, jc-sounds, others | CC0 1.0, CC-BY 3.0 and 4.0 |
| Code in this repository | TMC | MIT |

Full per-asset author, link and licence tables are in [CREDITS.md](CREDITS.md). CC0 asks for no credit, but it is given anyway.
