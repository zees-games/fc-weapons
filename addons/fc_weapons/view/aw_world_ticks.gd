extends Node

## The one node every held gun is run from, hung at the root on main-loop metadata (docs/gdscript-hazards.md).
## GameSpice Sim's `GSSimWorldAwake` poses and probes them all in one call a frame; this node hands guns to it as they are
## drawn and answers what it tells back. Without the library a held gun stands in its rest pose.

## Guns to hand to the library at the next frame. Typed, yet each entry is read into a Variant: a model freed since it
## joined is still on the list until this frame drops it.
var _models: Array[Node] = []
## `GSSimWorldAwake`, null without the library, and the guns it animates by its slot (null for a free one).
var awake: Object = null
var _waking: Array[Node] = []
var _waking_count := 0
## Guns with no frame to run (lying dropped, or pooled outside the tree) by instance id, counted.
var _idle: Dictionary[int, bool] = {}
## Guns drawn with another model until a late addon group arrives, woken once when it has.
var _late: Array[Node] = []
## A ticker stepped with a delta of the caller's ([method advance_all]) and never by the tree.
var by_hand := false


func _init() -> void:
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


## Wakes [param model] once its late addon group has settled.
func post(model: Node) -> void:
	if not _late.has(model):
		_late.append(model)


## Every gun that waited for its late addon group.
func _wake_all() -> void:
	for model: Variant in _late:
		if is_instance_valid(model):
			model._wake()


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


## Writes the library's animation state of the gun in [param slot] back onto [param model]; [param left] ends its hold.
func pull_awake(model: Node, slot: int, left := false) -> void:
	var held: Variant = model
	held._take_state(awake.call(&"state", slot), awake.call(&"support_sent", slot), left)  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); as a gun leaves, or a loose part moves


## Takes a gun back from the library, to be handed over again on its next frame.
func leave_awake(model: Variant, slot: int) -> void:
	_drop_awake(model, slot)
	if by_hand:
		model._central = false
		model.set_process(true)
	else:
		unrest(model)


func _drop_awake(model: Node, slot: int) -> void:
	pull_awake(model, slot, true)
	awake.call(&"close", slot)  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); once as a gun leaves
	_waking[slot] = null
	_waking_count -= 1


## [code]AwWorldModel.set_ticking[/code] for a gun the library animates.
func set_awake_on(slot: int, on: bool) -> void:
	awake.call(&"set_on", slot, on)  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); when a game thins a body


## How many guns are ticked, animated and idle ones included; one told to stop is not. For a suite.
func count() -> int:
	var on := _models.size()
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


## One frame of every gun the library holds: a wall probe where one is due, then only what a gun has to do in script.
func _step_awake(delta: float) -> void:
	_step_idle()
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
		var bits := told[i + 1] if is_instance_valid(model) else 0
		if bits & 3:
			model._show_in_hand((bits & 1) != 0)
		if bits & 12:
			pull_awake(model, slot)
		if bits & 4:
			model._carry_round()
			model._tell_parts()
		if bits & 16:
			model._tell_arm(awake, slot)
		if bits & 32:
			model._clear_magazine()
		if bits & 8 and model._lies_idle():
			_drop_awake(model, slot)
			model._go_idle()


## Runs [param models]' frame with a delta of the caller's, outside the tree's: for a bench and a suite.
func advance_all(models: Array, delta: float) -> void:  # perf-lint: allow untyped_array bench and suite entry, not the frame
	for model: Variant in models:
		if model._awake_by != self:
			model._wake()
			model._tick(self)
	_step_awake(delta)
	_models.clear()


func _process(delta: float) -> void:
	if not _late.is_empty() and not AwModelCache.late_pending():
		_wake_all()
		_late.clear()
	# Handing over first: a gun the library gave back last frame loses no pose.
	if not _models.is_empty():
		_step_resting()
	if _waking_count > 0:
		_step_awake(delta)
	elif not _idle.is_empty():
		_step_idle()


## Hands every listed gun to the library; one whose model is still being built stays listed.
func _step_resting() -> void:
	var frame := Engine.get_process_frames()
	var kept := 0
	var listed := _models.size()
	for i in listed:
		var model: Variant = _models[i]
		if is_instance_valid(model) and model._central_step(frame):
			_models[kept] = model
			kept += 1
	# A gun that joined during the loop stands past the ones it visited.
	for i in range(listed, _models.size()):
		_models[kept] = _models[i]
		kept += 1
	_models.resize(kept)


## The model store's frame, asked for by one gun: an animating one, else an idle one.
func _step_idle() -> void:
	for model: Variant in _waking:
		if is_instance_valid(model):
			model._awake_frame()
			return
	for id in _idle:
		var first: Variant = instance_from_id(id)
		if first != null:
			first._awake_frame()
		return
