extends "aw_shot_fx_audio.gd"

## The live effects and wall marks of AwShotFx, and gs-sim's GSSimShotEffects that ages and draws them when the library
## is installed: row for row with [member _live] and [member _marks], whose dictionaries the counts read either way.
## Without it, or with [member native_effects] off, [AwShotFx] steps them itself.

## The native kinds by the script's; a kind not here is drawn by the script.
const NATIVE_KINDS := {
	&"tracer": 0, &"beam": 1, &"petal": 1, &"flashlight": 2, &"flash": 3, &"spark": 4, &"puff": 5, &"hit": 6, &"mist": 7,
}

## Whether effects and marks are stepped in GSSimShotEffects. A shooter follows a change once it has none left.
static var native_effects := true

## What each effect still alive is: {node, age, life, kind, ...}. The age stands still while [member _native_fx] steps it.
var _live: Array[Dictionary] = []

## The marks on the world still showing, oldest first: {node, born}. See [constant AwShotFx.MAX_MARKS].
var _marks: Array[Dictionary] = []
## Seconds of mark time so far; a mark's age is this minus its [code]born[/code].
var _mark_clock := 0.0

## The GSSimShotEffects holding both lists' rows, or null.
var _native_fx: RefCounted

## The [AwFxPool]'s mark crowd while it steps [member _marks] and this shooter sleeps, or null.
var _crowd: Node
## The [AwFxPool]'s shot crowd (aw_shot_crowd.gd) once it drew a shot of this shooter, or null.
var _shot_crowd: Node
## Set while [method Node._process] runs: a step asked for by hand takes the marks back first.
var _in_process := false


## Picks who steps the lists. Called before a row is added; only empty lists change hands.
func _pick_native_fx() -> void:
	if not (_live.is_empty() and _marks.is_empty()):
		return
	var want := native_effects and ClassDB.class_exists(&"GSSimShotEffects")
	if want != (_native_fx != null):
		_native_fx = ClassDB.instantiate(&"GSSimShotEffects") if want else null


func _push_native_fx(node: Node3D, fx: Dictionary) -> void:
	if _native_fx == null:
		return
	var kind: int = NATIVE_KINDS.get(fx["kind"], -1)
	if _calls(fx.get("follow")) or _calls(fx.get("tether")):
		kind = -1
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	var p := 0.0
	var q := 0.0
	match kind:
		0:
			a = fx["from"]
			b = fx["to"]
			p = fx["length"]
			q = fx["width"]
		1:
			p = fx.get("hold", 0.0)
		2, 3:
			p = fx.get("energy", 0.0)
		7:
			a = fx["origin"]
			b = fx["drift"]
	var held: Variant = fx.get("light")
	var light: OmniLight3D = held as OmniLight3D if is_instance_valid(held) else null
	_native_fx.call(&"push", node, kind, float(fx["life"]), float(fx.get("size", 0.0)), a, b, p, q, light)  # perf-lint: allow dynamic_call GSSimShotEffects is made through ClassDB (optional library)


static func _calls(held: Variant) -> bool:
	return held is Callable and (held as Callable).is_valid()


## Tells the native half that the script dropped a row ([code]pop_front[/code], [code]pop_mark[/code]) or all of them.
func _tell_native_fx(what: StringName) -> void:
	if _native_fx != null:
		_native_fx.call(what)  # perf-lint: allow dynamic_call GSSimShotEffects is made through ClassDB (optional library)


## Takes the marks back, awake to step them.
func _leave_marks() -> void:
	if _crowd == null:
		return
	_crowd.call(&"leave", self)  # perf-lint: allow dynamic_call aw_mark_crowd.gd has no class_name
	_crowd = null
	if not _marks.is_empty():
		set_process(true)


## How many effects of native [param kind] (-1 for all) the shot crowd shows for this shooter.
func _in_crowd(kind: int = -1) -> int:
	return _shot_crowd.call(&"count", self, kind) if is_instance_valid(_shot_crowd) else 0  # perf-lint: allow dynamic_call aw_shot_crowd.gd has no class_name


func _crowd_marks() -> int:
	return _shot_crowd.call(&"mark_count", self) if is_instance_valid(_shot_crowd) else 0  # perf-lint: allow dynamic_call aw_shot_crowd.gd has no class_name


## Where each tracer in the air starts and ends, in pairs, oldest first, whoever draws it.
func tracer_ends() -> PackedVector3Array:
	var ends := PackedVector3Array()
	if is_instance_valid(_shot_crowd):
		ends = _shot_crowd.call(&"tracer_ends", self)  # perf-lint: allow dynamic_call aw_shot_crowd.gd has no class_name
	for fx in _live:
		if fx["kind"] == &"tracer":
			ends.append(fx["from"])
			ends.append(fx["to"])
	return ends
