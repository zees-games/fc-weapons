extends Node

## Steps the wall marks of every [AwShotFx] that joined, in one GSSimMarkCrowd call a frame. Marks outlive every other
## effect by seconds, so most shooters were awake for them alone. [AwFxPool] makes one when the library has the class.

## The GSSimMarkCrowd.
var _crowd: RefCounted = ClassDB.instantiate(&"GSSimMarkCrowd")


func _ready() -> void:
	# Before any shooter's own frame (100): one joining this frame has stepped its marks already.
	process_priority = 99
	set_process(false)


func join(fx: AwShotFx, effects: RefCounted) -> void:
	_crowd.call(&"join", fx, effects)  # perf-lint: allow dynamic_call GSSimMarkCrowd is made through ClassDB (optional library)
	set_process(true)


func leave(fx: AwShotFx) -> void:
	_crowd.call(&"leave", fx.get_instance_id())  # perf-lint: allow dynamic_call GSSimMarkCrowd is made through ClassDB (optional library)


## How many shooters' marks it steps.
func joined() -> int:  # native-twin: GSSimMarkCrowd.count
	return _crowd.call(&"count")  # perf-lint: allow dynamic_call GSSimMarkCrowd is made through ClassDB (optional library)


func _process(delta: float) -> void:  # native-twin: GSSimMarkCrowd.advance
	var over: PackedInt64Array = _crowd.call(&"advance", delta, AwShotFx.MARK_LIFE)  # perf-lint: allow dynamic_call GSSimMarkCrowd is made through ClassDB (optional library)
	for i in range(0, over.size(), 2):
		var fx := instance_from_id(over[i]) as AwShotFx
		if fx != null:
			fx._marks_over(over[i + 1])
	if not over.is_empty() and joined() == 0:
		set_process(false)


## Its shooters step their own marks from here on.
func _exit_tree() -> void:
	for id: int in _crowd.call(&"leave_all"):  # perf-lint: allow dynamic_call GSSimMarkCrowd is made through ClassDB (optional library)
		var fx := instance_from_id(id) as AwShotFx
		if fx != null:
			fx._leave_marks()
