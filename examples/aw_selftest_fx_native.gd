extends RefCounted

## The suite's native effects section: effects and marks stepped by GSSimShotEffects move and end, and a shooter
## whose shots and marks the pool's crowds draw shows the same as one that steps its own. Reports through the suite's `_begin`, `_check` and `_end`.

## Long enough for the marks to end: 50 frames of 0.013 s, then 0.7 s each, past AwShotFx.MARK_LIFE.
const FRAMES := 62

var suite: Node
var _muzzle := Vector3(0.1, 1.0, -0.5)


func _init(p_suite: Node) -> void:
	suite = p_suite


func run() -> void:
	suite._begin("effects and marks are aged, moved and ended in the library")
	var there := ClassDB.class_exists(&"GSSimShotEffects")
	var camera := Camera3D.new()
	suite.add_child(camera)
	camera.make_current()
	var shots := AwShotFx.new()
	shots.sounds = false
	suite.add_child(shots)
	shots.set_process(false)
	_fill(shots)
	var most := shots.live_count()
	suite._check("without the library no effect starts, with it every one does (%d, library %s)" % [most, there],
		most == (11 if there else 0) and shots.mark_count() == (3 if there else 0) and (there or OS.has_environment("CI")))
	var rider: Node3D = shots._live[4]["node"] if there else null
	var was := rider.global_position if there else Vector3.ZERO
	_muzzle += Vector3(0.0, 0.5, 0.0)
	shots.advance(0.013)
	var moved := rider.global_position - was if there else Vector3.ZERO
	suite._check("a flash that follows a muzzle is at it (%s), and a tethered beam starts there" % moved, not there
		or (rider.global_position.is_equal_approx(_muzzle)
		and (shots._live[10]["node"] as Node3D).global_position.is_equal_approx((_muzzle + Vector3(0.1, 1.0, -9.0)) * 0.5)))
	for frame in FRAMES:
		shots.advance(0.013 if frame < 50 else 0.7)
	shots.advance(AwShotFx.MARK_LIFE)
	suite._check("all of them end (%d and %d left)" % [shots.live_count(), shots.mark_count()], shots.is_idle())
	shots.queue_free()
	camera.queue_free()
	var image := AwShotFx._spark_burst().get_image()
	var lit := 0
	for step in 72:
		var at := Vector2(31.5, 31.5) + Vector2.from_angle(TAU * step / 72.0) * 14.0
		lit += 1 if image.get_pixelv(Vector2i(at.round())).a > 0.1 else 0
	suite._check("a strike is rays off a hot point, not a round ball (%d of 72 lit half way out, middle %.2f)"
		% [lit, image.get_pixel(32, 32).a], lit >= 5 and lit <= 25 and image.get_pixel(32, 32).a > 0.8)
	var tongue := AwShotFx._flame_tongue().get_image()
	var foot := _lit_across(tongue, 61)
	var belly := _lit_across(tongue, 42)
	var tip := _lit_across(tongue, 6)
	suite._check("a flash petal is a tongue: narrow at the muzzle, full a third out, drawn to a tip (%d, %d and %d px)" % [foot, belly, tip],
		foot > 2 and belly > foot and tip < foot)
	suite._end()
	_crowd()
	_shots()


## A shooter that joins the pool's mark crowd sleeps, and its marks look as they do on one that steps its own.
func _crowd() -> void:
	suite._begin("marks stepped by the pool's crowd match the shooter's own")
	var there := ClassDB.class_exists(&"GSSimMarkCrowd")
	var pool := AwFxPool.new()
	suite.add_child(pool)
	var own := OwnWay.new()
	var joined := AwShotFx.new()
	var pair: Array[AwShotFx] = [own, joined]
	for shots in pair:
		shots.sounds = false
		suite.add_child(shots)
		seed(78)
		for i in 3:
			shots._mark(Vector3(i, 1.0, -8.0), Vector3.BACK)
		shots._process(0.013)
	suite._check("one sleeps exactly when the library steps its marks (%s), a script extending it never does" % there,
		joined.is_processing() != there and own.is_processing())
	var differ := ""
	for frame in FRAMES:
		var delta := 0.013 if frame < 50 else 0.7
		if frame == 20:
			for shots in pair:
				seed(79)
				shots._mark(Vector3(0.0, 2.0, -8.0), Vector3.BACK)
		if there:
			pool._mark_crowd._process(delta)
		for shots in pair:
			if shots.is_processing():
				shots._process(delta)
		if differ.is_empty():
			differ = _differs(own, joined, frame)
	suite._check("the same marks on every frame (%s), all gone at the end" % differ,
		differ.is_empty() and joined.is_idle() and own.is_idle())
	for shots in pair:
		shots._mark(Vector3.ZERO, Vector3.BACK)
		shots._process(0.013)
		shots.advance(AwShotFx.MARK_LIFE)
	suite._check("a step by hand moves marks the crowd has", joined.is_idle() and own.is_idle())
	joined._mark(Vector3.ZERO, Vector3.BACK)
	joined._process(0.013)
	pool.free()
	suite._check("without its pool it steps its own again", joined.is_processing() and joined.mark_count() == 1)
	for shots in pair:
		shots.queue_free()
	suite._end()


