@tool
extends "aw_world_model_keys.gd"

## AwWorldModel and its place in the library, split out for file size: who holds a gun's animation state, and how it
## comes back when something about the gun changes that the library is not told of.

## Do nothing since the library runs every held gun; kept for a game that maps a cvar to them.
static var native_settle := true
static var native_awake := true
static var native_wall_probe := true
## The ticker that dropped this gun as idle; [method _wake] puts it back on the list.
var _idle_by: Object = null
## The ticker holding this gun's animation state in the library (null while the script does), and the slot there.
var _awake_by: Object = null
var _awake_slot := -1


## Something about the gun changed: it is handed over anew.
func _wake() -> void:
	_leave_awake()
	if _idle_by != null:
		var idle_ticks: Variant = _idle_by
		_idle_by = null
		if is_instance_valid(idle_ticks):
			idle_ticks.unrest(self)


## Takes the animation state back from the library, for a change it is not told about on its own.
func _leave_awake() -> void:
	if _awake_by == null:
		return
	var ticks: Variant = _awake_by
	if is_instance_valid(ticks):
		ticks.leave_awake(self, _awake_slot)
	_awake_by = null
	_awake_slot = -1


## Reads the animation state back while the library keeps it, for a reader outside the frame.
func _pull_awake() -> void:
	if _awake_by != null:
		_awake_by.pull_awake(self, _awake_slot)
