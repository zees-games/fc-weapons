extends RefCounted
## Guns of other packs that bring their own shot layers (attack_N.ogg, body_N.ogg, ...). Written once when a pack registers;
## AwShotLayers reads it.

## id -> the directory its layers are in, ending in "/".
static var dirs: Dictionary[StringName, String] = {}
## id -> the stock class whose shot lies under its layers.
static var classes: Dictionary[StringName, StringName] = {}


## Idempotent. A shot player set up earlier picks the gun up at its next shot.
static func add(id: StringName, dir: String, weapon_class: StringName) -> void:
	dirs[id] = dir.trim_suffix("/") + "/"
	classes[id] = weapon_class


static func remove(id: StringName) -> void:
	dirs.erase(id)
	classes.erase(id)
