extends RefCounted

## The knife swing's shape (FC knife judge D5, "hold flip"); split out of aw_selftest.gd for file size.
## Reports through the suite's `_check`, inside the section that calls it.

const _Keys := preload("res://addons/fc_weapons/view/aw_weapon_pose_keys.gd")
const STEP := 1.0 / 60.0

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	var pose := AwWeaponPose.make()
	for _i in 30:
		pose.advance(STEP, Vector2.ZERO, 0.0, true)
	var rest := pose.offset()
	var rest_q := rest.basis.get_rotation_quaternion()
	pose.swing()

	# Played at 60 frames a second for the swing's own length and a little after.
	var frames := int(ceilf(pose.tunables.swing_seconds / STEP)) + 6
	var worst_step := 0.0
	var peak_turn := 0.0
	var far := 0.0
	var far_frame := 0
	var last_q := rest_q
	for i in frames:
		pose.advance(STEP, Vector2.ZERO, 0.0, true)
		var now := pose.offset()
		var q := now.basis.get_rotation_quaternion()
		worst_step = maxf(worst_step, rad_to_deg(last_q.angle_to(q)))
		peak_turn = maxf(peak_turn, rad_to_deg(rest_q.angle_to(q)))
		var d := now.origin.distance_to(rest.origin)
		if d > far:
			far = d
			far_frame = i
		last_q = q

	suite._check("the knife swing never jumps more than 16 degrees in one frame at 60 fps (%.1f)" % worst_step, worst_step < 16.0)
	suite._check("the knife swing turns the blade at most 60 degrees off its hold, no flip (%.1f)" % peak_turn, peak_turn < 60.0)
	suite._check("the knife swing reaches furthest past mid-swing, not at the button (frame %d of %d, %.3f m)" % [far_frame, frames - 6, far],
		far_frame >= (frames - 6) / 2 and far > 0.1)
	# The blade travels across the hold: cocked up and right of it, cut through to down and left of it.
	var cocked: Vector3 = _Keys.sample_field(_Keys.SWING_KEYS, 0.14, 1)
	var struck: Vector3 = _Keys.sample_field(_Keys.SWING_KEYS, 0.58, 1)
	suite._check("the knife cuts across its hold, from up-right to down-left (%s to %s)" % [cocked, struck],
		cocked.x > 0.01 and cocked.y > 0.01 and struck.x < -0.08 and struck.y < -0.05)

	# The first motion is the cock, up and away from the cut: pitch up, muzzle right, before the cut down and left.
	var early: Vector3 = _Keys.sample_field(_Keys.SWING_KEYS, 0.1, 2)
	var cut: Vector3 = _Keys.sample_field(_Keys.SWING_KEYS, 0.5, 2)
	suite._check("the knife swing winds up against the cut first (early %s, cut %s)" % [early, cut],
		early.x > 4.0 and early.y < -4.0 and cut.x < -20.0 and cut.y > 20.0)
	var end: Vector3 = _Keys.sample_field(_Keys.SWING_KEYS, 1.0, 2)
	suite._check("the knife swing ends back in its hold", end.length() < 0.01)
