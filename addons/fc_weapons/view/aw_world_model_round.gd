@tool
extends "aw_world_model_awake.gd"

## AwWorldModel's reload round, split out for file size: a launcher's watcher sees the support hand take a round from the
## belt, carry it to the mouth it loads by and push it in. The hand and the round share one point on every frame.

const RoundParts := preload("aw_reload_parts.gd")

const Tubes := preload("aw_reload_tubes.gd")

## The share of the cycle a gun that takes one round has it pushed in by, and of a round's own share it is on its line behind
## the bore by. GSSimWorldRound has the rest of the path.
const ROUND_TO := 0.7
const ROUND_LINED := 0.55
## Where each part is held, metres up its own +Y from its base: its middle.
const ROUND_HELD_ROCKET := 0.2
const ROUND_HELD_GRENADE := 0.045

## Carries the round: the support hand's path, the round in it and the drum, one call a frame.
static var _carrier: Object = GSNativeHooks.make(&"GSSimWorldRound", "others see a launcher reloaded with no round")

## The knuckle the round is held by on [member _knuckle_of], found by the library.
var _knuckle_of: Skeleton3D = null
var _knuckle := -1
var _round: Node3D = null
var _round_art: AwWeaponVisual = null
var _round_part := &""
var _round_size := 1.0
## The round's own length and how far up it the hand holds it (metres), and the mouths it goes in by, in the gun's space.
var _round_long := Tubes.GRENADE_LONG
var _round_held_at := ROUND_HELD_GRENADE
var _round_mouths := PackedVector3Array()
## How many rounds a reload shows: one to each tube or chamber (a watcher is not sent the count).
var _rounds := 1
## The drum of a gun whose row names one, turned a chamber a round as in the hands' own view, and its rest.
var _round_drum: Node3D = null
var _round_drum_rest := Transform3D.IDENTITY
## The round in a muzzle loader's tube. A watcher is not sent the ammunition, so it is what they saw: loaded when drawn, empty
## from the shot, loaded again once the reload has pushed the next one in.
var _seated: Node3D = null
var _seated_in := true


## Builds the reload round when there is none or the art's changed (once per equip, not per frame); false when it has no part.
func _ensure_round() -> bool:
	if _round != null and is_instance_valid(_round) and _round_art == _art:
		return true
	var part := StringName(str(_art.reload.get("round", "grenade" if _round_style == &"cylinder" else "rocket")))
	if _round != null and is_instance_valid(_round):
		_round.queue_free()
	_round_part = part
	_round_art = _art
	_round_size = float(_art.reload.get("prop_scale", 1.0))
	var rocket := AwMissileArt.is_rocket(part)
	_round_long = float(_art.reload.get("round_length", Tubes.ROCKET_LONG)) if rocket else Tubes.GRENADE_LONG
	_round_held_at = ROUND_HELD_ROCKET if rocket else ROUND_HELD_GRENADE
	_round_mouths = _mouths_of(_art.reload)
	_round = RoundParts.build(_round_part)
	if _round == null:
		return false
	RoundParts.make_matte(_round)
	add_child(_round)
	_rounds = maxi((_art.reload.get("bores", []) as Array).size(), 1)  # perf-lint: allow untyped_array a row of the art table
	_round_drum = null
	# A hinged breech (`rear_tube`) has a `drum` too, and is not a cylinder to index round.
	if _art.reload.has("drum") and _round_style != &"rear_tube":
		_rounds = int(360.0 / Tubes.STEP)
		_round_drum = _weapon.find_child(String(_art.reload.drum.node), true, false) as Node3D
		_round_drum_rest = _round_drum.transform if _round_drum != null else Transform3D.IDENTITY
	return true


## Builds the round in the tube's mouth, on the holder and never under the weapon (a spare is reused).
func _build_seated(art: AwWeaponVisual) -> void:
	if RoundStyle.style_of(art) != &"rocket_muzzle":
		return
	_seated = RoundParts.loaded_round(StringName(str(art.reload.get("round", "rocket"))))
	if _seated == null:
		return
	var reach := art.muzzle_distance if art.muzzle_distance > 0.0 else AwModelCache.muzzle_distance(art.model_path, art.model_forward)
	var forward := art.model_forward.normalized()
	_seated.transform = _weapon.transform * Transform3D(Basis(Quaternion(Vector3.UP, forward)),
		forward * (reach - RoundStyle.ROCKET_INSET) + art.muzzle_offset)
	_seated.visible = _seated_in
	_holder.add_child(_seated)


func _set_seated(there: bool) -> void:
	_seated_in = there
	if _seated != null and is_instance_valid(_seated):
		_seated.visible = there


## A reload empties the tube, if the shot was not seen; one that ended with its round pushed in leaves it loaded.
func _seat_on_reload(reloading: bool) -> void:
	if reloading and not _reloading:
		_set_seated(false)
	elif _reloading and not reloading and _reload_time >= ROUND_TO * _reload_period:
		_set_seated(true)


## Where round [param i] goes into this gun, in the world: the bore's end for a muzzle loader, else the row's own mouth of that tube.
func round_mouth(i: int = 0) -> Vector3:
	return _carrier.call(&"mouth", self, i) if _carrier != null else muzzle_transform().origin  # perf-lint: allow dynamic_call one native call does the whole step


## The mouths a round goes in by, from the art's [param row]: one to a bore, else the anchor of its breech or its drum.
func _mouths_of(row: Dictionary) -> PackedVector3Array:
	var anchors: Dictionary = row.get("anchors", {})
	var bores: Array = row.get("bores", [])  # perf-lint: allow untyped_array a row of the art table, once per equip
	var from: Array = bores if not bores.is_empty() else [anchors.get("rear" if _round_style == &"rear_tube" else "cylinder")]  # perf-lint: allow untyped_array once per equip
	var mouths := PackedVector3Array()
	for at: Variant in from:
		if at is Array and (at as Array).size() == 3:
			mouths.append(Vector3(float(at[0]), float(at[1]), float(at[2])))
	return mouths


## Which round is in hand at [param f] and how far through its own share it is ([method _round_hand]); x -1 before the first.
func _round_share(f: float) -> Vector2:
	return _carrier.call(&"share", _rounds, f) if _carrier != null else Vector2(-1.0, 0.0)  # perf-lint: allow dynamic_call one native call does the whole step


## The support hand's point [param f] of the way through the cycle: fore-end, then for each round the belt, up under its line, onto
## the line, straight in along the bore; then the fore-end.
func _round_hand(f: float) -> Vector3:
	return _carrier.call(&"hand", self, f) if _carrier != null else Vector3.ZERO  # perf-lint: allow dynamic_call one native call does the whole step


## Puts the support hand on its rounds' path and each round in it, from the belt until it is in the gun. Runs after the
## frame's pose, so it replaces the hand point the magazine reload's path gave.
func _carry_round() -> void:
	if _carrier != null:
		_carrier.call(&"carry", self)  # perf-lint: allow dynamic_call one native call does the whole step
