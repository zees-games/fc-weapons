extends RefCounted

## Light and general-purpose machine guns. Built by aw_modern.gd; specs and sources in docs/modern-weapons.md.
## `stand` is the pack gun whose model, sounds and art this one borrows until it has its own: flip it here.

const KIND := &"lmg"

const GUNS: Dictionary[StringName, Dictionary] = {
	&"m249": {"name": "M249", "stand": &"lmg", "fire": &"auto", "rpm": 850, "mag": 200, "reserve": 200, "ammo": &"ammo_556", "reload": 5.5, "kg": 7.5, "damage": 22.0, "recoil": [0.28, 0.18], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"]},
	&"m250": {"name": "M250", "stand": &"lmg", "fire": &"auto", "rpm": 800, "mag": 100, "reserve": 200, "ammo": &"ammo_68", "reload": 5.0, "kg": 5.9, "damage": 30.0, "recoil": [0.45, 0.22], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"]},
	&"pkp": {"name": "PKP Pecheneg", "stand": &"lmg", "fire": &"auto", "rpm": 700, "mag": 100, "reserve": 200, "ammo": &"ammo_762r", "reload": 6.0, "kg": 8.2, "damage": 31.0, "recoil": [0.42, 0.22], "mounts": [&"optic", &"canted", &"side", &"magazine", &"ammo"]},
	&"negev_ng7": {"name": "Negev NG-7", "stand": &"lmg", "fire": &"auto", "rpm": 700, "mag": 125, "reserve": 250, "ammo": &"ammo_762n", "reload": 5.6, "kg": 7.6, "damage": 32.0, "recoil": [0.44, 0.22], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"]},
}
