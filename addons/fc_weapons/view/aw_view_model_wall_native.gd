@tool
extends "aw_view_model_wall.gd"

## The wall push, worked by gs-sim's GSSimGunSpring: this layer asks the probe, packs the spring's state and writes it back
## to [AwWallSlam]. A subclass may override [method _advance_wall]. Without the library the gun is not pushed off walls.

var _wall_settle := PackedFloat64Array()
var _wall_carry := PackedFloat64Array()


## Whether this view model's wall push is worked by gs-sim.
func wall_native() -> bool:
	return AwWallSlam.spring() != null and AwWallSlam.prober() != null


# native-twin: GSSimGunSpring.settle
func _advance_wall(delta: float) -> void:
	if not wall_native():
		return
	if _wall_settle.is_empty():
		_wall_settle.resize(10)
		_wall_carry.resize(7)
	var w := _wall_numbers()
	var hit := AwWallSlam.NO_HIT
	var eye := Transform3D.IDENTITY
	var to_muzzle := Vector3.ZERO
	var seen := false
	if feel_rules.wall_retract > 0.0 and _weapon != null and is_inside_tree() and not (_aim_fraction > 0.0 and scope_body_active()):
		var parent := get_parent() as Node3D
		eye = parent.global_transform if parent != null else global_transform
		to_muzzle = muzzle_transform().origin - eye.origin
		var dist := to_muzzle.length()
		if dist > 0.01:
			var scale_now: float = ads_rules.view_scale_for(_art.id) if ads_rules != null and _art != null else 2.0
			# perf-lint: allow dynamic_call the optional library has no script type
			hit = AwWallSlam.prober().probe(get_world_3d().direct_space_state, eye, AwWallSlam.reach_of(dist, scale_now, w["reach"]),
				wall_mask, wall_ignore_characters, _wall_exclude(), to_muzzle / dist, w, w["spread"] / maxf(scale_now, 0.1), AwWallSlam.bound_first)
			seen = true
	_pack_wall_settle(w, seen, delta)
	# perf-lint: allow dynamic_call the optional library has no script type
	_wall.unpack(AwWallSlam.spring().settle(_wall.packed(), hit, eye, to_muzzle, _wall_settle))
	if _wall.amount > 0.0:
		_carry_off_wall(w)


# hot-script: packs the numbers the native spring reads
func _pack_wall_settle(w: Dictionary, seen: bool, delta: float) -> void:
	_wall_settle[0] = 1.0 if seen else 0.0
	_wall_settle[1] = _speed
	_wall_settle[2] = _strafe_now
	_wall_settle[3] = w["impulse"]
	_wall_settle[4] = w["max"]
	_wall_settle[5] = w["lean"]
	_wall_settle[6] = w["stiffness"]
	_wall_settle[7] = w["damping"]
	_wall_settle[8] = w["lean_rate"]
	_wall_settle[9] = delta


# native-twin: GSSimGunSpring.carry
func _carry_off_wall(w: Dictionary) -> void:
	var rest := _animated.global_position
	_wall_carry[0] = feel_rules.wall_retract
	_wall_carry[1] = feel_rules.wall_tilt
	_wall_carry[2] = w["push"]
	_wall_carry[3] = w["nudge"]
	_wall_carry[4] = aim_fraction()
	_wall_carry[5] = w["impulse"]
	_wall_carry[6] = lens_move_share()
	var held := _animated.transform
	var grip := (held * _aim_node.transform * _holder.transform).origin if _aim_node != null and _holder != null else held.origin
	# perf-lint: allow dynamic_call the optional library has no script type
	_animated.transform = AwWallSlam.spring().carry(_wall.packed(), _wall_carry, held, grip)
	_keep_off_near_plane(rest)
