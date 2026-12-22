@tool
extends "aw_world_model_keys.gd"

## AwWorldModel at rest, split out for file size: a gun on the ticker with nothing left to animate gives its frame
## to GameSpice Sim's `GSSimWorldSettled`, which owns the list and the loop, until something about the gun changes.

## Whether a gun at rest leaves the script's loop. Off (or without the library, or for a person without
## `sprint_shown_changed`) every gun runs its own frame, with the same result.
static var native_settle := true
## Whether `GSSimWorldSettled` exists, looked up once.
static var _settle_known := -1
## The ticker holding this gun as settled (null while its own frame runs), and the slot there.
var _settled_by: Object = null
var _settle_slot := -1
## This frame found the gun at rest: the ticker may take it.
var _settle_want := false


## Something about the gun changed: its own frame runs again.
func _wake() -> void:
	if _settled_by == null:
		return
	var ticks: Variant = _settled_by
	_settled_by = null
	if is_instance_valid(ticks):
		ticks.unsettle(self, _settle_slot)
	_settle_slot = -1
