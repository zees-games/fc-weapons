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
## This frame found nothing a later one would do (see [method _lies_idle]): the ticker drops the gun from its list.
var _idle_want := false
## The ticker that dropped this gun as idle; [method _wake] puts it back on the list.
var _idle_by: Object = null
## Whether a gun with something to animate gives its frame to GameSpice Sim's `GSSimWorldAwake` (see
## aw_world_model_awake.gd). Off, or without the library, the script runs it, with the same result.
static var native_awake := true
## Whether the library runs those guns' wall probe too (`set_wall_probe`), so no script runs for one 20 times a second.
static var native_wall_probe := true
## Whether `GSSimWorldAwake` exists, looked up once.
static var _awake_known := -1
## Whether it takes a gun's own reload dip (gs-sim API 36), looked up with it: without, a launcher's reload is the script's.
static var _awake_dips := false
## The ticker holding this gun's animation state in the library (null while the script does), and the slot there.
var _awake_by: Object = null
var _awake_slot := -1


## Something about the gun changed: its own frame runs again.
func _wake() -> void:
	_leave_awake()
	if _idle_by != null:
		var idle_ticks: Variant = _idle_by
		_idle_by = null
		if is_instance_valid(idle_ticks):
			idle_ticks.unrest(self)
	if _settled_by == null:
		return
	var ticks: Variant = _settled_by
	_settled_by = null
	if is_instance_valid(ticks):
		ticks.unsettle(self, _settle_slot)
	_settle_slot = -1


## Takes the animation state back from the library, for a change it is not told about on its own.
func _leave_awake() -> void:
	if _awake_by == null:
		return
	var ticks: Variant = _awake_by
	_awake_by = null
	if is_instance_valid(ticks):
		ticks.leave_awake(self, _awake_slot)
	_awake_slot = -1


## Reads the animation state back while the library keeps it, for a reader outside the frame.
func _pull_awake() -> void:
	if _awake_by != null:
		_awake_by.pull_awake(self, _awake_slot)
