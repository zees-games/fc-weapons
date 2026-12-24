@tool
extends "aw_world_model_fit.gd"

## Ticking part of [AwWorldModel], split out for file size: whether a held gun runs its own `_process`
## or is one of the guns [code]aw_world_ticks.gd[/code] runs in one loop. The frame itself is
## [method _tick], which [AwWorldModel] defines.

## One ticker node runs every held gun's frame instead of each gun's `_process` (off by default; a game maps a cvar to it):
## same steps and order, one frame later in the tree, nothing a shot reads. A game thinning a gun calls
## [method set_ticking], which works either way. Turned off at run time, guns get `_process` back next frame.
static var central_tick := false

## Every held gun joins the ticker even with [member central_tick] off when the ticker can batch the
## holder poses: [member AwWorldModel.native_hold] on and GameSpice Sim's `GSSimWorldHoldBatch` loaded
## (one native call a frame for all guns instead of one each). [AwWorldModel] answers it.
func _wants_central() -> bool:
	return central_tick

const WorldTicks := preload("aw_world_ticks.gd")
const TICKS_META := &"fc_weapons_world_ticks"

## Whether this gun should be ticked (see [method set_ticking]), whether the ticker holds it, the
## process frame it last ticked in, and a suite's way of keeping one gun on its own `_process`.
var _tick_wanted := true
var _central := false
var _ticked_frame := -1
var _own_tick := false
## Off the ticker's list while [method set_ticking] has it stopped (a thinned far body's gun): the
## ticker's loop then never visits it, and [method set_ticking] puts it back.
var _parked := false
## The ticker running this frame when it batches the holder poses, else null: [method _tick] posts its
## row there instead of posing the holder itself.
var _batch_via: Node = null


## Starts or stops this gun's frame: `set_process` when it ticks itself, the ticker's skip when it is
## central. A game thinning far bodies calls this rather than `set_process`, which the central
## ticker cannot see. A stopped gun still builds a deferred model and runs a shown reload to its end (see [method _runs_stopped]).
func set_ticking(on: bool) -> void:
	_tick_wanted = on
	if not on:
		_rest_support()
	if _awake_by != null:
		_awake_by.set_awake_on(_awake_slot, on)
	elif _settled_by != null:
		_settled_by.set_settled_on(_settle_slot, on)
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


# hot-script: the node callback itself; the frame it starts is _tick
func _process(delta: float) -> void:
	_ticked_frame = Engine.get_process_frames()
	_tick(delta)
	if not _tick_wanted:
		set_process(_runs_stopped())
		return
	if not _own_tick and _wants_central() and not Engine.is_editor_hint():
		_join_central()


## Hands this gun to the tree's ticker and stops its own `_process`. Someone calling
## `set_process(true)` later just brings it back here for a frame; the stamp stops a double tick.
func _join_central() -> void:
	var ticks := _world_ticks()
	if ticks == null:
		return
	_tick_wanted = true
	set_process(false)
	if not _central:
		_central = true
		ticks.join(self)


## The ticker's call, once a frame: false drops this gun from its list. [param via] is the ticker
## when it batches the holder poses (see [member _batch_via]).
# hot-script: picks which loop (script, settled, awake) runs the gun next; the animation is GSSimWorldAwake
func _central_step(frame: int, delta: float, via: Node = null) -> bool:
	if not _central or not _wants_central():
		_central = false
		_parked = false
		set_process(_tick_wanted or _runs_stopped())
		return false
	if not _tick_wanted and not _runs_stopped():
		_parked = true
		return false
	if not is_inside_tree():
		# A pooled drop: entering the tree wakes it.
		return not (_settle_allowed() and _go_idle())
	if _ticked_frame == frame or not can_process():
		return true
	_ticked_frame = frame
	_batch_via = via
	_settle_want = false
	_idle_want = false
	_tick(delta)
	_batch_via = null
	if not _tick_wanted:
		return true  # a stopped gun's reload: parked by the next step once it is over
	if _idle_want and _go_idle():
		return false
	if _settle_want:
		_settle_want = false
		var ticks := _world_ticks()
		if ticks != null and ticks.settle(self):
			return false
	if native_awake and _can_awake():
		var ticks := _world_ticks()
		return ticks == null or not ticks.take_awake(self)
	return true


## Tells the ticker this gun has no frame to run until [method _wake].
func _go_idle() -> bool:
	var ticks := _world_ticks()
	if ticks == null:
		return false
	_idle_by = ticks
	ticks.rest_idle(self)
	return true


## Whether the switches let a gun leave the list; [code]aw_world_model_carry.gd[/code] answers it.
func _settle_allowed() -> bool:
	return false


## Whether the model still waits for a late addon group; [code]aw_world_model_awake.gd[/code] answers it.
func _waits_late() -> bool:
	return false


## Whether the library may run this gun's next frames; [code]aw_world_model_awake.gd[/code] answers it.
func _can_awake() -> bool:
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


## The support hand's place told once for a gun with no frame of its own, defined beside the every-frame version.
func _rest_support() -> void:
	pass


## One frame of the gun, defined by [AwWorldModel].
func _tick(_delta: float) -> void:
	pass
