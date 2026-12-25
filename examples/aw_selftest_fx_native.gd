extends RefCounted

## The suite's native effects section: two shooters given the same effects and marks, one stepped by the script and one
## by GSSimShotEffects, show the same thing on every frame. Reports through the suite's `_begin`, `_check` and `_end`.

## Long enough for the marks to end: 50 frames of 0.013 s, then 0.7 s each, past AwShotFx.MARK_LIFE.
const FRAMES := 62

var suite: Node


func _init(p_suite: Node) -> void:
	suite = p_suite


func run() -> void:
	suite._begin("effects and marks in the native loop match the script's")
	var library := ClassDB.class_exists(&"GSSimShotEffects")
	var was := AwShotFx.native_effects
	var camera := Camera3D.new()
	suite.add_child(camera)
	camera.make_current()
	var pair: Array[AwShotFx] = []
	for native: bool in [false, true]:
		var shots := AwShotFx.new()
		shots.sounds = false
		suite.add_child(shots)
		shots.set_process(false)
		AwShotFx.native_effects = native
		seed(77)
		_fill(shots)
		pair.append(shots)
	AwShotFx.native_effects = was
	suite._check("the library steps one of them exactly when it is loaded (library %s)" % library,
		pair[0]._native_fx == null and (pair[1]._native_fx != null) == library
		and (library or OS.has_environment("CI")))
	var differ := ""
	var most := pair[0].live_count()
	for frame in FRAMES:
		for shots in pair:
			shots.advance(0.013 if frame < 50 else 0.7)
		if differ.is_empty():
			differ = _differs(pair[0], pair[1], frame)
	suite._check("the same picture on every frame, %d effects at first (%s)" % [most, differ], differ.is_empty() and most >= 9)
	for shots in pair:
		shots.advance(AwShotFx.MARK_LIFE)
	suite._check("all of them end (%d, %d left)" % [pair[1].live_count(), pair[1].mark_count()], pair[1].is_idle())
	for shots in pair:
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


class OwnWay extends AwShotFx:
	pass


func _lit_across(image: Image, row: int) -> int:
	var lit := 0
	for x in image.get_width():
		lit += 1 if image.get_pixel(x, row).a > 0.1 else 0
	return lit


## One of every kind, a flash on a moving muzzle, and three marks.
func _fill(shots: AwShotFx) -> void:
	var muzzle := func() -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(0.1, 1.0, -0.5))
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
