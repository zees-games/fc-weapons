@tool
extends "aw_world_model_fit.gd"

## Ticking part of [AwWorldModel], split out for file size: how a held gun gets onto the list of
## [code]aw_world_ticks.gd[/code], the one node whose native call animates them all, and off it again.

## Does nothing since every held gun shares the ticker; kept for a game that maps a cvar to it.
static var central_tick := false

const WorldTicks := preload("aw_world_ticks.gd")
const TICKS_META := &"fc_weapons_world_ticks"

## Whether this gun should be ticked (see [method set_ticking]), whether the ticker holds it, and the process frame it
## was last handed over in.
var _tick_wanted := true
var _central := false
var _ticked_frame := -1
## Off the ticker's list while [method set_ticking] has it stopped (a thinned far body's gun): the
## ticker's loop then never visits it, and [method set_ticking] puts it back.
var _parked := false

## Starts or stops this gun's frame. A game thinning far bodies calls this rather than `set_process`, which the central
## ticker cannot see. A stopped gun still builds a deferred model and runs a shown reload to its end (see [method _runs_stopped]).
func set_ticking(on: bool) -> void:
	_tick_wanted = on
	if not on:
		_rest_support()
	if _awake_by != null:
		_awake_by.set_awake_on(_awake_slot, on)
	elif not _central:
		set_process(on or _runs_stopped())
	elif on:
		_unpark()


## Puts a parked gun back on the ticker's list.
# hot-script: runs once as a stopped gun is started again, only a list membership
func _unpark() -> void:
	if not _parked:
		return
	_parked = false
	var ticks := _world_ticks()
	if ticks != null:
		ticks.join(self)


## Whether a gun [method set_ticking] stopped runs its frame all the same, until this is false again;
## [code]aw_world_model_awake.gd[/code] answers it.
# hot-script: answers which loop owns the gun; no arithmetic to move
func _runs_stopped() -> bool:
	return false


## Starts the frame of a stopped gun that has a reason to run it (see [method _runs_stopped]).
# hot-script: runs once as a reload is told of, only a list membership
func _run_stopped() -> void:
	if _tick_wanted or not _runs_stopped():
		return
	if _central:
		_unpark()
	else:
		set_process(true)


## Whether this gun's frame runs, by [method set_ticking] or by `set_process` while it ticks itself.
func is_ticking() -> bool:
	return (_tick_wanted or _runs_stopped()) if _central else is_processing()


# hot-script: runs once, a gun's first frame puts it on the ticker's list
func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if _tick_wanted or _runs_stopped():
		_join_central()
	else:
		set_process(false)


## Hands this gun to the tree's ticker and stops its own `_process`. Someone calling
## `set_process(true)` later just brings it back here for a frame.
func _join_central() -> void:
	var ticks := _world_ticks()
	if ticks == null:
		return
	set_process(false)
	if not _central:
		_central = true
		ticks.join(self)


## The ticker's call until the library has the gun: false drops it from the list.
# hot-script: hands the gun to its loop once; the animation is GSSimWorldAwake
func _central_step(frame: int) -> bool:
	if not _central or _awake_by != null:
		return false
	if not _tick_wanted and not _runs_stopped():
		_parked = true
		return false
	if not is_inside_tree():
		return not _go_idle()  # a pooled drop: entering the tree wakes it
	if not can_process():
		return true
	_ticked_frame = frame
	return _wants_central(_world_ticks())


## Tells the library everything this gun's frames need; false while its model is still being built.
func _wants_central(_ticks: Node) -> bool:
	return false


## Tells the ticker this gun has no frame to run until [method _wake].
func _go_idle() -> bool:
	var ticks := _world_ticks()
	if ticks == null:
		return false
	_idle_by = ticks
	ticks.rest_idle(self)
	return true


## Whether the model still waits for a late addon group; [code]aw_world_model_awake.gd[/code] answers it.
func _waits_late() -> bool:
	return false


## The tree's ticker, made and parented at the end of the root on first use.
static func _world_ticks() -> Node:
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null:
		return null
	if loop.has_meta(TICKS_META):
		var held: Variant = loop.get_meta(TICKS_META)
		if is_instance_valid(held):
			return held
	var made := WorldTicks.new()
	made.name = "AwWorldTicks"
	made.process_mode = Node.PROCESS_MODE_ALWAYS
	loop.root.add_child.call_deferred(made)
	loop.set_meta(TICKS_META, made)
	return made


## The ticker, or null before any gun joined it. For a suite.
static func world_ticks() -> Node:
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null or not loop.has_meta(TICKS_META):
		return null
	var held: Variant = loop.get_meta(TICKS_META)
	return held if is_instance_valid(held) else null


## A stopped gun shown again (a respawn, a switch) hands its foregrip over once: no frame of its own does it.
func _notification(what: int) -> void:
	if what != NOTIFICATION_VISIBILITY_CHANGED or Engine.is_editor_hint():
		return
	if not _tick_wanted:
		if _central:
			_run_stopped()
		else:
			set_process(_runs_stopped())
	if visible and not is_ticking():
		_rest_support()


## The support hand's place told once for a gun with no frame of its own, defined beside the arm it reaches with.
func _rest_support() -> void:
	pass
