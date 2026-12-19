extends RefCounted

## The knife swing's shape (FC knife judges D5 "hold flip", 2026-12-05, and the 60 fps burst judge, 2026-12-18:
## a 40 degree wrist tilt as slow as its recovery, a one-frame pop, the hand under the bottom edge); split out of
## aw_selftest.gd for file size. Reports through the suite's `_check`, inside the section that calls it.

const _Keys := preload("res://addons/fc_weapons/view/aw_weapon_pose_keys.gd")
const STEP := 1.0 / 60.0
## Fatal Contact's game camera: 100 degrees across a 4:3 screen, 83.6 tall (aw_selftest_lens.gd).
const GAME_FOV := 83.6
## Fatal Contact's shipped hands depth (cl_fp_hold_depth 0, FcViewArms.hold_depth_comp): the gun drawn near at its
## viewmodel_fov size. The swing's motion is judged at it as well as at the authored depth (1), because the real match draws it.
const FC_HOLD_DEPTH := 0.0

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	_frames()
	_keys()
	for comp: float in [1.0, FC_HOLD_DEPTH]:
		_on_screen(comp)


## Played at 60 frames a second: the per-frame turn, its snap against the recovery, no pop.
func _frames() -> void:
	var pose := AwWeaponPose.make()
	for _i in 30:
		pose.advance(STEP, Vector2.ZERO, 0.0, true)
	var rest := pose.offset()
	var rest_q := rest.basis.get_rotation_quaternion()
	pose.swing()

	var frames := int(ceilf(pose.tunables.swing_seconds / STEP)) + 6
	var steps: Array[float] = []
	var peak_turn := 0.0
	var peak_frame := 0
	var far := 0.0
	var last_q := rest_q
	for i in frames:
		pose.advance(STEP, Vector2.ZERO, 0.0, true)
		var now := pose.offset()
		var q := now.basis.get_rotation_quaternion()
		steps.append(rad_to_deg(last_q.angle_to(q)))
		var turn := rad_to_deg(rest_q.angle_to(q))
		if turn > peak_turn:
			peak_turn = turn
			peak_frame = i
		far = maxf(far, now.origin.distance_to(rest.origin))
		last_q = q

	var worst := 0.0
	var worst_frame := 0
	var pop := -1
	for i in steps.size():
		if steps[i] > worst:
			worst = steps[i]
			worst_frame = i
		var before := steps[i - 1] if i > 0 else 0.0
		var after := steps[i + 1] if i + 1 < steps.size() else 0.0
		if steps[i] >= 10.0 and before < steps[i] / 3.0 and after < steps[i] / 3.0:
			pop = i
	# The strike is the run of frames turning at least half the fastest; the recovery is everything from two frames after the contact.
	var strike := 0
	for s in steps:
		if s >= worst * 0.5:
			strike += 1
	var recovery := 0.0
	for i in range(peak_frame + 2, steps.size()):
		recovery = maxf(recovery, steps[i])

	suite._check("the knife swing never turns more than 25 degrees in one 60 fps frame (%.1f at frame %d)" % [worst, worst_frame], worst < 25.0)
	suite._check("the knife swing has no one-frame pop: no 10+ degree frame between two under a third of it (frame %d)" % pop, pop < 0)
	suite._check("the knife swing turns the blade at most 100 degrees off its hold, no flip (%.1f)" % peak_turn, peak_turn < 100.0)
	# Fast against the recovery, but spread: the 2026-12-18 burst judge read a four-frame strike at 22 degrees a frame as a one-frame
	# snap with no in-between, so the strike is held to about 16 a frame on the screen (below) and spread over up to nine frames.
	suite._check("the knife strike is faster than its recovery: its fastest frame at least 1.7x the recovery's (%.1f vs %.1f deg/frame)" % [worst, recovery],
		worst >= 1.7 * recovery and worst > 12.0)
	suite._check("the knife strike lasts 3 to 9 frames at 60 fps, not the whole swing (%d)" % strike, strike >= 3 and strike <= 9)
	suite._check("the knife swing moves the hand at least 0.25 m (%.3f)" % far, far > 0.25)


