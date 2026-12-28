extends Node
## One view model's watch over the world's lights. Suns light every layer by default, so the gun went silver or near-black as the camera turned: the view layer
## leaves their cull masks (not a view model's own lights: that left those guns on ambient). World lamps do light the gun, so they go on the view layer, all the
## wall-free pass sees. Lights built later get the same: a match's sun comes after the view model and, left out, darkened a gun touching a wall.
## gs-sim walks and watches them: no script runs for the nodes a match adds. Without the library the lights stay as the map made them.

const NATIVE := &"GSSimViewLights"

var view_group: StringName
var _native: Object = null


## Every light in the tree now, and each one added from here on, for view layer [param layer].
func sweep(layer: int, group: StringName) -> void:
	view_group = group
	if _native == null and ClassDB.class_exists(NATIVE):
		_native = ClassDB.instantiate(NATIVE)
	if _native != null:
		_native.call(&"sweep", get_tree(), layer, view_group)  # perf-lint: allow all once per view model built