## Watched shots drawn whole in the library: the same effects, tracers and marks as a shooter's own way, and nothing left.
func _shots() -> void:
	suite._begin("a watched shot drawn in the library matches a shooter's own")
	var there := ClassDB.class_has_method(&"GSSimShotCrowd", &"set_impacts")
	var pool := AwFxPool.new()
	suite.add_child(pool)
	var camera := Camera3D.new()
	suite.add_child(camera)
	camera.global_position = Vector3(6.0, 52.0, 4.0)
	camera.make_current()
	var gun := Node3D.new()
	suite.add_child(gun)
	var own := OwnWay.new()
	var crowd := AwShotFx.new()
	var pair: Array[AwShotFx] = [own, crowd]
	var hit := {"position": Vector3(0.0, 51.0, -9.0), "normal": Vector3.BACK, "collider": null, "shape": -1}
	var muzzle := Transform3D(Basis.IDENTITY, Vector3(0.0, 51.0, -0.6))
	var differ := ""
	for shots in pair:
		shots.sounds = false
		shots.binbun_flash = false  # the drawn flash, petals and light, not the pack's
		suite.add_child(shots)
	for case: StringName in [&"miss", &"body", &"carried"]:
		for shots in pair:
			shots.body_trace = (func(_eye: Vector3, _dir: Vector3, _reach: float) -> Dictionary: return hit) if case == &"body" else Callable()
			shots.carrier = gun if case == &"carried" else null
			var follow := (func() -> Transform3D: return muzzle) if case == &"carried" else Callable()
			GSFxLightBudget.reset()  # one process-wide cap: a slot the last shot still holds would refuse this one's light
			shots.play_remote(AwWeaponNet.KIND_SHOT, muzzle, Vector3.FORWARD, &"rifle", 0.0, follow)
		for kind: StringName in [&"tracer", &"petal", &"flash", &"spark", &"puff", &"hit", &"mist"]:
			if own.count_of(kind) != crowd.count_of(kind) and differ.is_empty():
				differ = "%s: %d and %d of %s" % [case, own.count_of(kind), crowd.count_of(kind), kind]
		# A shooter keeps a drawn flash's light on the flash's own row, the crowd on one of its own.
		if differ.is_empty() and own._lights_live() != (crowd.count_of(&"flashlight") if there else crowd._lights_live()):
			differ = "%s: %d and %d lights" % [case, own._lights_live(), crowd.count_of(&"flashlight")]
		var ours := own.tracer_ends()
		var theirs := crowd.tracer_ends()
		if differ.is_empty() and (ours.size() != 2 or theirs.size() != 2 or not ours[0].is_equal_approx(theirs[0]) or not ours[1].is_equal_approx(theirs[1])):
			differ = "%s: tracer %s and %s" % [case, ours, theirs]
		if case == &"carried" and there:
			_rides(pool, gun)
		for shots in pair:
			shots.advance(5.0)
		if differ.is_empty() and own.live_count() + crowd.live_count() > 0:
			differ = "%s: %d and %d left" % [case, own.live_count(), crowd.live_count()]
	suite._check("the same effects and tracer for a miss, a body and a carried gun (%s)" % differ, differ.is_empty())
	suite._check("the library drew one of them exactly when it has the class (%s), a script extending it never" % there,
		own._shot_crowd == null and (crowd._shot_crowd != null) == there and (there or OS.has_environment("CI")))
	crowd.carrier = null
	crowd.play_remote(AwWeaponNet.KIND_SHOT, muzzle, Vector3.FORWARD, &"rifle")
	var before := crowd.live_count()
	crowd.free()
	if there:
		suite._check("a freed shooter takes its effects along (%d before)" % before, before > 0 and _shown(pool) == 0)
	own.free()
	pool.free()
	camera.queue_free()
	gun.queue_free()
	suite._end()


