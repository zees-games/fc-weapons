extends RefCounted

## The suite's ready-hold section: a knife rests in a hold (point tipped forward and in, wrist rolled, a livelier
## idle) that is taken up smoothly after the draw and let go smoothly by a sprint, so the hand never snaps between a
## stick held straight up and its hold. Pure pose arithmetic, 60 frames a second. Reports through the suite's
## `_begin`, `_check` and `_end`.

const STEP := 1.0 / 60.0
## The most a held weapon may turn between two frames while the hold is taken up or let go (degrees): a snap is many degrees in one.
const MAX_TURN := 1.2

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("ready hold: a knife rests in its hold and blends into and out of it")
	var was := AwWeaponPose.breathing
	AwWeaponPose.breathing = true
	var knife := _pose(&"melee")
	var rifle := _pose(&"rifle")
	suite._check("a knife has a hold and a livelier idle than a gun's", knife.tunables.ready_rotation.length() > 5.0 and knife.tunables.ready_breath > 1.0)
	suite._check("a gun has none (left where its row puts it)", rifle.tunables.ready_rotation == Vector3.ZERO and rifle.tunables.ready_offset == Vector3.ZERO and is_equal_approx(rifle.tunables.ready_breath, 1.0))

	_run(knife, 90)
	var held := knife.offset().basis.get_euler()
	var tipped := rad_to_deg(absf(held.x))
	suite._check("the drawn knife rests in its hold, not straight (%.1f deg of pitch)" % tipped, tipped > 8.0)
	var base := _pose(&"melee")
	base.tunables.ready_rotation = Vector3.ZERO
	base.tunables.ready_offset = Vector3.ZERO
	_run(base, 90)
	suite._check("the hold is what the pose adds over the bare row", knife.offset().basis.get_euler().distance_to(base.offset().basis.get_euler()) > 0.1)

	# Taken up after a draw: the hold's own turn, the knife's pose against the bare row's, changes a degree or so a frame at most.
	var drawing := _pose(&"melee")
	var bare := _pose(&"melee")
	bare.tunables.ready_rotation = Vector3.ZERO
	bare.tunables.ready_offset = Vector3.ZERO
	var worst := 0.0
	var last := Quaternion.IDENTITY
	for i in 120:
		drawing.advance(STEP, Vector2.ZERO, 0.0, true)
		bare.advance(STEP, Vector2.ZERO, 0.0, true)
		var now := drawing.offset().basis.get_rotation_quaternion() * bare.offset().basis.get_rotation_quaternion().inverse()
		if i > 0:
			worst = maxf(worst, rad_to_deg(last.angle_to(now)))
		last = now
	suite._check("the hold is taken up after the draw without a snap (worst frame %.2f deg)" % worst, worst <= MAX_TURN and rad_to_deg(last.angle_to(Quaternion.IDENTITY)) > 8.0)

	# Let go and taken up by a sprint.
	var sprinting := _pose(&"melee")
	_run(sprinting, 60)
	sprinting.set_sprint(1.0)
	worst = _worst_turn(sprinting, 90)
	sprinting.set_sprint(0.0)
	worst = maxf(worst, _worst_turn(sprinting, 90))
	suite._check("a sprint lets the hold go and back without a snap (worst frame %.2f deg)" % worst, worst <= MAX_TURN * 1.5)

	# Idle: never dead still, never a NaN.
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	var finite := true
	for i in 600:
		knife.advance(STEP, Vector2.ZERO, 0.0, true)
		var e := knife.offset().basis.get_euler()
		finite = finite and e.is_finite()
		lo = lo.min(e)
		hi = hi.max(e)
	var moved := rad_to_deg((hi - lo).length())
	suite._check("a held knife breathes (moves %.2f deg over ten seconds)" % moved, finite and moved > 0.5)

	# A swing leaves from the hold and returns to it.
	AwWeaponPose.breathing = false
	var swung := _pose(&"melee")
	_run(swung, 60)
	var before := swung.offset().origin
	swung.swing()
	_run(swung, 60)
	suite._check("a swing ends back in the hold (%.4f m off)" % swung.offset().origin.distance_to(before), swung.offset().origin.distance_to(before) < 0.01)
	AwWeaponPose.breathing = was
	suite._end()


static func _pose(kind: StringName) -> AwWeaponPose:
	var pose := AwWeaponPose.make(1.0)
	AwReadyHold.apply(pose.tunables, kind)
	pose.set_deploy(1.0)
	return pose


static func _run(pose: AwWeaponPose, frames: int) -> void:
	for _i in frames:
		pose.advance(STEP, Vector2.ZERO, 0.0, true)


## The most the held weapon turns between two frames of [param frames] (degrees).
static func _worst_turn(pose: AwWeaponPose, frames: int) -> float:
	var worst := 0.0
	var last := pose.offset().basis.get_rotation_quaternion()
	for _i in frames:
		pose.advance(STEP, Vector2.ZERO, 0.0, true)
		var now := pose.offset().basis.get_rotation_quaternion()
		worst = maxf(worst, rad_to_deg(last.angle_to(now)))
		last = now
	return worst
