extends RefCounted

## Launchers and the directional mine. Built by aw_modern.gd; specs and sources in docs/modern-weapons.md.
## `stand` is the pack gun whose model, sounds and art this one borrows until it has its own: flip it here.

const KIND := &"launcher"

const GUNS: Dictionary[StringName, Dictionary] = {
	&"carl_gustaf": {"name": "Carl Gustaf M4", "stand": &"launcher", "fire": &"semi", "rpm": 10, "mag": 1, "reserve": 6, "ammo": &"ammo_84mm", "reload": 5.0, "kg": 6.6, "damage": 32.0, "recoil": [3.5, 0.3], "mounts": [&"optic", &"warhead", &"ammo"], "speed": 60.0, "tags": [&"recoilless"]},
	&"javelin": {"name": "FGM-148 Javelin", "stand": &"launcher", "fire": &"semi", "rpm": 6, "mag": 1, "reserve": 2, "ammo": &"ammo_javelin", "reload": 8.0, "kg": 22.3, "damage": 32.0, "recoil": [1.5, 0.1], "mounts": [], "speed": 40.0, "splash": 6.0, "splash_damage": 200.0, "gravity": 0.0},
	&"stinger": {"name": "FIM-92 Stinger", "stand": &"launcher", "fire": &"semi", "rpm": 6, "mag": 1, "reserve": 2, "ammo": &"ammo_stinger", "reload": 7.0, "kg": 15.2, "damage": 32.0, "recoil": [2.0, 0.2], "mounts": [], "speed": 90.0, "splash": 3.5, "splash_damage": 110.0, "gravity": 0.0},
	&"mgl_m32": {"name": "M32 MGL", "stand": &"grenade_launcher", "fire": &"semi", "rpm": 150, "mag": 6, "reserve": 18, "ammo": &"ammo_40mm", "reload": 6.0, "kg": 5.3, "damage": 20.0, "recoil": [2.6, 0.3], "mounts": [&"optic", &"warhead", &"ammo", &"stock", &"grip"], "speed": 28.0, "gravity": 1.0, "splash": 4.0, "splash_damage": 95.0, "tags": [&"launcher_40mm"], "reload_class": &"revolver"},
	&"claymore": {"name": "M18A1 Claymore", "stand": &"frag", "fire": &"semi", "rpm": 60, "mag": 0, "reserve": 2, "ammo": &"ammo_claymore", "reload": 0.0, "kg": 1.6, "damage": 0.0, "recoil": [0.0, 0.0], "mounts": [], "kind": &"mine", "splash": 6.0, "splash_damage": 160.0},
}
