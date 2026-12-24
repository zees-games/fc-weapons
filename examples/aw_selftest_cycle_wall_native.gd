extends RefCounted

## The weapon cycle, the wall push and the fed round's hand in gs-sim against the script: each runs twice from one state,
## and must draw the same; a view model with its own version of a hook must run it.

const FeedKeys := preload("res://addons/fc_weapons/view/aw_feed_keys.gd")
const WallRoom := preload("aw_selftest_wall_bound.gd")
const SECTION := "the native cycle and wall push follow the script"
const SEED := 20261225
const STEP := 1.0 / 60.0
const WALL_FRAMES := 240


## A game's own view models: a bolt that never moves, and a gun no wall pushes.
class OwnBolt extends AwViewModel:
	func _set_bolt(_back: float, _lift: float = -1.0) -> void:
		_cycle_back = 0.5


class OwnWall extends AwViewModel:
	func _advance_wall(_delta: float) -> void:
		pass


var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	if not ClassDB.class_exists(&"GSSimWeaponCycle"):
		return
	suite._begin(SECTION)
	var room: Node3D = WallRoom.new(suite)._room()
	await suite.get_tree().physics_frame
	await suite.get_tree().physics_frame
	var camera := Camera3D.new()
	suite.add_child(camera)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var rows := AwWeaponArt.weapon_rows("")
	_cycles_agree(camera, rows)
	_walls_agree(camera, rows, rng)
	_feeds_agree(rng)
	var bolt := _held(OwnBolt.new(), camera, &"sniper", rows)
	bolt._set_bolt(1.0)
	suite._check("a view model with its own bolt keeps it", not bolt.cycle_native() and bolt._cycle_back == 0.5)
	bolt.free()
	var wall := _held(OwnWall.new(), camera, &"rifle", rows)
	suite._check("a view model with its own wall push keeps it", not wall.wall_native())
	wall.free()
	camera.free()
	room.free()
	suite._end()


func _held(view: AwViewModel, camera: Camera3D, role: StringName, rows: Dictionary) -> AwViewModel:
	camera.add_child(view)
	var art := AwWeaponVisual.make(role)
	AwArtDress.apply(art, rows[role])
	view.equip(art)
	view.advance(STEP)
	return view


func _cycles_agree(camera: Camera3D, rows: Dictionary) -> void:
	var apart: Array[String] = []
	var frames := 0
	var moved := 0
	for role: StringName in rows:
		if rows[role]["motion"] != "gun":
			continue
		var view := _held(AwViewModel.new(), camera, role, rows)
		view._start_cycle(0.9)
		while view._cycle_t >= 0.0:
			var at := view._cycle_t
			var heard := view._cycle_heard
			var aim := view._aim_node.transform
			AwViewModel.cycle_native_enabled = false
			var script := _cycle_frame(view)
			view._cycle_t = at
			view._cycle_heard = heard
			view._aim_node.transform = aim
			AwViewModel.cycle_native_enabled = true
			var native := _cycle_frame(view)
			view._aim_node.transform = aim
			frames += 1
			moved += 1 if view._cycle_back > 0.0 else 0
			if script != native and not apart.has(String(role)):
				apart.append(String(role))
		view.free()
	suite._check("%d cycle frames are the same, %d with the part back %s" % [frames, moved, apart], moved > 0 and apart.is_empty())


func _cycle_frame(view: AwViewModel) -> Array:
	view._advance_cycle(STEP)
	view._apply_cycle_cant()
	var part := view._weapon.find_child(String(view._art.bolt_node), true, false) as Node3D
	return [view._cycle_t, view._cycle_heard, view._cycle_back, view._cycle_lift, view._cycle_shift, view._cycle_cant,
		view._aim_node.transform, part.transform if part != null else Transform3D.IDENTITY]


func _walls_agree(camera: Camera3D, rows: Dictionary, rng: RandomNumberGenerator) -> void:
	var view := _held(AwViewModel.new(), camera, &"rifle", rows)
	suite._check("the wall push is asked natively", view.wall_native())
	var differ := 0
	var pushed := 0
	for i in WALL_FRAMES:
		if i % 20 == 0:
			camera.position = Vector3(rng.randf_range(-2.0, 2.2), rng.randf_range(0.6, 1.8), rng.randf_range(-2.2, 2.0))
			camera.rotation = Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-PI, PI), 0.0)
		view._speed = rng.randf_range(0.0, 7.0)
		view._strafe_now = rng.randf_range(-5.0, 5.0)
		view._aim_fraction = [0.0, 0.0, rng.randf()][i % 3]
		var state := view._wall.packed().duplicate()
		var pose := view._animated.transform
		AwWallSlam.native_spring = false
		var script := _wall_frame(view)
		view._wall.unpack(state)
		view._animated.transform = pose
		AwWallSlam.native_spring = true
		var native := _wall_frame(view)
		view._animated.transform = pose
		differ += 1 if script != native else 0
		pushed += 1 if view._wall.amount > 0.0 else 0
	suite._check("%d wall frames are the same, %d pushed, %d differ" % [WALL_FRAMES, pushed, differ], pushed > 0 and differ == 0)
	view.free()


func _wall_frame(view: AwViewModel) -> Array:
	view._advance_wall(STEP)
	return [view._wall.packed().duplicate(), view._animated.transform]


func _feeds_agree(rng: RandomNumberGenerator) -> void:
	var keys := [[0.0, Vector3(0.0, 0.02, -0.3), Vector3.ZERO], [0.2, Vector3(0.04, -0.2, -0.1), Vector3.ZERO],
		[0.55, Vector3(0.01, 0.05, -0.02), Vector3.ZERO], [0.7, Vector3(0.0, 0.03, 0.06), Vector3.ZERO], [1.0, Vector3(0.0, 0.02, -0.3), Vector3.ZERO]]
	var flat := FeedKeys.rows(keys)
	var differ := 0
	for i in 200:
		var t := rng.randf_range(-0.1, 1.1)
		differ += 1 if FeedKeys.hand(keys, flat, t) != AwWeaponPose.sample_field(keys, t, 1) else 0
	suite._check("the fed round's hand is the same (%d differ)" % differ, FeedKeys.twin() != null and differ == 0)
