extends Node

## The one node ticking every held gun under [member AwWorldModel.central_tick] (one dispatch, not two calls a gun), hung at
## the root on main-loop metadata (docs/gdscript-hazards.md). With `GSSimWorldHoldBatch` it batches holder poses, else each
## gun poses itself; idle guns move to `GSSimWorldSettled`, animating ones to `GSSimWorldAwake` (see aw_world_model_*.gd).

## Typed, yet each entry is read into a Variant: a model freed since it joined is still on the list until this frame drops it.
var _models: Array[Node] = []
## The native batch, null without the library; this frame's rows and the guns whose holders they pose.
var batch: Object = null
## Whether the batch has the reload's support-hand keys (the first gun to open a slot gives them).
var support_keys_set := false
var _rows := PackedFloat64Array()
var _posed: Array[Node] = []
## `GSSimWorldSettled`, null without the library, and the guns at rest by its slot (null for a free one).
var settled: Object = null
var _resting: Array[Node] = []
var _resting_count := 0
## `GSSimWorldAwake`, null without the library, and the guns it animates by its slot (null for a free one).
var awake: Object = null
var _waking: Array[Node] = []
var _waking_count := 0
## Guns with no frame to run (lying dropped, or pooled outside the tree) by instance id: kept only to hand them back when
## a switch goes off, and counted.
var _idle: Dictionary[int, bool] = {}


func _init() -> void:
	if ClassDB.class_exists(&"GSSimWorldHoldBatch"):
		batch = ClassDB.instantiate(&"GSSimWorldHoldBatch")
	if ClassDB.class_exists(&"GSSimWorldSettled"):
		settled = ClassDB.instantiate(&"GSSimWorldSettled")
	if ClassDB.class_exists(&"GSSimWorldAwake"):
		awake = ClassDB.instantiate(&"GSSimWorldAwake")


func join(model: Node) -> void:
	_models.append(model)


## Takes [param model], which has nothing to do, off the list until [method unrest].
func rest_idle(model: Node) -> void:
	_idle[model.get_instance_id()] = true


## Puts an idle [param model] back on the list, or parks it when [code]set_ticking[/code] has it stopped.
func unrest(model: Node) -> void:
	forget(model.get_instance_id())
	var held: Variant = model
	if held._tick_wanted:
		_models.append(model)
	else:
		held._parked = true


## An idle gun is gone.
func forget(id: int) -> void:
	_idle.erase(id)


## Takes [param model] off the script's loop while it is at rest; false without the library.
func settle(model: Node) -> bool:
	if settled == null:
		return false
	var held: Variant = model
	var slot: int = held._open_settled(settled)
	if slot >= _resting.size():
		_resting.resize(slot + 1)
	_resting[slot] = model
	_resting_count += 1
	held._settled_by = self
	held._settle_slot = slot
	return true


## Puts a settled [param model] back on the list, or parks it when [code]set_ticking[/code] has it stopped.
func unsettle(model: Node, slot: int) -> void:
	var held: Variant = model
	held._wall_clock = settled.call(&"close", slot)  # perf-lint: allow dynamic_call GSSimWorldSettled is optional (ClassDB); once as a gun wakes
	_resting[slot] = null
	_resting_count -= 1
	if held._tick_wanted:
		_models.append(model)
	else:
		held._parked = true


## [code]AwWorldModel.set_ticking[/code] for a settled gun.
func set_settled_on(slot: int, on: bool) -> void:
	settled.call(&"set_on", slot, on)  # perf-lint: allow dynamic_call GSSimWorldSettled is optional (ClassDB); when a game thins a body


## Hands [param model]'s animation state to the library; false without it.
func take_awake(model: Node) -> bool:
	if awake == null:
		return false
	var held: Variant = model
	if _waking.is_empty():
		awake.call(&"set_shared_keys", held._key_rows(held.RELOAD_SUPPORT_KEYS), held._key_rows(held.INSPECT_KEYS))  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); once
	var slot: int = held._open_awake(awake)
	if slot >= _waking.size():
		_waking.resize(slot + 1)
	_waking[slot] = model
	_waking_count += 1
	held._awake_by = self
	held._awake_slot = slot
	held._tell_parts()
	return true


## The animation state of the gun in [param slot] written back to [param model], which stays in the library.
func pull_awake(model: Node, slot: int) -> void:
	var held: Variant = model
	held._take_state(awake.call(&"state", slot), awake.call(&"support_sent", slot))  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); as a gun leaves, or a loose part moves


## Gives [param model] its state and its own frame back, or parks it when [code]set_ticking[/code] has it stopped.
func leave_awake(model: Node, slot: int) -> void:
	_drop_awake(model, slot)
	var held: Variant = model
	if held._tick_wanted:
		_models.append(model)
	else:
		held._parked = true


func _drop_awake(model: Node, slot: int) -> void:
	pull_awake(model, slot)
	awake.call(&"close", slot)  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); once as a gun leaves
	_waking[slot] = null
	_waking_count -= 1


## [code]AwWorldModel.set_ticking[/code] for a gun the library animates.
func set_awake_on(slot: int, on: bool) -> void:
	awake.call(&"set_on", slot, on)  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); when a game thins a body


