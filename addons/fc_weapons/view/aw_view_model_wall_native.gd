@tool
extends "aw_view_model_wall.gd"

## The wall push, worked by gs-sim's GSSimViewPush: this layer says how the gun is held and keeps the spring's state in
## [AwWallSlam]. A subclass may override [method _advance_wall]. Without the library the gun is not pushed off walls.

var _push_pose := PackedFloat64Array([0.0, 2.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0])


## Whether this view model's wall push is worked by gs-sim.
func wall_native() -> bool:
	return _pusher != null


# hot-script: hook a game's view model may have its own wall push; the push itself is one native call
func _advance_wall(delta: float) -> void:
	if _pusher == null or _animated == null:
		return
	var looks := feel_rules.wall_retract > 0.0 and _weapon != null and is_inside_tree() and not (_aim_fraction > 0.0 and scope_body_active())
	_push_pose[0] = 1.0 if looks else 0.0
	_push_pose[1] = ads_rules.view_scale_for(_art.id) if ads_rules != null and _art != null else 2.0
	_push_pose[2] = feel_rules.wall_retract
	_push_pose[3] = feel_rules.wall_tilt
	_push_pose[4] = aim_fraction()
	_push_pose[5] = lens_move_share()
	_push_pose[6] = _speed
	_push_pose[7] = _strafe_now
	_push_pose[8] = delta
	var rest := _animated.global_position
	var muzzle := muzzle_transform().origin if looks else Vector3.ZERO
	# perf-lint: allow dynamic_call one native call does the whole step
	_wall.unpack(_pusher.call(&"advance", self, _wall.packed(), _wall_numbers(), _push_pose, muzzle, _wall_exclude(), AwWallSlam.bound_first))
	if _wall.amount > 0.0:
		_keep_off_near_plane(rest)
