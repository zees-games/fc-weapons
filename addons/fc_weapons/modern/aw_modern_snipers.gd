extends RefCounted

## Bolt-action and anti-materiel rifles. Built by aw_modern.gd; specs and sources in docs/modern-weapons.md.
## `stand` is the pack gun whose model, sounds and art this one borrows until it has its own: flip it here.

const KIND := &"sniper"

const GUNS: Dictionary[StringName, Dictionary] = {
	&"axmc": {"name": "AXMC .338", "stand": &"sniper", "fire": &"semi", "rpm": 45, "mag": 10, "reserve": 30, "ammo": &"ammo_338", "reload": 3.4, "kg": 6.8, "damage": 135.0, "recoil": [4.2, 0.2], "mounts": [&"optic", &"canted", &"muzzle", &"underbarrel", &"side", &"magazine", &"stock", &"ammo"]},
	&"mrad": {"name": "Mk22 MRAD", "stand": &"sniper", "fire": &"semi", "rpm": 45, "mag": 10, "reserve": 30, "ammo": &"ammo_300nm", "reload": 3.4, "kg": 6.6, "damage": 130.0, "recoil": [4.2, 0.2], "mounts": [&"optic", &"canted", &"muzzle", &"underbarrel", &"side", &"magazine", &"stock", &"ammo", &"barrel"]},
	&"m107a1": {"name": "M107A1", "stand": &"sniper", "fire": &"semi", "rpm": 90, "mag": 10, "reserve": 30, "ammo": &"ammo_50bmg", "reload": 4.0, "kg": 12.9, "damage": 165.0, "recoil": [5.5, 0.5], "mounts": [&"optic", &"canted", &"muzzle", &"underbarrel", &"side", &"magazine", &"stock", &"ammo"], "bolt": false},
	&"dvl10": {"name": "DVL-10 M2", "stand": &"sniper", "fire": &"semi", "rpm": 45, "mag": 10, "reserve": 40, "ammo": &"ammo_762n", "reload": 3.0, "kg": 4.8, "damage": 105.0, "recoil": [2.6, 0.15], "mounts": [&"optic", &"canted", &"underbarrel", &"side", &"magazine", &"stock", &"ammo"]},
	&"m2010": {"name": "M2010 ESR", "stand": &"sniper", "fire": &"semi", "rpm": 45, "mag": 5, "reserve": 30, "ammo": &"ammo_300wm", "reload": 3.2, "kg": 5.5, "damage": 120.0, "recoil": [3.8, 0.2], "mounts": [&"optic", &"canted", &"muzzle", &"underbarrel", &"side", &"magazine", &"stock", &"ammo"]},
}
