extends RefCounted

## The view model's hand placement, which is gs-sim's: every gun held under a camera, aiming, cycling, reloading and half
## stowed, must get both hands at finite points near the gun; a view model with its own support hand must keep it.

const Stow := preload("res://addons/fc_weapons/view/aw_view_stow.gd")
const SECTION := "the native hands reach every gun"
const FRAMES := 40
const SEED := 20261224
## Farther from the view model than this, metres, a hand has left the picture.
const REACH := 20.0


## A game's own view model: the support hand stays put.
class OwnSupport extends AwViewModel:
	const AT := Vector3(0.0, -0.1, -0.5)

	func _support_hand() -> Vector3:
		return AT


var suite: Node
var _told: Array[Vector3] = []


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	if not ClassDB.class_exists(Stow.NATIVE_CLASS):
		return
	suite._begin(SECTION)
	var camera := Camera3D.new()
	suite.add_child(camera)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var rows := AwWeaponArt.weapon_rows("")
	var lost: Array[String] = []
	var placed := 0
	for role: StringName in rows:
		if rows[role]["motion"] != "gun":
			continue
		var view := _held(AwViewModel.new(), camera, role, rows[role])
		for i in FRAMES:
			_pose_frame(view, rng, i)
			_told.clear()
			view._place_hands()
			placed += 1
			if _told.size() != 2 or not _near(_told[0]) or not _near(_told[1]):
				lost.append("%s frame %d %s" % [role, i, _told])
				break
		view.free()
	suite._check("both hands are placed in %d frames %s" % [placed, lost], placed > 0 and lost.is_empty())
	var own := _held(OwnSupport.new(), camera, &"rifle", rows[&"rifle"])
	own._place_hands()
	suite._check("a view model with its own support hand keeps it", own._hand_points[9] == OwnSupport.AT)
	own._cycle_wait = 0.05
	own._cycle_len = 0.5
	own._cycle_t = 0.2
	own._hand_points[9] = Vector3.ZERO
	own._place_hands()
	suite._check("through a cycle too", own._hand_points[9] == OwnSupport.AT)
	own.free()
	var below := Transform3D(Basis.from_euler(Vector3(0.2, -0.1, 0.3)), Vector3(0.1, -0.2, -0.4))
	var stowed := Stow.animated(Transform3D.IDENTITY, below, 1.0) * below
	suite._check("a gun wholly stowed is at the one stowed pose", stowed.is_equal_approx(Stow.pose()))
	camera.free()
	suite._end()


func _near(at: Vector3) -> bool:
	return at.is_finite() and at.length() < REACH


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
			# A shot sets these before a cycle runs: at zero the cycle has no length.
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
