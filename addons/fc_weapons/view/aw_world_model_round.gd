@tool
extends "aw_world_model_awake.gd"

## AwWorldModel's reload round, split out for file size: a launcher's watcher sees the support hand take a round from the
## belt, carry it to the mouth it loads by and push it in. The hand and the round share one point on every frame.

const RoundParts := preload("aw_reload_parts.gd")

const Tubes := preload("aw_reload_tubes.gd")

## Shares of the cycle: the hand is at the belt with the round, has pushed it in, and is back on the fore-end.
const ROUND_FROM := 0.25
const ROUND_TO := 0.7
const ROUND_BACK := 0.9
## The same for a gun that takes several: the first round's start, the last one's end, the hand home.
const ROUNDS_FROM := 0.08
const ROUNDS_TO := 0.88
const ROUNDS_BACK := 0.97
## Shares of one round: up under its line, on the line behind the bore, pushed in; the rest is the way back to the belt.
const ROUND_UP := 0.42
const ROUND_LINED := 0.55
const ROUND_IN := 0.8
## A round lines up this far clear of the mouth (metres), and a rear loader's clear of the frame behind its tubes.
const ROUND_CLEAR := 0.03
const ROUND_CLEAR_REAR := 0.155
## The hand comes to the mouth from this far under it (metres), so a round never crosses the gun.
const ROUND_UNDER := 0.12
## A launcher's dip in the reload with a person's carry. The trigger hand stays with the carry, so a gun that moves further
## leaves its grip out of the fist (FC judge: "grip unheld in the third-person reload").
const ROUND_RELOAD_DIP := Vector3(0.0, -0.015, 0.005)
## Where each part is held, metres up its own +Y from its base: its middle.
const ROUND_HELD_ROCKET := 0.2
const ROUND_HELD_GRENADE := 0.045

## Where the palm is from the wrist to the knuckle (gs-player-char's own constant, mirrored here).
const PALM_SEAT := 0.7

var _knuckle_of: Skeleton3D = null
var _knuckle := -1
var _round: Node3D = null
var _round_art: AwWeaponVisual = null
var _round_part := &""
var _round_size := 1.0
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
	_round = RoundParts.build(_round_part)
	if _round == null:
		return false
	RoundParts.make_matte(_round)
	add_child(_round)
	_rounds = maxi((_art.reload.get("bores", []) as Array).size(), 1)  # perf-lint: allow untyped_array a row of the art table
	_round_drum = null
	if _art.reload.has("drum"):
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
	if _round_style == &"rocket_muzzle":
		return muzzle_transform().origin
	var anchors: Dictionary = _art.reload.get("anchors", {})
	var bores: Array = _art.reload.get("bores", [])  # perf-lint: allow untyped_array a row of the art table
	var at: Variant = bores[i % bores.size()] if not bores.is_empty() else anchors.get("rear" if _round_style == &"rear_tube" else "cylinder")
	if at is Array and (at as Array).size() == 3:
		return _weapon.global_transform * Vector3(float(at[0]), float(at[1]), float(at[2]))
	return _holder.global_transform * _support_local


## Which way a round lies outside its mouth: ahead of a muzzle loader, behind the others.
func _round_out() -> Vector3:
	return muzzle_direction() * (1.0 if _round_style == &"rocket_muzzle" else -1.0)


## Which round is in hand at [param f] and how far through its own share it is ([method _round_hand]); x -1 before the first.
func _round_share(f: float) -> Vector2:
	var from := ROUND_FROM if _rounds == 1 else ROUNDS_FROM
	var to := ROUND_TO if _rounds == 1 else ROUNDS_TO
	if f < from:
		return Vector2(-1.0, 0.0)
	# The last round has no way back to the belt: the hand goes home from the mouth.
	var each := (to - from) / (_rounds - 1.0 + ROUND_IN)
	var i := minf(floorf((f - from) / each), _rounds - 1.0)
	return Vector2(i, minf((f - from) / each - i, 1.0))


## The drawn size of a round's part, by the gun's own drawn size.
func _round_scale() -> float:
	var drawn := _weapon.global_basis.get_scale()
	return clampf((absf(drawn.x) + absf(drawn.y) + absf(drawn.z)) / 3.0, 0.4, 1.6) * _round_size


## Where on the round the palm is [param u] through its share, metres up the part from its base. It holds the middle, and slides
## to the tail as it pushes a round into a tube, or the hand would follow it in.
func _round_held(u: float) -> float:
	var held := ROUND_HELD_ROCKET if _round_part == &"rocket" else ROUND_HELD_GRENADE
	return held if _round_style == &"rocket_muzzle" else lerpf(held, 0.0, smoothstep(ROUND_LINED, ROUND_IN, u))


