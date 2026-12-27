extends RefCounted

## Submachine guns and personal defence weapons. Built by aw_modern.gd; specs and sources in docs/modern-weapons.md.
## `stand` is the pack gun whose model, sounds and art this one borrows until it has its own: flip it here.

const KIND := &"smg"

const GUNS: Dictionary[StringName, Dictionary] = {
	&"mp5a5": {"name": "MP5A5", "stand": &"smg", "fire": &"auto", "rpm": 800, "mag": 30, "reserve": 120, "ammo": &"ammo_9x19", "reload": 2.0, "kg": 3.1, "damage": 16.0, "recoil": [0.22, 0.11], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"]},
	&"vector45": {"name": "Vector .45", "stand": &"smg", "fire": &"auto", "rpm": 1200, "mag": 25, "reserve": 125, "ammo": &"ammo_45acp", "reload": 1.9, "kg": 2.7, "damage": 20.0, "recoil": [0.22, 0.14], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"]},
	&"p90": {"name": "P90", "stand": &"smg", "fire": &"auto", "rpm": 900, "mag": 50, "reserve": 150, "ammo": &"ammo_57x28", "reload": 2.8, "kg": 2.6, "damage": 17.0, "recoil": [0.22, 0.12], "mounts": [&"optic", &"canted", &"muzzle", &"side", &"magazine", &"ammo"]},
	&"mp7a2": {"name": "MP7A2", "stand": &"machine_pistol", "fire": &"auto", "rpm": 950, "mag": 40, "reserve": 160, "ammo": &"ammo_46x30", "reload": 1.8, "kg": 1.9, "damage": 16.0, "recoil": [0.22, 0.12], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"]},
	&"vityaz": {"name": "PP-19-01 Vityaz", "stand": &"smg", "fire": &"auto", "rpm": 800, "mag": 30, "reserve": 120, "ammo": &"ammo_9x19", "reload": 2.1, "kg": 2.9, "damage": 16.0, "recoil": [0.25, 0.12], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"]},
	&"apc9k": {"name": "APC9K", "stand": &"machine_pistol", "fire": &"auto", "rpm": 1080, "mag": 30, "reserve": 120, "ammo": &"ammo_9x19", "reload": 1.8, "kg": 2.5, "damage": 15.0, "recoil": [0.26, 0.16], "mounts": [&"optic", &"canted", &"muzzle", &"underbarrel", &"side", &"magazine", &"stock", &"ammo"]},
	&"mpx": {"name": "MPX", "stand": &"smg", "fire": &"auto", "rpm": 850, "mag": 30, "reserve": 120, "ammo": &"ammo_9x19", "reload": 1.8, "kg": 2.7, "damage": 16.0, "recoil": [0.21, 0.1], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"]},
}