## How many guns are ticked, settled and idle ones included; one told to stop is not. For a suite.
func count() -> int:
	var on := _models.size()
	for model: Variant in _resting:
		if is_instance_valid(model) and model._tick_wanted:
			on += 1
	for model: Variant in _waking:
		if is_instance_valid(model) and model._tick_wanted:
			on += 1
	for id in _idle:
		var model: Variant = instance_from_id(id)
		if model != null and model._tick_wanted:
			on += 1
	return on


## How many guns have no frame to run at all. For a suite and a bench.
func idle() -> int:
	return _idle.size()


## How many guns the library animates. For a suite and a bench.
func waking() -> int:
	return _waking_count


## How many guns are at rest in the native loop. For a suite and a bench.
func resting() -> int:
	return _resting_count


## The idle guns' frame: one gun answers for the switches, and off hands them all back.
func _step_idle() -> void:
	for id in _idle:
		var first: Variant = instance_from_id(id)
		if first == null or first._settle_frame():
			return
		break
	for id: int in _idle.keys():
		var model: Variant = instance_from_id(id)
		if model != null:
			model._wake()


## The settled guns' frame: one native call, then the wall probes it says are due and the guns it hands back.
func _step_resting(frame: int, delta: float) -> void:
	for model: Variant in _resting:
		if is_instance_valid(model):
			if not model._settle_frame():
				_wake_all()
				return
			break
	var due: PackedFloat64Array = settled.call(&"step", delta)  # perf-lint: allow dynamic_call GSSimWorldSettled is optional (ClassDB); one call a frame for every gun at rest
	for i in range(0, due.size(), 2):
		var model: Variant = _resting[int(due[i])]
		if not is_instance_valid(model):
			continue
		if due[i + 1] < 0.0:
			model._wake()
		else:
			model._settled_probe(due[i + 1], frame, delta)


func _wake_all() -> void:
	for model: Variant in _resting:
		if is_instance_valid(model):
			model._wake()


## The animating guns' frame: the native first half, the wall rays it asks for, the native second half, then the
## weapons to show or hide, the loose parts to move and the guns that may settle.
func _step_awake(frame: int, delta: float) -> void:
	for model: Variant in _waking:
		if is_instance_valid(model):
			if not model._awake_frame():
				_leave_all()
				return
			break
	var due: PackedFloat64Array = awake.call(&"begin", delta)  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); one call a frame for every gun animating
	for i in range(0, due.size(), 3):
		var slot := int(due[i])
		var model: Variant = _waking[slot]
		if not is_instance_valid(model):
			continue
		if due[i + 1] < 0.0:
			model._wake()
		else:
			awake.call(&"set_wall", slot, model._awake_probe(due[i + 1], due[i + 2]))  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); once per wall probe
	var told: PackedInt32Array = awake.call(&"finish", delta)  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); one call a frame for every gun animating
	for i in range(0, told.size(), 2):
		var slot := told[i]
		var model: Variant = _waking[slot]
		if not is_instance_valid(model):
			continue
		var bits := told[i + 1]
		if bits & 3:
			model._show_in_hand((bits & 1) != 0)
		if bits & 4:
			pull_awake(model, slot)
			model._finish_parts()
			model._tell_parts()
		if bits & 8:
			_rest_awake(model, slot, frame)


## A gun with nothing left to animate goes to the settled ones; one that may not settle stays where it is.
func _rest_awake(model: Node, slot: int, frame: int) -> void:
	var held: Variant = model
	pull_awake(model, slot)
	if settled == null or not held._at_rest():
		return
	held._ticked_frame = frame
	held._awake_by = null
	held._awake_slot = -1
	_drop_awake(model, slot)
	if not settle(model):
		_models.append(model)


func _leave_all() -> void:
	for model: Variant in _waking:
		if is_instance_valid(model):
			model._wake()


## One gun's row for this frame's step; [param posed] guns get [code]_finish_frame[/code] after it.
func post(model: Node, row: PackedFloat64Array, posed: bool) -> void:
	_rows.append_array(row)
	if posed:
		_posed.append(model)


## Runs [param models]' frames the way the ticker does, with the native step, outside the tree's
## frame: for a bench and a suite that step guns with a fixed delta.
func advance_all(models: Array, delta: float) -> void:  # perf-lint: allow untyped_array bench and suite entry, not the frame
	var via: Node = self if batch != null else null
	for model: Variant in models:
		model._batch_via = via
		model.advance(delta)
		model._batch_via = null
	_flush()


func _flush() -> void:
	if not _rows.is_empty():
		batch.call(&"step", _rows)  # perf-lint: allow dynamic_call GSSimWorldHoldBatch is optional (ClassDB); one call a frame for every gun
		_rows.clear()
	for model: Variant in _posed:
		if is_instance_valid(model):
			model._finish_frame()
	_posed.clear()


func _process(delta: float) -> void:
	var frame := Engine.get_process_frames()
	var via: Node = self if batch != null else null
	if not _idle.is_empty():
		_step_idle()
	if _resting_count > 0:
		_step_resting(frame, delta)
	if _waking_count > 0:
		_step_awake(frame, delta)
	var kept := 0
	var listed := _models.size()
	for i in listed:
		var model: Variant = _models[i]
		if is_instance_valid(model) and model._central_step(frame, delta, via):
			_models[kept] = model
			kept += 1
	# A gun that joined during the loop stands past the ones it visited.
	for i in range(listed, _models.size()):
		_models[kept] = _models[i]
		kept += 1
	_models.resize(kept)
	if via != null:
		_flush()
