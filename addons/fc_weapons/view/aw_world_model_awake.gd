@tool
extends "aw_world_model_carry.gd"

## AwWorldModel while it animates, split out for file size: a carried gun on the ticker gives its animation state to
## GameSpice Sim's `GSSimWorldAwake`, which owns it from then on. Whatever changes that state here tells the library as
## it does. A change to the model takes the state back until the ticker next opens a slot.

const RoundStyle := preload("aw_reload_sequence.gd")

## Reload styles whose round is carried to the gun in the support hand and shown to a watcher.
const ROUND_STYLES: Array[StringName] = [&"rocket_muzzle", &"rear_tube", &"cylinder"]
## The model was missing at equip while a late addon group was on its way: built again once the group is mounted.
var _late_wait := false

## The art [member _round_style] was read from.
var _round_for: AwWeaponVisual = null
var _round_style := &""


## A gun being stopped takes its state back from the library: a slot switched off would freeze a reload half way, or
## one told of later, and [method _runs_stopped] needs the blend as it is now. One at rest there keeps its slot, only
## switched off, as a settled gun does.
func set_ticking(on: bool) -> void:
	if not on and _awake_by != null and _tick_wanted:
		_pull_awake()
		if not (_nothing_moves() and _wall_target == 0.0 and _carry_wall == 0.0 and _wall_amount == 0.0):
			_leave_awake()
	super(on)


## A stopped gun the library animates is asked how far its reload got.
func is_ticking() -> bool:
	if not _tick_wanted:
		_pull_awake()
	return super()


## Whether no animation is under way, by the state as last read: what [method AwWorldModel.advance] rests on.
func _nothing_moves() -> bool:
	return _kick <= 0.00001 and _action >= 1.0 and _sprint <= 0.0 and not _sprint_was_on and _reload_blend <= 0.0 \
			and not _reloading and _inspect_shown <= 0.0 and not _inspect_was_on and _mag == null


## Whether this gun is reloaded with a round the support hand carries to it (the launchers).
func _carries_round() -> bool:
	if _round_for != _art:
		_round_for = _art
		_round_style = RoundStyle.style_of(_art) if _art != null else &""
	return _round_style in ROUND_STYLES


## Art and authored motion change on equip, never while the ticker advances.
var _support_keys_native := _key_rows(RELOAD_SUPPORT_KEYS)
var _inspect_keys_native := _key_rows(INSPECT_KEYS)
var _action_keys_native := PackedFloat64Array()
var _rest_native := Transform3D.IDENTITY
var _muzzle_native := Vector3.ZERO
var _sprint_offset_native := Vector3.ZERO
var _sprint_rotation_native := Vector3.ZERO
var _round_native := false


func _cache_motion() -> void:
	ClassDB.class_call_static(&"GSSimRigHooks", &"aw_motion", self)


## The reload is over and the magazine is back where it was taken from.
func _clear_magazine() -> void:
	if _mag == null:
		return
	if _mag_own and is_instance_valid(_mag):
		_mag.transform = _mag_local
	else:
		MagCarve.merge_back(_mag)
	_mag = null
	_mag_own = false


## The art's sprint carry at full blend: its own offset and degrees, or its pose's. Needs [member _art].
func _sprint_world() -> Array[Vector3]:  # hot-script: rules not on a traced tick path (events, setup or a script override). Per-tick work here: WRITE IT IN RUST.
	var own_offset := _art.sprint_world_offset.is_finite()
	var own_turn := _art.sprint_world_rotation.is_finite()
	var base: Array = AwWeaponArtTable.sprint_world(_art.pose) if not (own_offset and own_turn) else _NO_SPRINT  # perf-lint: allow untyped_array AwWeaponArtTable.sprint_world's row
	_sprint_world_out[0] = _art.sprint_world_offset if own_offset else base[0]
	_sprint_world_out[1] = _art.sprint_world_rotation if own_turn else base[1]
	return _sprint_world_out


## [method _sprint_world]'s answer, refilled each call: [offset, degrees]. Read it before the next call.
var _sprint_world_out: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]


## Action keys as the kernels take them: seven floats a key (time, position, degrees).
# hot-script: rules runs when the weapon model or its keys are built. Per-tick work here: WRITE IT IN RUST.
static func _key_rows(keys: Array) -> PackedFloat64Array:  # perf-lint: allow untyped_array key rows mix a float and Vectors
	var rows := PackedFloat64Array()
	rows.resize(keys.size() * 7)
	var i := 0
	for key: Array in keys:  # perf-lint: allow untyped_array key rows mix a float and Vectors
		var pos: Vector3 = key[1]
		var rot: Vector3 = key[2]
		rows[i] = float(key[0])
		rows[i + 1] = pos.x
		rows[i + 2] = pos.y
		rows[i + 3] = pos.z
		rows[i + 4] = rot.x
		rows[i + 5] = rot.y
		rows[i + 6] = rot.z
		i += 7
	return rows
