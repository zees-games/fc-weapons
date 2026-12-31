extends GSSimAwWorldTicks

## The one node every held gun is run from, hung at the root on main-loop metadata (docs/gdscript-hazards.md).
## GameSpice Sim's `GSSimWorldAwake` runs them all in one call a frame and calls a gun only as something about it changes;
## this node hands guns to it as they are drawn. Without the library a held gun stands in its rest pose.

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
var _spares: GDScript = AwModelSpares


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


func pull_awake(model: Node3D, slot: int, left := false) -> void:
	read_awake(model, slot, left)


## Takes a gun back from the library, to be handed over again on its next frame.
func leave_awake(model: Variant, slot: int) -> void:
	_drop_awake(model, slot)
	if by_hand:
		model._central = false
		model.set_process(true)
	else:
		unrest(model)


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


## Runs [param models]' frame with a delta of the caller's, outside the tree's: for a bench and a suite.
func advance_all(models: Array, delta: float) -> void:  # perf-lint: allow untyped_array bench and suite entry, not the frame
	for model: Variant in models:
		hand_step(model)
	advance_awake(delta)
