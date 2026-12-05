extends RefCounted

## The suite's forearm section: the rigged arm drawn on the knife, as the first-person camera sees it. Judges read
## the knife's forearm as one and a half to two times too long: the posed forearm was 3 hands long (wrist to middle
## knuckle; a person's is about 2.5) and the hand was drawn at 60 percent of a rifle's, the knife's handle being thin. Built on a
## stand-in skeleton with the arm file's bone positions (the file itself is the game's), posed by the view's own
## reach. Reports through the suite's `_begin`, `_check` and `_end`.

const STEP := 0.02
## The first-person camera's vertical field of view (degrees) and the frame's aspect.
const FOV := 74.0
const ASPECT := 16.0 / 9.0
## A person's forearm (elbow to wrist, about 26 cm) against the back of the hand (wrist to the middle knuckle, about
## 10.5 cm), and the most the drawn arm may be. The knuckle, not the fingertip: a fist curls the tip back to the palm.
const HUMAN_FORE_HAND := 2.5
const MAX_FORE_HAND := 2.7
const MIN_FORE_HAND := 2.0

## The arm file's bones: name, parent, rest position (metres, the file's space).
const BONES := [
	["upper_arm", "", Vector3(0.0, 0.0, 0.0)],
	["forearm", "upper_arm", Vector3(0.1833, -0.2099, 0.0027)],
	["hand", "forearm", Vector3(0.3291, -0.3477, -0.2029)],
	["palm_index", "hand", Vector3(0.3347, -0.3614, -0.2401)],
	["palm_middle", "hand", Vector3(0.3444, -0.3696, -0.2334)],
	["palm_pinky", "hand", Vector3(0.3556, -0.3891, -0.2191)],
	["f_index_1", "palm_index", Vector3(0.3575, -0.3957, -0.3176)],
	["f_index_2", "f_index_1", Vector3(0.3621, -0.4130, -0.3444)],
	["f_index_3", "f_index_2", Vector3(0.3624, -0.4320, -0.3660)],
	["f_middle_1", "palm_middle", Vector3(0.3719, -0.4141, -0.2966)],
	["f_middle_2", "f_middle_1", Vector3(0.3851, -0.4414, -0.3236)],
	["f_middle_3", "f_middle_2", Vector3(0.3895, -0.4649, -0.3446)],
	["f_ring_1", "hand", Vector3(0.3831, -0.4219, -0.2750)],
	["f_ring_2", "f_ring_1", Vector3(0.3978, -0.4484, -0.2943)],
	["f_ring_3", "f_ring_2", Vector3(0.4039, -0.4728, -0.3110)],
	["f_pinky_1", "palm_pinky", Vector3(0.3894, -0.4297, -0.2513)],
	["f_pinky_2", "f_pinky_1", Vector3(0.3972, -0.4529, -0.2637)],
	["f_pinky_3", "f_pinky_2", Vector3(0.4001, -0.4691, -0.2714)],
	["thumb_1", "hand", Vector3(0.3312, -0.3545, -0.2571)],
	["thumb_2", "thumb_1", Vector3(0.3064, -0.3670, -0.2831)],
	["thumb_3", "thumb_2", Vector3(0.2923, -0.3856, -0.3225)],
]

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("the knife's forearm as the eye sees it")
	var camera := Camera3D.new()
	camera.fov = FOV
	suite.add_child(camera)
	var view := AwViewModel.new()
	camera.add_child(view)
	var art := AwWeaponVisual.make(&"knife")
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("")[&"knife"])
	view.equip(art)
	for _i in 5:
		await suite.get_tree().physics_frame
		view.advance(STEP)
	var arms := view._arms as AwViewArms
	var rig := _stand_in()
	var built := arms != null and rig.is_ready()
	if built:
		# The view's reach poses whatever arm it holds: give it the stand-in, as its rigged style would.
		if arms._right != null:
			arms._right.visible = false
		arms.add_child(rig)
		arms._right = rig
		arms._style_built = &"rigged"
		for _i in 30:
			await suite.get_tree().physics_frame
			view.advance(STEP)
	suite._check("the stand-in arm is built and reached by the knife's view", built)
	if not built:
		rig.free()
		camera.queue_free()
		suite._end()
		return

	var eye := camera.global_transform.affine_inverse() * rig.global_transform
	var sk := rig.skeleton
	var at := func(bone: String) -> Vector3:
		return eye * (sk.get_bone_global_pose(sk.find_bone(bone)).origin)
	var elbow: Vector3 = at.call("forearm")
	var wrist: Vector3 = at.call("hand")
	var knuckle: Vector3 = at.call("f_middle_1")
	var fist: Vector3 = at.call("f_middle_3")
	var fore_len := elbow.distance_to(wrist)
	var hand_len := wrist.distance_to(knuckle)
	var fore_px := _visible_px(wrist, elbow)
	var hand_px := _visible_px(wrist, knuckle)
	suite._check("the posed forearm is a person's against the hand (%.2f, a person's %.2f, %.1f to %.1f)" % [
		fore_len / hand_len, HUMAN_FORE_HAND, MIN_FORE_HAND, MAX_FORE_HAND], fore_len / hand_len <= MAX_FORE_HAND and fore_len / hand_len >= MIN_FORE_HAND)
	# On the screen too: no more forearm shows, against the hand, than a whole one of a person's (it was 3.2 hands).
	suite._check("the frame shows at most a person's forearm (%.2f hands: %.0f px against a %.0f px hand)" % [
		fore_px / maxf(hand_px, 1.0), fore_px, hand_px], hand_px > 0.0 and fore_px / hand_px <= HUMAN_FORE_HAND)
	suite._check("the knife hand is in the frame (%s)" % wrist, _on_screen(wrist) and _on_screen(fist))
	camera.queue_free()
	suite._end()


## An arm on a skeleton with the file's bones (each rest a plain offset from its parent), set up as the view sets up its own.
static func _stand_in() -> AwRiggedArm:
	var model := Node3D.new()
	var sk := Skeleton3D.new()
	model.add_child(sk)
	var origin := {}
	for row: Array in BONES:
		var i := sk.add_bone(row[0])
		origin[row[0]] = row[2]
		if row[1] != "":
			sk.set_bone_parent(i, sk.find_bone(row[1]))
		var from: Vector3 = origin[row[1]] if row[1] != "" else Vector3.ZERO
		sk.set_bone_rest(i, Transform3D(Basis.IDENTITY, (row[2] as Vector3) - from))
	sk.reset_bone_poses()
	var rig := AwRiggedArm.new()
	rig.name = "arm-right"
	if not rig.setup(model, Color.BLACK, Color.DIM_GRAY, 1):
		model.free()
	return rig


## How many pixels of a 1080-line frame the segment [param from] (in view) to [param to] covers before it leaves the frame.
static func _visible_px(from: Vector3, to: Vector3) -> float:
	var n := 200
	var last := _px(from)
	var total := 0.0
	for i in range(1, n + 1):
		var p := from.lerp(to, float(i) / n)
		if not _on_screen(p):
			break
		var q := _px(p)
		total += q.distance_to(last)
		last = q
	return total


static func _px(p: Vector3) -> Vector2:
	var t := tan(deg_to_rad(FOV) * 0.5)
	return Vector2(p.x, p.y) / (-p.z * t) * 540.0


static func _on_screen(p: Vector3) -> bool:
	if p.z > -0.05:
		return false
	var q := _px(p) / 540.0
	return absf(q.x) <= ASPECT and absf(q.y) <= 1.0