## The support hand's point [param f] of the way through the cycle: fore-end, then for each round the belt, up under its line, onto
## the line, straight in along the bore; then the fore-end.
func _round_hand(f: float) -> Vector3:
	var fore := _holder.global_transform * _support_local
	var belt := _holder.global_transform * (_support_local * 0.45) + Vector3.DOWN * 0.28
	var share := _round_share(f)
	var at := fore
	if share.x < 0.0:
		at = fore.lerp(belt, smoothstep(0.0, ROUND_FROM if _rounds == 1 else ROUNDS_FROM, f))
	else:
		var u := share.y
		var out := _round_out()
		var size := _round_scale()
		var mouth := round_mouth(int(share.x))
		var long := Tubes.ROCKET_LONG if _round_part == &"rocket" else Tubes.GRENADE_LONG
		var home := mouth + out * ((_round_held(1.0) - RoundStyle.ROCKET_INSET) * size if _round_style == &"rocket_muzzle" else 0.0)
		var clear := _weapon.global_basis.get_scale().x * (ROUND_CLEAR_REAR if _round_style == &"rear_tube" else ROUND_CLEAR)
		var lined := mouth + out * (clear + (_round_held(0.0) if _round_style == &"rocket_muzzle" else long - _round_held(0.0)) * size)
		var under := lined + Vector3.DOWN * ROUND_UNDER
		var last := share.x >= _rounds - 1.0
		if u < ROUND_UP:
			at = belt.lerp(under, smoothstep(0.0, ROUND_UP, u))
		elif u < ROUND_LINED:
			at = under.lerp(lined, smoothstep(ROUND_UP, ROUND_LINED, u))
		elif u < ROUND_IN:
			at = lined.lerp(home, smoothstep(ROUND_LINED, ROUND_IN, u))
		elif last:
			at = home.lerp(fore, smoothstep(ROUND_TO if _rounds == 1 else ROUNDS_TO, ROUND_BACK if _rounds == 1 else ROUNDS_BACK, f))
		else:
			at = home.lerp(belt, smoothstep(ROUND_IN, 1.0, u))
	return fore.lerp(at, smoothstep(0.0, 1.0, _reload_blend))


## Turns the drum a chamber for each round, while its hand is on the way up; at rest outside a reload.
func _turn_round_drum(share: Vector2) -> void:
	if _round_drum == null or not is_instance_valid(_round_drum):
		return
	var step := 0.0
	if share.x >= 0.0:
		step = _rounds - share.x - smoothstep(0.0, ROUND_UP, share.y)
	Tubes.turn(_round_drum, _round_drum_rest, _art.reload.drum.axis, Tubes.STEP * step)


## The support palm as the person's skeleton is posed now, in the world; INF for a person with no such bones. The round is
## drawn here, not at the point asked for: an arm still on its way there left the round in the air (FC judge, rocket reload).
func _drawn_palm() -> Vector3:
	if _arm_skeleton == null or not is_instance_valid(_arm_skeleton) or _arm_bones.size() < 2 or _arm_bones[1] < 0:
		return Vector3.INF
	var wrist := _arm_skeleton.get_bone_global_pose(_arm_bones[1])
	if _knuckle_of != _arm_skeleton:
		_knuckle_of = _arm_skeleton
		var fingers := _arm_skeleton.get_bone_children(_arm_bones[1])
		_knuckle = fingers[0] if not fingers.is_empty() else -1
	if _knuckle < 0:
		return _arm_skeleton.global_transform * wrist.origin
	return _arm_skeleton.global_transform * wrist.origin.lerp(_arm_skeleton.get_bone_global_pose(_knuckle).origin, PALM_SEAT)


## Puts the support hand on its rounds' path and each round in it, from the belt until it is in the gun. Runs after the
## frame's pose, so it replaces the hand point the magazine reload's path gave.
func _carry_round() -> void:
	if _art == null or _weapon == null or _reload_blend <= 0.0 or not _support_local.is_finite() or not _carries_round():
		if _round != null and _round.visible:
			_round.visible = false
			_turn_round_drum(Vector2(-1.0, 0.0))
		return
	var made := _ensure_round()
	var f := _reload_at()
	var hand := _round_hand(f)
	var person := _person()
	if person != null:
		hand = _reachable(hand, person)
		if _person_grips and _two_art and visible and _weapon.visible:
			person.call(&"set_support_grip", hand)  # perf-lint: allow dynamic_call only while a launcher reloads
			_support_sent = true
	if _reloading and f >= ROUND_TO and not _seated_in:
		_set_seated(true)
	var share := _round_share(f)
	_turn_round_drum(share if _reloading else Vector2(-1.0, 0.0))
	if not _reloading or not made or share.x < 0.0 or share.y >= ROUND_IN:
		if _round != null and _round.visible:
			_round.visible = false
		return
	var size := _round_scale()
	# Tip toward the muzzle, held by its middle (the part stands along +Y with its base at the origin).
	var turn := Basis(Quaternion(Vector3.UP, muzzle_direction())).scaled(Vector3.ONE * size)
	var held := _round_held(share.y)
	var at := _drawn_palm() if person != null else Vector3.INF
	if at.is_finite():
		hand = at
	_round.global_transform = Transform3D(turn, hand - turn * Vector3(0.0, held, 0.0))
	_round.visible = true
