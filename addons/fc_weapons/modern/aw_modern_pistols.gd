extends RefCounted

## Sidearms. Built by aw_modern.gd; specs and sources in docs/modern-weapons.md.
## `stand` is the pack gun whose model, sounds and art this one borrows until it has its own: flip it here.

const KIND := &"pistol"

const GUNS: Dictionary[StringName, Dictionary] = {
	&"m17": {"name": "M17", "stand": &"pistol", "fire": &"semi", "rpm": 400, "mag": 17, "reserve": 68, "ammo": &"ammo_9x19", "reload": 1.5, "kg": 0.83, "damage": 20.0, "recoil": [0.5, 0.15], "mounts": [&"optic", &"muzzle", &"underbarrel", &"magazine", &"grip", &"barrel", &"ammo"]},
	&"glock18c": {"name": "Glock 18C", "stand": &"pistol", "fire": &"auto", "rpm": 1100, "mag": 19, "reserve": 95, "ammo": &"ammo_9x19", "reload": 1.6, "kg": 0.62, "damage": 18.0, "recoil": [0.7, 0.35], "mounts": [&"optic", &"muzzle", &"underbarrel", &"magazine", &"grip", &"barrel", &"ammo"]},
	&"five_seven": {"name": "Five-seveN", "stand": &"pistol", "fire": &"semi", "rpm": 420, "mag": 20, "reserve": 80, "ammo": &"ammo_57x28", "reload": 1.6, "kg": 0.61, "damage": 21.0, "recoil": [0.4, 0.12], "mounts": [&"optic", &"muzzle", &"underbarrel", &"magazine", &"grip", &"barrel", &"ammo"]},
	&"mk23": {"name": "Mk 23", "stand": &"pistol", "fire": &"semi", "rpm": 330, "mag": 12, "reserve": 48, "ammo": &"ammo_45acp", "reload": 1.8, "kg": 1.2, "damage": 28.0, "recoil": [0.7, 0.18], "mounts": [&"optic", &"muzzle", &"underbarrel", &"magazine", &"grip", &"barrel", &"ammo"]},
	&"desert_eagle": {"name": "Desert Eagle .50", "stand": &"pistol", "fire": &"semi", "rpm": 180, "mag": 7, "reserve": 35, "ammo": &"ammo_50ae", "reload": 2.0, "kg": 2.0, "damage": 55.0, "recoil": [2.8, 0.45], "mounts": [&"optic", &"muzzle", &"magazine", &"grip", &"barrel", &"ammo"]},
	&"rhino60": {"name": "Rhino 60DS", "stand": &"revolver", "fire": &"semi", "rpm": 150, "mag": 6, "reserve": 36, "ammo": &"ammo_357", "reload": 2.6, "kg": 0.94, "damage": 45.0, "recoil": [1.7, 0.25], "mounts": [&"optic", &"underbarrel", &"grip", &"ammo"]},
}
