extends RefCounted

## The weapon pose in gs-sim against the script: two poses given the same seeded frames and events, one of them held in
## script, must give the same transforms; and a pose that overrides a hook must run its own.

const SECTION := "the native weapon pose follows the script"
const FRAMES := 3000
## A 32-bit float's rounding on numbers of this size; the native side keeps the script's own precision.
const TOLERANCE := 0.000002


## A game's own pose: no kick at all.
class OwnKick extends AwWeaponPose:
	func _advance_kick(_step: float) -> void:
		_kick = 0.5


var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	if not ClassDB.class_exists(&"GSSimWeaponPose"):
		return
	suite._begin(SECTION)
	var was := AwWeaponPose.native_enabled
	var worst := _compare()
	AwWeaponPose.native_enabled = true
	suite._check("the native pose was the one asked", worst[4] == 1.0)
	suite._check("%d frames of the pose agree (%.9f m, %.9f of a turn)" % [FRAMES, worst[0], worst[1]],
			worst[0] <= TOLERANCE and worst[1] <= TOLERANCE)
	suite._check("the recoil's share and the scope's lens agree (%.9f, %.9f)" % [worst[2], worst[3]],
			worst[2] <= TOLERANCE * 4.0 and worst[3] <= TOLERANCE)

	var own := OwnKick.new()
	own.advance(0.016, Vector2.ZERO, 0.0, true)
	suite._check("a pose with its own kick keeps it", own._twin() == null and own._kick == 0.5)
	var broken := AwWeaponPose.make()
	broken.tunables.draw_keys = [[0.0, Vector3.ZERO], [1.0, Vector3.ZERO]]
	var refused := broken._twin() == null
	broken.tunables.draw_keys = AwWeaponPose.DRAW_KEYS
	suite._check("key rows the native side cannot read stay in script until they are replaced",
			refused and broken._twin() != null)
	AwWeaponPose.native_enabled = was
	suite._end()


## The worst difference in place, turn, recoil share and scope, and 1 when the native twin was there.
func _compare() -> Array[float]:
	var worst: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
	var poses: Array[AwWeaponPose] = [AwWeaponPose.make(1.3), AwWeaponPose.make(1.3)]
	AwWeaponPose.native_enabled = true
	worst[4] = float(poses[1]._twin() != null)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xF05E
	for frame in FRAMES:
		var event := rng.randi_range(0, 60)
		var a := rng.randf()
		var b := rng.randf_range(-1.0, 1.0)
		var look := Vector2(b * 9.0, rng.randf_range(-4.0, 4.0))
		# Standing: the walk bob is Rust only, so the script pose has none to compare.
		var speed := 0.0
		var step := rng.randf_range(0.001, 0.12)
		var floored := event % 7 != 0
		var shown: Array[Transform3D] = []
		var carried: Array[Transform3D] = []
		var lens := PackedVector2Array()
		for i in 2:
			AwWeaponPose.native_enabled = i == 1
			var pose := poses[i]
			_event(pose, event, a, b)
			pose.advance(step, look, speed, floored, event % 5 == 0, b * 6.0)
			shown.append(pose.offset())
			carried.append(pose.kick_carry())
			lens.append(pose.scope_offset())
		worst[0] = maxf(worst[0], shown[0].origin.distance_to(shown[1].origin))
		worst[2] = maxf(worst[2], carried[0].origin.distance_to(carried[1].origin))
		for axis in 3:
			worst[1] = maxf(worst[1], shown[0].basis[axis].distance_to(shown[1].basis[axis]))
			worst[2] = maxf(worst[2], carried[0].basis[axis].distance_to(carried[1].basis[axis]))
		worst[3] = maxf(worst[3], lens[0].distance_to(lens[1]))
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
