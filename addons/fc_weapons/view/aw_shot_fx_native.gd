extends "aw_shot_fx_audio.gd"

## What AwShotFx knows of its shots in the air: gs-sim draws and ages them all ([method AwFxPool.make_shot_crowd]) and counts them.
## Without the library none is drawn.

## The native kinds by the script's.
const NATIVE_KINDS := {
	&"tracer": 0, &"beam": 1, &"petal": 1, &"flashlight": 2, &"flash": 3, &"spark": 4, &"puff": 5, &"hit": 6, &"mist": 7,
}

## The shot crowd (aw_shot_crowd.gd) once this shooter fired, or null.
var _shot_crowd: Node
## Set while [method Node._process] runs: a step asked for by hand steps this shooter's shots too.
var _in_process := false


## How many effects of native [param kind] (-1 for all) the shot crowd shows for this shooter.
func _in_crowd(kind: int = -1) -> int:
	return _shot_crowd.call(&"count", self, kind) if is_instance_valid(_shot_crowd) else 0  # perf-lint: allow dynamic_call aw_shot_crowd.gd has no class_name


## What the shot crowd draws for this shooter, effects then marks; with [param look] only what is drawn with that material.
func shown_nodes(look: Material = null) -> Array[Node3D]:
	if not is_instance_valid(_shot_crowd):
		return []
	var all: Array[Node3D] = _shot_crowd.call(&"nodes", self)  # perf-lint: allow dynamic_call aw_shot_crowd.gd has no class_name
	return all if look == null else all.filter(func(node: Node3D) -> bool: return node.get("material_override") == look)


## Where each tracer in the air starts and ends, in pairs, oldest first.
func tracer_ends() -> PackedVector3Array:
	return _shot_crowd.call(&"tracer_ends", self) if is_instance_valid(_shot_crowd) else PackedVector3Array()  # perf-lint: allow dynamic_call aw_shot_crowd.gd has no class_name