## The keys' beats: wind-up against the cut, a cut forward, left and down with the blade rolled over, back in the hold.
func _keys() -> void:
	var cocked_p: Vector3 = _Keys.sample_field(_Keys.SWING_KEYS, 0.22, 1)
	var cocked_r: Vector3 = _Keys.sample_field(_Keys.SWING_KEYS, 0.22, 2)
	suite._check("the knife swing winds up first: up, right and back, the blade cocked clockwise (%s %s)" % [cocked_p, cocked_r],
		cocked_p.x > 0.02 and cocked_p.y > 0.02 and cocked_p.z > 0.02 and cocked_r.z < -10.0 and cocked_r.x > 8.0)
	var cut_p: Vector3 = _Keys.sample_field(_Keys.SWING_KEYS, 0.5, 1)
	var cut_r: Vector3 = _Keys.sample_field(_Keys.SWING_KEYS, 0.5, 2)
	# Across at the hold's height, not down: cut low, the 2026-12-18 burst judge saw the arc stay in the bottom right.
	suite._check("the knife cuts forward and left across at the hold's height, the blade rolled over (%s %s)" % [cut_p, cut_r],
		cut_p.x < -0.25 and absf(cut_p.y) < 0.06 and cut_p.z < -0.15 and cut_r.z > 35.0 and cut_r.x < -10.0)
	var end: Vector3 = _Keys.sample_field(_Keys.SWING_KEYS, 1.0, 2)
	suite._check("the knife swing ends back in its hold", end.length() < 0.01)


## The knife as drawn under the game's camera at 16:9: every frame of the swing keeps the fist and the blade on the screen,
## the blade sweeps across it and the grip crosses it.
func _on_screen(depth_comp: float) -> void:
	var lens := "at hands depth %.0f: " % depth_comp
	var was := AwWeaponPose.breathing
	AwWeaponPose.breathing = false
	var cam := Camera3D.new()
	cam.fov = GAME_FOV
	suite.add_child(cam)
	var view := AwViewModel.new()
	view.show_arms = false
	view.hands_depth_comp = depth_comp
	cam.add_child(view)
	view.set_hands_fov_at_4_3(AwViewModel.SETTING_AUTHORED)
	var art := AwWeaponVisual.make(&"knife")
	AwArtDress.apply(art, AwWeaponArt.row_of(&"knife"))
	view.equip(art)
	var seen := [Vector3.INF]
	view.hands_reached.connect(func(_a: Node3D, g: Vector3, _f: Vector3, _p: StringName) -> void: seen[0] = g)
	for _i in 40:
		view.advance(STEP)
	# The hold, before the swing: a knife stood upright beside the crosshair, tip above the aim and a fifth of the
	# screen tall, read as a torch (FC knife burst judge 2026-12-18 run 8; it measured 0.50 and 0.22 here).
	var held := _shot(cam, view, seen[0])
	# The hold's place and size are written at the authored depth; Fatal Contact's depth 0 draws every gun about twice as
	# large (the knife 0.45 of the screen tall, its grip at 0.90 down), a placement of the game's, so only the motion is
	# judged there.
	var placed := depth_comp == 1.0
	if placed:
		suite._check(lens + "the knife's tip rests below the aim, at least 0.52 of the screen down from the top (%.3f)" % (held[3] as Vector2).y,
			(held[3] as Vector2).y >= 0.52)
		suite._check(lens + "the knife in its hold is at most 0.19 of the screen tall (%.3f)" % (held[1] as Rect2).size.y,
			(held[1] as Rect2).size.y <= 0.19)
	view.on_swing()
	var off := -1
	var off_at := ""
	var frames := int(ceilf(view._pose.tunables.swing_seconds / STEP)) + 2
	var angs: Array[float] = []
	var grips: Array[Vector2] = []
	for i in frames + 1:
		var shot := _shot(cam, view, seen[0])
		var grip: Vector2 = shot[0]
		var box: Rect2 = shot[1]
		var ang: float = shot[2]
		angs.append(ang)
		grips.append(grip)
		var inside := grip.x > 0.05 and grip.x < 0.95 and grip.y > 0.05 and grip.y < 0.85 \
			and box.position.x > 0.0 and box.position.y > 0.0 and box.end.x < 1.0 and box.end.y < 1.0
		if not inside and off < 0:
			off = i
			off_at = "grip %s blade %s" % [grip, box]
		view.advance(STEP)
	cam.queue_free()
	AwWeaponPose.breathing = was
	_judge_swing(lens, placed, angs, grips, off, off_at)


