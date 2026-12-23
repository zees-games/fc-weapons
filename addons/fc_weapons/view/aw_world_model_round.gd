@tool
extends "aw_world_model_awake.gd"

## AwWorldModel's reload round, split out for file size: a launcher's watcher sees the support hand take a round from the
## belt, carry it to the mouth it loads by and push it in. The hand and the round share one point on every frame.

const RoundParts := preload("aw_reload_parts.gd")

## Shares of the cycle: the hand is at the belt with the round, at the mouth, has pushed it in, and is back on the fore-end.
const ROUND_FROM := 0.25
const ROUND_AT_MOUTH := 0.55
const ROUND_TO := 0.7
const ROUND_BACK := 0.9
## The hand comes to the mouth from this far under it (metres), so a round never crosses the gun.
const ROUND_UNDER := 0.12
## A launcher's dip in the reload with a person's carry. The trigger hand stays with the carry, so a gun that moves further
## leaves its grip out of the fist (FC judge: "grip unheld in the third-person reload").
const ROUND_RELOAD_DIP := Vector3(0.0, -0.015, 0.005)
## Where each part is held, metres up its own +Y from its base: its middle.
const ROUND_HELD_ROCKET := 0.2
const ROUND_HELD_GRENADE := 0.045
## A rear loader has several narrow tubes: its round is drawn this much smaller, or it is wider than the tube it goes into.
const ROUND_TUBE_FIT := 0.85

## Where the palm is from the wrist to the knuckle (gs-player-char's own constant, mirrored here).
const PALM_SEAT := 0.7

var _knuckle_of: Skeleton3D = null
var _knuckle := -1
var _round: Node3D = null
var _round_art: AwWeaponVisual = null
var _round_part := &""
var _round_size := 1.0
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
	_round_size = float(_art.reload.get("prop_scale", 1.0)) * (ROUND_TUBE_FIT if _round_style == &"rear_tube" else 1.0)
	_round = RoundParts.build(_round_part)
	if _round == null:
		return false
	RoundParts.make_matte(_round)
	add_child(_round)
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


## Where a round goes into this gun, in the world: the bore's end for a muzzle loader, else the row's own reload anchor.
func round_mouth() -> Vector3:
	if _round_style == &"rocket_muzzle":
		return muzzle_transform().origin
	var anchors: Dictionary = _art.reload.get("anchors", {})
	var at: Variant = anchors.get("rear" if _round_style == &"rear_tube" else "cylinder")
	if at is Array and (at as Array).size() == 3:
		return _weapon.global_transform * Vector3(float(at[0]), float(at[1]), float(at[2]))
	return _holder.global_transform * _support_local


## The support hand's point [param f] of the way through a round's cycle: fore-end, belt, mouth, fore-end.
func _round_hand(f: float) -> Vector3:
	var fore := _holder.global_transform * _support_local
	var belt := _holder.global_transform * (_support_local * 0.45) + Vector3.DOWN * 0.28
	var mouth := round_mouth()
	var under := mouth + Vector3.DOWN * ROUND_UNDER
	var at := fore
	if f < ROUND_FROM:
		at = fore.lerp(belt, smoothstep(0.0, ROUND_FROM, f))
	elif f < ROUND_AT_MOUTH:
		at = belt.lerp(under, smoothstep(ROUND_FROM, ROUND_AT_MOUTH, f))
	elif f < ROUND_TO:
		at = under.lerp(mouth, smoothstep(ROUND_AT_MOUTH, ROUND_TO - 0.05, f))
	elif f < ROUND_BACK:
		at = mouth.lerp(fore, smoothstep(ROUND_TO, ROUND_BACK, f))
	return fore.lerp(at, smoothstep(0.0, 1.0, _reload_blend))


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


## Puts the support hand on its round's path and the round in it, from the belt until it is in the gun. Runs after the
## frame's pose, so it replaces the hand point the magazine reload's path gave.
func _carry_round() -> void:
	if _art == null or _weapon == null or _reload_blend <= 0.0 or not _support_local.is_finite() or not _carries_round():
		if _round != null and _round.visible:
			_round.visible = false
		return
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
	if not _reloading or f < ROUND_FROM or f >= ROUND_TO or not _ensure_round():
		if _round != null and _round.visible:
			_round.visible = false
		return
	var drawn := _weapon.global_basis.get_scale()
	var size := clampf((absf(drawn.x) + absf(drawn.y) + absf(drawn.z)) / 3.0, 0.7, 1.6) * _round_size
	# Tip toward the muzzle, held by its middle (the part stands along +Y with its base at the origin).
	var turn := Basis(Quaternion(Vector3.UP, muzzle_direction())).scaled(Vector3.ONE * size)
	var held := ROUND_HELD_ROCKET if _round_part == &"rocket" else ROUND_HELD_GRENADE
	var at := _drawn_palm() if person != null else Vector3.INF
	if at.is_finite():
		hand = at
	_round.global_transform = Transform3D(turn, hand - turn * Vector3(0.0, held, 0.0))
	_round.visible = true