## The flash of a shot that rides a gun moves with it.
func _rides(pool: AwFxPool, gun: Node3D) -> void:
	var before := _flash_at(pool)
	gun.position += Vector3(0.0, 0.5, 0.0)
	pool._shot_crowd._crowd.call(&"place")
	var moved := _flash_at(pool) - before
	suite._check("the flash rides its gun (%s)" % moved, moved.is_equal_approx(Vector3(0.0, 0.5, 0.0)))
	gun.position = Vector3.ZERO


func _flash_at(pool: AwFxPool) -> Vector3:
	for node: Node in pool._shot_crowd.get_children():
		var quad := node as MeshInstance3D
		if quad != null and quad.visible and quad.material_override == AwShotFx._flash_mat(false):
			return quad.global_position
	return Vector3.INF


func _shown(pool: AwFxPool) -> int:
	var shown := 0
	for node: Node in pool._shot_crowd.get_children():
		shown += 1 if (node as Node3D).visible else 0
	return shown


class OwnWay extends AwShotFx:
	pass


func _lit_across(image: Image, row: int) -> int:
	var lit := 0
	for x in image.get_width():
		lit += 1 if image.get_pixel(x, row).a > 0.1 else 0
	return lit


## One of every kind, a flash and a beam on a moving muzzle, and three marks.
func _fill(shots: AwShotFx) -> void:
	var muzzle := func() -> Transform3D: return Transform3D(Basis.IDENTITY, _muzzle)
	var rows: Array[Dictionary] = [
		{"kind": &"tracer", "life": 0.2, "from": Vector3(0.0, 1.0, -1.0), "to": Vector3(3.0, 2.0, -20.0), "length": 4.0, "width": 0.004},
		{"kind": &"beam", "life": 0.3, "hold": 0.4},
		{"kind": &"petal", "life": 0.05},
		{"kind": &"flash", "life": 0.06, "size": 0.2, "energy": 2.0},
		{"kind": &"flash", "life": 0.09, "size": 0.2, "energy": 2.0, "follow": muzzle, "rel": Transform3D.IDENTITY},
		{"kind": &"spark", "life": 0.09, "size": 0.1},
		{"kind": &"puff", "life": 0.45, "size": 0.25},
		{"kind": &"hit", "life": 0.16, "size": 0.3},
		{"kind": &"mist", "life": 0.45, "size": 0.3, "origin": Vector3(1.0, 1.0, -12.0), "drift": Vector3(0.4, 0.1, 0.0)},
	]
	for i in rows.size():
		var node := shots._mesh(shots._quad_mesh(), shots._spark_mat())
		node.global_position = Vector3(0.5 * i, 1.0, -3.0 * i - 1.0)
		shots._add(node, rows[i])
	var light := OmniLight3D.new()
	shots.add_child(light)
	shots._add(light, {"kind": &"flashlight", "life": 0.05, "light": light, "energy": 1.5})
	shots._add(shots._mesh(shots._quad_mesh(), shots._spark_mat()), {"kind": &"beam", "life": 0.3, "tether": muzzle, "to": Vector3(0.1, 1.0, -9.0), "width": 0.02})
	for i in 3:
		shots._mark(Vector3(i, 1.0, -8.0), Vector3.BACK)


## What first differs between the two, or "".
func _differs(one: AwShotFx, two: AwShotFx, frame: int) -> String:
	if one.live_count() != two.live_count() or one.mark_count() != two.mark_count():
		return "frame %d: %d and %d effects, %d and %d marks" % [frame, one.live_count(), two.live_count(), one.mark_count(), two.mark_count()]
	for list: StringName in [&"_live", &"_marks"]:
		var ours: Array[Dictionary] = one.get(list)
		var theirs: Array[Dictionary] = two.get(list)
		for i in ours.size():
			if _look(ours[i]["node"]) != _look(theirs[i]["node"]):
				return "frame %d: %s row %d, %s" % [frame, list, i, ours[i].get("kind", "mark")]
	return ""


func _look(node: Node3D) -> Array:
	var skin := node as GeometryInstance3D
	var light := node as OmniLight3D
	return [node.global_transform, skin.transparency if skin != null else 0.0, light.light_energy if light != null else 0.0]
