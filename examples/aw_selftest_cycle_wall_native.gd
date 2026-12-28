extends RefCounted

## The weapon cycle, the wall push and the fed round's hand in gs-sim: what each must do on every gun, and a view model with its own version of a hook must run it.

const FeedKeys := preload("res://addons/fc_weapons/view/aw_feed_keys.gd")
const WallRoom := preload("aw_selftest_wall_bound.gd")
const SECTION := "the native cycle and wall push hold"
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
	_cycles_run(camera, rows)
	_walls_hold(camera, rows, rng)
	_feeds_agree(rng)
	var bolt := _held(OwnBolt.new(), camera, &"sniper", rows)
	bolt._set_bolt(1.0)
	suite._check("a view model with its own bolt keeps it", bolt._cycle_back == 0.5)
	bolt.free()
	var wall := _held(OwnWall.new(), camera, &"rifle", rows)
	wall.advance(STEP)
	suite._check("a view model with its own wall push keeps it", wall._wall.amount == 0.0)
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


## Every gun's cycle draws its part back by its whole travel, sounds both cues if it has them, and ends with the part home.
func _cycles_run(camera: Camera3D, rows: Dictionary) -> void:
	var wrong: Array[String] = []
	var moved := 0
	for role: StringName in rows:
		if rows[role]["motion"] != "gun":
			continue
		var view := _held(AwViewModel.new(), camera, role, rows)
		var part := view._weapon.find_child(String(view._art.bolt_node), true, false) as Node3D if view._art.bolt_node != &"" else null
		var home := part.position if part != null else Vector3.ZERO
		view._start_cycle(0.9)
		var ran := view._cycle_t >= 0.0
		var most := 0.0
		var heard := 0
		for _i in 240:
			if view._cycle_t < 0.0:
				break
			view._advance_cycle(STEP)
			most = maxf(most, view._cycle_back)
			heard = maxi(heard, view._cycle_heard)
		if ran and part != null and view._art.bolt_travel > 0.0:
			moved += 1
			var cued := heard == 2 or not AwViewModel.CYCLE_CUES.has(view._art.cycle_style)
			if view._cycle_t >= 0.0 or most <= 0.5 or not cued or part.position.distance_to(home) > 0.002:
				wrong.append(String(role))
		view.free()
	suite._check("%d guns work their part and bring it home %s" % [moved, wrong], moved > 0 and wrong.is_empty())


func _walls_hold(camera: Camera3D, rows: Dictionary, rng: RandomNumberGenerator) -> void:
	var view := _held(AwViewModel.new(), camera, &"rifle", rows)
	suite._check("the wall push is asked natively", view.wall_native())
	var broken := 0
	var pushed := 0
	for i in WALL_FRAMES:
		if i % 20 == 0:
			camera.position = Vector3(rng.randf_range(-2.0, 2.2), rng.randf_range(0.6, 1.8), rng.randf_range(-2.2, 2.0))
			camera.rotation = Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-PI, PI), 0.0)
		view._speed = rng.randf_range(0.0, 7.0)
		view._strafe_now = rng.randf_range(-5.0, 5.0)
		view._aim_fraction = [0.0, 0.0, rng.randf()][i % 3]
		var pose := view._animated.transform
		view._advance_wall(STEP)
		broken += 0 if view._wall.normal_local.is_finite() and is_finite(view._wall.amount) and view._animated.transform.is_finite() else 1
		view._animated.transform = pose
		pushed += 1 if view._wall.amount > 0.0 else 0
	suite._check("%d wall frames, %d pushed, %d not finite" % [WALL_FRAMES, pushed, broken], pushed > 0 and broken == 0)
	view.free()



func _feeds_agree(rng: RandomNumberGenerator) -> void:
	var keys := [[0.0, Vector3(0.0, 0.02, -0.3), Vector3.ZERO], [0.2, Vector3(0.04, -0.2, -0.1), Vector3.ZERO],
		[0.55, Vector3(0.01, 0.05, -0.02), Vector3.ZERO], [0.7, Vector3(0.0, 0.03, 0.06), Vector3.ZERO], [1.0, Vector3(0.0, 0.02, -0.3), Vector3.ZERO]]
	var flat := FeedKeys.rows(keys)
	var reload: Object = ClassDB.instantiate(&"GSSimViewReload")
	var differ := 0
	for i in 200:
		var t := rng.randf_range(-0.1, 1.1)
		differ += 1 if reload.feed_hand(flat, t) != AwWeaponPose.sample_field(keys, t, 1) else 0
	suite._check("the fed round's hand is the same (%d differ)" % differ, differ == 0)
