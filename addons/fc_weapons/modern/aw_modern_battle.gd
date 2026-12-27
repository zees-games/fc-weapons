extends RefCounted

## Battle rifles and designated marksman rifles. Built by aw_modern.gd; specs and sources in docs/modern-weapons.md.
## `stand` is the pack gun whose model, sounds and art this one borrows until it has its own: flip it here.

const KIND := &"battle"

const GUNS: Dictionary[StringName, Dictionary] = {
	&"scar_h": {"name": "SCAR-H", "stand": &"battle_rifle", "fire": &"auto", "rpm": 600, "mag": 20, "reserve": 80, "ammo": &"ammo_762n", "reload": 2.6, "kg": 3.6, "damage": 36.0, "recoil": [0.9, 0.24], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"]},
	&"g28": {"name": "G28", "stand": &"marksman", "fire": &"semi", "rpm": 240, "mag": 20, "reserve": 80, "ammo": &"ammo_762n", "reload": 2.7, "kg": 5.8, "damage": 55.0, "recoil": [1.6, 0.2], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"], "kind": &"dmr"},
	&"mk14_ebr": {"name": "Mk 14 EBR", "stand": &"battle_rifle", "fire": &"auto", "rpm": 725, "mag": 20, "reserve": 80, "ammo": &"ammo_762n", "reload": 2.8, "kg": 5.1, "damage": 37.0, "recoil": [1.1, 0.26], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"]},
	&"vss": {"name": "VSS Vintorez", "stand": &"marksman", "fire": &"auto", "rpm": 800, "mag": 10, "reserve": 60, "ammo": &"ammo_9x39", "reload": 2.4, "kg": 2.6, "damage": 38.0, "recoil": [0.6, 0.2], "mounts": [&"optic", &"side", &"magazine", &"stock", &"ammo"], "kind": &"dmr", "range": 150.0},
	&"sr25": {"name": "SR-25", "stand": &"marksman", "fire": &"semi", "rpm": 240, "mag": 20, "reserve": 80, "ammo": &"ammo_762n", "reload": 2.7, "kg": 4.9, "damage": 56.0, "recoil": [1.5, 0.2], "mounts": [&"optic", &"canted", &"muzzle", &"barrel", &"underbarrel", &"side", &"magazine", &"stock", &"grip", &"ammo"], "kind": &"dmr"},
}
