extends RefCounted

## The view model's hand placement in gs-sim against the script: every gun held under a camera, aiming, cycling, reloading
## and half stowed, must put both hands, their axes, the hands frame and the arms in the same place; a view model that
## overrides a hook must run its own.

const Stow := preload("res://addons/fc_weapons/view/aw_view_stow.gd")
const SECTION := "the native hands follow the script"
const FRAMES := 40
const SEED := 20261224
## 32-bit rounding through a chain of a dozen transforms and an iterated lift, metres.
const TOLERANCE := 0.00002


## A game's own view model: the support hand stays put.
class OwnSupport extends AwViewModel:
	func _support_hand() -> Vector3:
		return Vector3(0.0, -0.1, -0.5)


var suite: Node
var _told: Array[Vector3] = []


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	if not ClassDB.class_exists(Stow.NATIVE_CLASS):
		return
	suite._begin(SECTION)
	var was := Stow.native_enabled
	var camera := Camera3D.new()
	suite.add_child(camera)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var rows := AwWeaponArt.weapon_rows("")
	var apart: Array[String] = []
	var scripted: Array[String] = []
	var worst := 0.0
	var compared := 0
	for role: StringName in rows:
		if rows[role]["motion"] != "gun":
			continue
		var view := _held(AwViewModel.new(), camera, role, rows[role])
		if not view.hands_native():
			scripted.append(String(role))
		var off := 0.0
		for i in FRAMES:
			_pose_frame(view, rng, i)
			off = maxf(off, _difference(view))
			compared += 1
		worst = maxf(worst, off)
		if off > TOLERANCE:
			apart.append("%s %.6f" % [role, off])
		view.free()
	suite._check("every gun's hands are asked natively %s" % [scripted], compared > 0 and scripted.is_empty())
	suite._check("%d frames agree (%.9f) %s" % [compared, worst, apart], apart.is_empty())
	_stow_agrees(rng)

	Stow.native_enabled = true
	var own := _held(OwnSupport.new(), camera, &"rifle", rows[&"rifle"])
	suite._check("a view model with its own support hand keeps it", not own.hands_native())
	own.free()
	Stow.native_enabled = false
	var off_view := _held(AwViewModel.new(), camera, &"rifle", rows[&"rifle"])
	suite._check("switched off, the script places them", not off_view.hands_native())
	off_view.free()
	Stow.native_enabled = was
	camera.free()
	suite._end()


func _held(view: AwViewModel, camera: Camera3D, role: StringName, row: Dictionary) -> AwViewModel:
	camera.add_child(view)
	var art := AwWeaponVisual.make(role)
	AwArtDress.apply(art, row)
	view.equip(art)
	view.hands_reached.connect(func(_anchor: Node3D, grip: Vector3, fore: Vector3, _pose: StringName) -> void: _told = [grip, fore])
	view.advance(1.0 / 60.0)
	return view


## Puts the view model in one of a match's states by its own fields: idle, aiming, cycling, reloading, reloading by phases.
func _pose_frame(view: AwViewModel, rng: RandomNumberGenerator, i: int) -> void:
	view.hands_scale = [1.0, 0.8][i % 2]
	view.hands_min_distance = [0.0, 0.3, 0.6][i % 3]
	view.hands_min_depth = [0.0, 0.25][(i / 2) % 2]
	view._aim_fraction = [0.0, 1.0, rng.randf()][i % 3]
	view._stow_w = [0.0, 0.0, 0.0, rng.randf()][i % 4]
	view._cycle_t = -1.0
	view._cycle_lift = 0.0
	view._cycle_shift = Vector3.ZERO
	view._reload_fraction = 0.0
	match i % 5:
		1, 2:
			# A shot sets these before a cycle runs: at zero both sides divide by nothing.
			view._cycle_wait = rng.randf_range(0.0, 0.1)
			view._cycle_len = rng.randf_range(0.05, 0.8)
			view._cycle_t = rng.randf() * (view._cycle_wait + view._cycle_len)
			view._cycle_lift = rng.randf()
			view._cycle_shift = Vector3(0.0, 0.0, rng.randf() * 0.08)
		3:
			view._seq = null
			view._reload_fraction = rng.randf()
		4:
			view.on_reload_begin([0, 5][i % 2], 30)
			view._reload_fraction = rng.randf()
	view._aim_node.transform = Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3), 0.1)),
			Vector3(rng.randf_range(-0.1, 0.1), -0.05, rng.randf_range(-0.1, 0.1)))
	view._keep_eased = [0.0, 0.7][i % 2]


## The largest difference of anything the pass sets, from one state placed both ways; infinite when only one side has a value.
func _difference(view: AwViewModel) -> float:
	var kept := [view._keep_eased, view._cycle_grip]
	Stow.native_enabled = false
	view._place_hands()
	var by_script := _all(view)
	view._keep_eased = kept[0]
	view._cycle_grip = kept[1]
	Stow.native_enabled = true
	view._place_hands()
	var by_native := _all(view)
	var worst := 0.0
	for i in by_script.size():
		var a: Vector3 = by_script[i]
		var b: Vector3 = by_native[i]
		if a.is_finite() != b.is_finite() or is_nan(a.x + a.y + a.z) or is_nan(b.x + b.y + b.z):
			return INF
		if a.is_finite():
			worst = maxf(worst, a.distance_to(b))
	return worst


func _all(view: AwViewModel) -> Array[Vector3]:
	var out: Array[Vector3] = _told.duplicate()
	out.append_array([view._bolt_fwd, view._bolt_up, Vector3(view._cycle_grip, view._bolt_w, view._keep_eased)])
	var nodes: Array[Transform3D] = [view._hands_frame.transform]
	if view._arms != null:
		nodes.append(view._arms.transform)
		out.append_array([view._arms._reach_grip, view._arms._reach_muzzle])
	for at in nodes:
		out.append_array([at.origin, at.basis.x, at.basis.y, at.basis.z])
	return out


func _stow_agrees(rng: RandomNumberGenerator) -> void:
	var worst := 0.0
	for i in 200:
		var turn := Basis.from_euler(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)))
		var now := Transform3D(turn, Vector3(rng.randf(), rng.randf(), -rng.randf()))
		var below := Transform3D(turn.inverse() * Basis.from_scale(Vector3.ONE * rng.randf_range(0.4, 1.4)), Vector3(0.1, -0.2, rng.randf()))
		var w := rng.randf()
		Stow.native_enabled = false
		var a := Stow.animated(now, below, w)
		Stow.native_enabled = true
		var b := Stow.animated(now, below, w)
		worst = maxf(worst, a.origin.distance_to(b.origin))
		for axis in 3:
			worst = maxf(worst, a.basis[axis].distance_to(b.basis[axis]))
	suite._check("the stow agrees (%.9f)" % worst, worst <= TOLERANCE)
