extends RefCounted

## Assault rifles and carbines. Built by aw_modern.gd; specs and sources in docs/modern-weapons.md.
## `stand` is the pack gun whose model, sounds and art this one borrows until it has its own: flip it here.

const KIND := &"rifle"

const GUNS: Dictionary[StringName, Dictionary] = {
	&"m4a1": {"name": "M4A1", "stand": &"carbine", "fire": &"auto", "rpm": 850, "mag": 30, "reserve": 120, "ammo": &"ammo_556", "reload": 2.2, "kg": 3.1, "damage": 22.0, "recoil": [0.32, 0.14], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"]},
	&"ak12": {"name": "AK-12", "stand": &"rifle", "fire": &"auto", "rpm": 700, "mag": 30, "reserve": 120, "ammo": &"ammo_545", "reload": 2.4, "kg": 3.7, "damage": 23.0, "recoil": [0.36, 0.16], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"]},
	&"hk416a5": {"name": "HK416 A5", "stand": &"carbine", "fire": &"auto", "rpm": 850, "mag": 30, "reserve": 120, "ammo": &"ammo_556", "reload": 2.3, "kg": 3.5, "damage": 22.0, "recoil": [0.3, 0.13], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"]},
	&"m7": {"name": "M7", "stand": &"rifle", "fire": &"auto", "rpm": 750, "mag": 20, "reserve": 100, "ammo": &"ammo_68", "reload": 2.5, "kg": 3.8, "damage": 31.0, "recoil": [0.6, 0.2], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"]},
	&"aug_a3": {"name": "AUG A3", "stand": &"bullpup", "fire": &"auto", "rpm": 720, "mag": 30, "reserve": 120, "ammo": &"ammo_556", "reload": 2.5, "kg": 3.6, "damage": 22.0, "recoil": [0.3, 0.15], "mounts": [&"optic", &"canted", &"muzzle", &"underbarrel", &"side", &"magazine", &"grip", &"ammo", &"barrel"]},
	&"famas_g2": {"name": "FAMAS G2", "stand": &"bullpup", "fire": &"auto", "rpm": 1100, "mag": 30, "reserve": 120, "ammo": &"ammo_556", "reload": 2.6, "kg": 3.8, "damage": 21.0, "recoil": [0.32, 0.17], "mounts": [&"optic", &"canted", &"muzzle", &"underbarrel", &"side", &"magazine", &"grip", &"ammo"], "burst": 3},
	&"mcx_rattler": {"name": "MCX Rattler", "stand": &"carbine", "fire": &"auto", "rpm": 850, "mag": 30, "reserve": 120, "ammo": &"ammo_300blk", "reload": 2.1, "kg": 2.6, "damage": 26.0, "recoil": [0.42, 0.18], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"], "range": 100.0},
	&"bren2": {"name": "BREN 2", "stand": &"rifle", "fire": &"auto", "rpm": 850, "mag": 30, "reserve": 120, "ammo": &"ammo_556", "reload": 2.2, "kg": 2.9, "damage": 22.0, "recoil": [0.34, 0.14], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"]},
	&"rfb": {"name": "RFB", "stand": &"bullpup", "fire": &"semi", "rpm": 450, "mag": 20, "reserve": 80, "ammo": &"ammo_762n", "reload": 2.6, "kg": 3.7, "damage": 36.0, "recoil": [1.1, 0.22], "mounts": [&"optic", &"canted", &"muzzle", &"underbarrel", &"side", &"magazine", &"grip", &"ammo"], "range": 220.0},
	&"m27": {"name": "M27 IAR", "stand": &"rifle", "fire": &"auto", "rpm": 850, "mag": 30, "reserve": 150, "ammo": &"ammo_556", "reload": 2.3, "kg": 3.6, "damage": 23.0, "recoil": [0.28, 0.12], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"]},
}
