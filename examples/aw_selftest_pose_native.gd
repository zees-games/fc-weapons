extends RefCounted

## The weapon pose in gs-sim: seeded frames and events keep it finite and bounded, the recoil's share is the difference
## it says it is, a kicked gun comes back to rest, and a key table it cannot read is an empty one.

const SECTION := "the native weapon pose"
const FRAMES := 3000
## Far past any reach of a held gun, in metres: beyond it the springs have run away.
const REACH := 3.0
const TOLERANCE := 0.0001


var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	if not ClassDB.class_exists(&"GSSimWeaponPose"):
		return
	suite._begin(SECTION)
	var pose := AwWeaponPose.make(1.3)
	var worst := _run_frames(pose)
	suite._check("the native pose was the one asked", pose._native != null)
	suite._check("%d frames of the pose stay finite and in reach (%.3f m)" % [FRAMES, worst[0]], worst[0] <= REACH)
	suite._check("the recoil's share is the pose with it against the pose without (%.6f)" % worst[1],
			worst[1] <= TOLERANCE)
	var breathing := AwWeaponPose.breathing
	AwWeaponPose.breathing = false
	var kicked := AwWeaponPose.make()
	var rest := _settled(kicked)
	kicked.punch(Vector2(3.0, 0.5))
	kicked.advance(0.016, Vector2.ZERO, 0.0, true)
	var thrown := kicked.offset().origin.distance_to(rest.origin)
	var back := _settled(kicked).origin.distance_to(rest.origin)
	suite._check("a shot moves the gun and it comes back (%.4f, %.6f m)" % [thrown, back],
			thrown > 0.001 and back <= TOLERANCE)
	var broken := AwWeaponPose.make()
	broken.tunables.draw_keys = [[0.0, Vector3.ZERO], [1.0, Vector3.ZERO]]
	broken.set_deploy(0.3)
	var empty := AwWeaponPose.make()
	empty.tunables.draw_keys = []
	empty.set_deploy(0.3)
	suite._check("a key table the pose cannot read is an empty one",
			_settled(broken).is_equal_approx(_settled(empty)))
	AwWeaponPose.breathing = breathing
	suite._end()


## The pose after four still seconds.
func _settled(pose: AwWeaponPose) -> Transform3D:
	for frame in 240:
		pose.advance(1.0 / 60.0, Vector2.ZERO, 0.0, true)
	return pose.offset()


## The farthest the gun went and the worst error of the recoil's share; INF when a frame was not finite.
func _run_frames(pose: AwWeaponPose) -> Array[float]:
	var worst: Array[float] = [0.0, 0.0]
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xF05E
	for frame in FRAMES:
		var event := rng.randi_range(0, 60)
		var a := rng.randf()
		var b := rng.randf_range(-1.0, 1.0)
		var look := Vector2(b * 9.0, rng.randf_range(-4.0, 4.0))
		_event(pose, event, a, b)
		pose.advance(rng.randf_range(0.001, 0.12), look, a * 7.0, event % 7 != 0, event % 5 == 0, b * 6.0)
		var shown := pose.offset()
		if not shown.is_finite() or not pose.scope_offset().is_finite():
			return [INF, INF]
		worst[0] = maxf(worst[0], shown.origin.length())
		var carried := pose.offset(false).affine_inverse() * shown
		worst[1] = maxf(worst[1], carried.origin.distance_to(pose.kick_carry().origin))
	return worst


func _event(pose: AwWeaponPose, event: int, a: float, b: float) -> void:
	match event:
		1, 2, 3: pose.punch(Vector2(a * 4.0, b))
		4: pose.land(a * 9.0)
		5: pose.set_deploy(a)
		6: pose.set_deploy(1.0)
		7: pose.set_sprint(a)
		8: pose.set_aim(a)
		9: pose.set_reload(a)
		10: pose.set_reload(0.0)
		11: pose.set_charge(a)
		12: pose.set_charge(0.0)
		13: pose.set_strain(a)
		14: pose.set_windup(a)
		15: pose.set_windup(-1.0)
		16, 17: pose.inspect()
		18: pose.lens_share = 0.2 + a * 0.8
		19: pose.pivot = Vector3(b * 0.05, -a * 0.1, a * 0.3)
		20: pose.aim_shift = Vector3(b, a, -b) * 0.02
		21: pose.gun_strafe = {&"tilt": a * 2.0, &"response": 0.5 + a}
		22: pose.gun_strafe = {}
		23: pose.tunables.sprint_offset = Vector3(b, -a, a) * 0.05
		24: pose.tunables.kick_max = a * 6.0
		25: pose.tunables.reload_keys = AwWeaponPose.INSPECT_KEYS
		26: pose.tunables.sprint_pump = Vector3(a, b, a) * 0.02
		27: pose.set_sprint(0.0)
		28: pose.set_aim(0.0)
		29: pose.set_aim(1.0)
		30: pose.tunables.ready_offset.y = -a * 0.04
		31: pose.fire_interval = a * 0.2
		32: pose.rules.scope_shake = a
		33:
			pose._action_keys = pose.tunables.swing_keys
			pose._action = 0.0