## The swing's frames judged as the 60 fps judge sees them: the blade's angle and the grip's place on the screen.
func _judge_swing(lens: String, placed: bool, angs: Array[float], grips: Array[Vector2], off: int, off_at: String) -> void:
	var x_lo := 9.0
	var x_hi := -9.0
	var a_lo := 999.0
	var a_hi := -999.0
	for i in angs.size():
		x_lo = minf(x_lo, grips[i].x)
		x_hi = maxf(x_hi, grips[i].x)
		a_lo = minf(a_lo, angs[i])
		a_hi = maxf(a_hi, angs[i])
	# As the judge sees it: the blade's angle on the screen per 60 fps frame (a 3D turn near the view axis can still snap
	# 50 degrees on the screen), and no frozen hold of the cut's end pose before the recovery.
	var trace := PackedStringArray()
	var snap := 0.0
	var snap_at := 0
	for i in range(1, angs.size()):
		var d := absf(angs[i] - angs[i - 1])
		trace.append("%d:%.0f/%.2f,%.2f" % [i, angs[i], grips[i].x, grips[i].y])
		if d > snap:
			snap = d
			snap_at = i
	print("knife swing on screen (frame:angle/grip): ", " ".join(trace))
	var still := 0
	var longest := 0
	for i in range(snap_at + 1, angs.size() - 2):
		var moved := absf(angs[i] - angs[i - 1]) < 2.0 and grips[i].distance_to(grips[i - 1]) < 0.006
		still = still + 1 if moved else 0
		longest = maxi(longest, still)
	suite._check(lens + "the knife's blade never turns more than 20 degrees on the screen in one 60 fps frame (%.1f at frame %d)" % [snap, snap_at],
		snap <= 20.0)
	suite._check(lens + "the knife never freezes in the cut's end pose: at most 2 still frames in a row after the strike (%d)" % longest,
		longest <= 2)
	if placed:
		suite._check(lens + "the knife's fist and blade stay on a 16:9 screen in every frame of the swing (first off: %d %s)" % [off, off_at], off < 0)
	# Follow-through: the grip's leftmost frame and the blade's furthest-left turn at least 3 frames apart, so one of them is
	# still carrying through while the other turns back. Both turned on the same frame (14) and the 60 fps judge read the
	# cut's end as a 216-300 ms hold, then a snap at 316 ms, in all 8 real-match configs (2026-12-18).
	var x_at := 0
	var a_at := 0
	for i in angs.size():
		if grips[i].x < grips[x_at].x:
			x_at = i
		if angs[i] < angs[a_at]:
			a_at = i
	suite._check(lens + "the knife's grip and blade turn back from the cut at least 3 frames apart (grip at %d, blade at %d)" % [x_at, a_at],
		absi(x_at - a_at) >= 3)
	suite._check(lens + "the knife's grip crosses at least 0.15 of the screen's width in the swing (%.3f)" % (x_hi - x_lo), x_hi - x_lo >= 0.15)
	suite._check(lens + "the knife's grip reaches the screen's middle in the cut, left of 0.45 (%.3f)" % x_lo, x_lo <= 0.45)
	suite._check(lens + "the knife's blade sweeps at least 70 degrees on the screen, cocked right then over to the left (%.0f to %.0f)" % [a_lo, a_hi],
		a_hi - a_lo >= 70.0 and a_hi > 0.0 and a_lo < -60.0)


## [grip on screen, the knife's box on screen, the blade's angle on screen (0 up, positive leaning right), its tip on
## screen] at 16:9.
func _shot(cam: Camera3D, view: AwViewModel, grip_local: Vector3) -> Array:
	var g: Vector3 = (view._animated as Node3D).global_transform * grip_local
	var lo := Vector2(9, 9)
	var hi := Vector2(-9, -9)
	var tip := g
	for m in view.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if not mi.is_visible_in_tree() or mi.mesh == null:
			continue
		var bb := mi.mesh.get_aabb()
		for k in 8:
			var w := mi.global_transform * bb.get_endpoint(k)
			var s := _scr(cam, w)
			lo = lo.min(s)
			hi = hi.max(s)
			if w.distance_to(g) > tip.distance_to(g):
				tip = w
	var gs := _scr(cam, g)
	var d := _scr(cam, tip) - gs
	return [gs, Rect2(lo, hi - lo), rad_to_deg(atan2(d.x * 16.0 / 9.0, -d.y)), _scr(cam, tip)]


func _scr(cam: Camera3D, p: Vector3) -> Vector2:
	var l := cam.global_transform.affine_inverse() * p
	var t := tan(deg_to_rad(cam.fov) * 0.5)
	var depth := maxf(-l.z, 0.001)
	return Vector2(0.5 + 0.5 * l.x / depth / (t * 16.0 / 9.0), 0.5 - 0.5 * l.y / depth / t)
