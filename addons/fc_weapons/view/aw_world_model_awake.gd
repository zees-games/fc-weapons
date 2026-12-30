@tool
extends "aw_world_model_carry.gd"

## AwWorldModel while it animates, split out for file size: a carried gun on the ticker gives its animation state to
## GameSpice Sim's `GSSimWorldAwake`, which owns it from then on. Whatever changes that state here tells the library as
## it does; anything else takes the state back ([method _wake]) and the script runs the gun's next frame.

const RoundStyle := preload("aw_reload_sequence.gd")

## Reload styles whose round is carried to the gun in the support hand and shown to a watcher.
const ROUND_STYLES: Array[StringName] = [&"rocket_muzzle", &"rear_tube", &"cylinder"]
## A launcher's dip in the reload with a person's carry. The trigger hand stays with the carry, so a gun that moves further
## leaves its grip out of the fist (FC judge: "grip unheld in the third-person reload").
const ROUND_RELOAD_DIP := Vector3(0.0, -0.015, 0.005)

## The model was missing at equip while a late addon group was on its way: built again once the group is mounted.
var _late_wait := false

## The art [member _round_style] was read from.
var _round_for: AwWeaponVisual = null
var _round_style := &""


func _waits_late() -> bool:
	return _late_wait


## Whether a launcher's reload is under way, its last blend back to the carry included.
func _round_moves() -> bool:
	return (_reloading or _reload_blend > 0.0) and _carries_round()


## A watcher sees a far gun's reload: the gun dips and its magazine or round is in the hand, which only the gun's frame
## does. A thinned body's magazine would else hang in mid-air. A deferred build is the frame's too, and so is noticing a
## late group's mount with nothing drawn yet: without them the hand stays empty. A hidden gun waits until it is shown.
func _runs_stopped() -> bool:
	return (_deferred or (_late_wait and _weapon == null) or _reloading or _reload_blend > 0.0 or _mag != null) \
			and is_visible_in_tree()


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


## Opens this gun's slot in [param native] (a `GSSimWorldAwake`) and hands its state over.
func _open_awake(native: Object) -> int:
	var person := _person()
	var two := _two_art and _person_grips
	var slot := int(native.call(&"open", self, _holder, _weapon, person, _carry, two,  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); once as a gun starts to animate
		_support_local if two else Vector3.ZERO, _support_sent))
	if _carry == null:
		native.call(&"set_free_hand", slot, wall_tilt_per_m, _wall_amount, _wall_was)  # perf-lint: allow dynamic_call once as a gun starts to animate
	if person != null and not person.has_signal(&"sprint_shown_changed"):
		native.call(&"set_polled", slot)  # perf-lint: allow dynamic_call once as a gun starts to animate
	_open_arm(native, slot, person, two)
	_open_bipod(native, slot)
	var sprint := _sprint_world()
	native.call(&"set_art", slot, _rest(), sprint[0], sprint[1])  # perf-lint: allow dynamic_call once as a gun starts to animate
	if _carries_round():
		native.call(&"set_reload_dip", slot, ROUND_RELOAD_DIP)  # perf-lint: allow dynamic_call once as a launcher starts to animate
	var state := PackedFloat64Array([_action, _action_seconds, float(_action_hides), _kick, float(_reloading), _reload_blend,
		_reload_time, _reload_period, _inspect, _inspect_shown, float(_inspect_told), float(_inspect_was_on), _sprint,
		float(_sprint_was_on), float(wall_response), wall_rate, _wall_clock, _wall_target, _carry_wall if _carry != null else _wall_amount, _action_release,
		_action_back, _action_back_scale])
	native.call(&"set_state", slot, state, _key_rows(_action_keys))  # perf-lint: allow dynamic_call once as a gun starts to animate
	return slot


## The state back from the library, in [method _open_awake]'s order. The keys, the reload flag and the wall's settings
## are the script's own writes, so they are current here already.
# hot-script: rules the state copied back once, as a gun leaves the library, rests or is asked
func _take_state(state: PackedFloat64Array, support_sent: bool, left := false) -> void:
	if left:
		_awake_by = null
		_awake_slot = -1
	if state.is_empty():
		return
	_action = state[0]
	_kick = state[3]
	_reload_blend = state[5]
	_reload_time = state[6]
	_inspect = state[8]
	_inspect_shown = state[9]
	_inspect_told = state[10] != 0.0
	_inspect_was_on = state[11] != 0.0
	_sprint = state[12]
	_sprint_was_on = state[13] != 0.0
	_wall_clock = state[16]
	_wall_target = state[17]
	if _carry != null:
		_carry_wall = state[18]
	else:
		_wall_amount = state[18]
		_wall_was = _wall_amount > 0.0
		_carry_wall = 0.0
	_support_sent = support_sent


## Nothing of this gun moves any more: it is taken off the library, unless something here still has to be done.
func _awake_rest() -> void:
	_pull_awake()
	if _awake_by != null and _lies_idle():
		_awake_by._drop_awake(self, _awake_slot)
		var _idled := _go_idle()


## Tells the library of this gun's loose magazine and whether a round is on its way, as it is handed over or a reload starts
## or ends; the library moves both and puts the round away itself.
# native-twin: GSSimWorldAwake.set_parts
func _tell_parts() -> void:
	if _mag != null and _seq_slot < 0:
		_awake_by.awake.call(&"set_magazine", _awake_slot, _mag, _mag_local)  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); once per reload
	_awake_by.awake.call(&"set_parts", _awake_slot, _round_moves())  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); as a reload starts or ends


## A two-handed gun whose holder's arm could not be measured yet is asked again now and then.
# native-twin: GSSimWorldAwake.set_arm
func _tell_arm(native: Object, slot: int) -> void:
	var person := _person()
	if person != null and _arm_reach(person) > 0.0:
		native.call(&"set_arm", slot, _arm_skeleton, _arm_bones[0], _arm_rest)  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); twice a second at most, until it is measured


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
func _sprint_world() -> Array[Vector3]:
	var own_offset := _art.sprint_world_offset.is_finite()
	var own_turn := _art.sprint_world_rotation.is_finite()
	var base: Array = AwWeaponArtTable.sprint_world(_art.pose) if not (own_offset and own_turn) else _NO_SPRINT  # perf-lint: allow untyped_array AwWeaponArtTable.sprint_world's row
	_sprint_world_out[0] = _art.sprint_world_offset if own_offset else base[0]
	_sprint_world_out[1] = _art.sprint_world_rotation if own_turn else base[1]
	return _sprint_world_out


## [method _sprint_world]'s answer, refilled each call: [offset, degrees]. Read it before the next call.
var _sprint_world_out: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]


## Action keys as the kernels take them: seven floats a key (time, position, degrees).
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
