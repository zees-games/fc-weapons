extends RefCounted

## Twelve-gauge shotguns. Built by aw_modern.gd; specs and sources in docs/modern-weapons.md.
## `stand` is the pack gun whose model, sounds and art this one borrows until it has its own: flip it here.

const KIND := &"shotgun"

const GUNS: Dictionary[StringName, Dictionary] = {
	&"m1014": {"name": "M1014", "stand": &"shotgun", "fire": &"semi", "rpm": 180, "mag": 7, "reserve": 32, "ammo": &"shells", "reload": 0.45, "kg": 3.8, "damage": 12.0, "recoil": [2.3, 0.25], "mounts": [&"optic", &"canted", &"muzzle", &"side", &"stock", &"grip", &"ammo"], "tube": true, "cycles": false},
	&"m590a1": {"name": "M590A1", "stand": &"shotgun", "fire": &"semi", "rpm": 70, "mag": 8, "reserve": 32, "ammo": &"shells", "reload": 0.5, "kg": 3.4, "damage": 13.0, "recoil": [2.6, 0.2], "mounts": [&"optic", &"canted", &"muzzle", &"side", &"stock", &"grip", &"ammo"], "tube": true},
	&"saiga12k": {"name": "Saiga-12K", "stand": &"drum_shotgun", "fire": &"semi", "rpm": 200, "mag": 8, "reserve": 32, "ammo": &"shells", "reload": 2.8, "kg": 3.5, "damage": 11.0, "recoil": [2.2, 0.4], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"]},
	&"ksg": {"name": "KSG", "stand": &"shotgun", "fire": &"semi", "rpm": 65, "mag": 14, "reserve": 28, "ammo": &"shells", "reload": 0.5, "kg": 3.1, "damage": 12.0, "recoil": [2.5, 0.2], "mounts": [&"optic", &"canted", &"underbarrel", &"side", &"grip", &"ammo"], "tube": true},
	&"m26_mass": {"name": "M26 MASS", "stand": &"shotgun", "fire": &"semi", "rpm": 50, "mag": 5, "reserve": 25, "ammo": &"shells", "reload": 2.4, "kg": 2.3, "damage": 12.0, "recoil": [2.8, 0.2], "mounts": [&"optic", &"canted", &"muzzle", &"side", &"magazine", &"stock", &"grip", &"ammo"]},
}
