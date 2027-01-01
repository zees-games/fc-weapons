extends RefCounted

## The suite's native effects section: what gs-sim's shot crowd draws for a miss, a body, a carried gun and a script that
## overrides a hook, that all of it ends, and that a freed shooter takes its own along. Reports through the suite's `_begin`,
## `_check` and `_end`.

const MUZZLE := Transform3D(Basis.IDENTITY, Vector3(0.0, 51.0, -0.6))
const HIT := Vector3(0.0, 51.0, -9.0)

var suite: Node


func _init(p_suite: Node) -> void:
	suite = p_suite


func run() -> void:
	suite._begin("a shot's effects are drawn, moved and ended in the library")
	var there := ClassDB.class_has_method(&"GSSimShotCrowd", &"fire")
	suite._check("the library has the shot crowd (%s)" % there, there or OS.has_environment("CI"))
	_images()
	if there:
		_shots()
		_hooks()
	suite._end()


func _images() -> void:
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


## A miss, a body and a carried gun: a flash with its light and petals, one tracer, the impact of what was hit, and nothing left.
func _shots() -> void:
	var pool := AwFxPool.new()
	suite.add_child(pool)
	var camera := Camera3D.new()
	suite.add_child(camera)
	camera.global_position = Vector3(6.0, 52.0, 4.0)
	camera.make_current()
	var gun := Node3D.new()
	suite.add_child(gun)
	var shots := _shooter(AwShotFx.new())
	for case: StringName in [&"miss", &"body", &"carried"]:
		shots.body_trace = _on_target if case == &"body" else Callable()
		shots.carrier = gun if case == &"carried" else null
		var follow := (func() -> Transform3D: return MUZZLE) if case == &"carried" else Callable()
		GSFxLightBudget.reset()  # one process-wide cap: a slot the last shot still holds would refuse this one's light
		shots.play_remote(AwWeaponNet.KIND_SHOT, MUZZLE, Vector3.FORWARD, &"rifle", 0.0, follow)
		var landed := shots.count_of(&"spark") + shots.count_of(&"puff") + shots.count_of(&"hit") + shots.count_of(&"mist")
		var ends := shots.tracer_ends()
		suite._check("%s: a flash, petals and a light are drawn (%d, %d, %d)" % [case, shots.count_of(&"flash"), shots.count_of(&"petal"),
				shots.count_of(&"flashlight")],
			shots.count_of(&"flash") == 1 and shots.count_of(&"petal") > 0 and shots.count_of(&"flashlight") == 1)
		suite._check("%s: one tracer goes from the gun, and only a hit draws an impact (%s, %d)" % [case, ends, landed],
			ends.size() == 2 and ends[1].z < ends[0].z and (landed > 0) == (case == &"body"))
		if case == &"carried":
			_rides(pool, shots, gun)
		shots.advance(5.0)
		suite._check("%s: all of it ends (%d left)" % [case, shots.live_count()], shots.live_count() == 0)
	shots.carrier = null
	var wall := StaticBody3D.new()  # a mark stays only on what does not move
	suite.add_child(wall)
	shots.play_impact(HIT, Vector3.BACK, wall)
	wall.free()
	var marked := shots.mark_count()
	shots.advance(AwShotFx.MARK_LIFE)
	suite._check("a wall mark is left, and ends (%d, then %d)" % [marked, shots.mark_count()], marked == 1 and shots.shown_nodes().is_empty())
	shots.play_remote(AwWeaponNet.KIND_SHOT, MUZZLE, Vector3.FORWARD, &"rifle")
	var before := shots.live_count()
	shots.free()
	suite._check("a freed shooter takes its effects along (%d before)" % before, before > 0 and _shown(pool) == 0)
	pool.free()
	camera.free()
	gun.free()


## A game's script that overrides the ray or the impact is still asked, once a shot.
func _hooks() -> void:
	var own := OwnWay.new()
	_shooter(own)
	own.play_remote(AwWeaponNet.KIND_SHOT, MUZZLE, Vector3.FORWARD, &"rifle")
	suite._check("a script's own trace_ray and play_impact are called (%d, %d)" % [own.traced, own.landed], own.traced == 1 and own.landed == 1)
	own.free()


func _shooter(shots: AwShotFx) -> AwShotFx:
	shots.sounds = false
	shots.binbun_flash = false  # the drawn flash, petals and light, not the pack's
	suite.add_child(shots)
	return shots


static func _on_target(_eye: Vector3, _dir: Vector3, _reach: float) -> Dictionary:
	return {"position": HIT, "normal": Vector3.BACK, "collider": null, "shape": -1}


## The flash of a shot that rides a gun moves with it.
func _rides(pool: AwFxPool, shots: AwShotFx, gun: Node3D) -> void:
	var before := _flash_at(shots)
	gun.position += Vector3(0.0, 0.5, 0.0)
	pool._shot_crowd._crowd.call(&"place")
	var moved := _flash_at(shots) - before
	suite._check("the flash rides its gun (%s)" % moved, moved.is_equal_approx(Vector3(0.0, 0.5, 0.0)))
	gun.position = Vector3.ZERO


func _flash_at(shots: AwShotFx) -> Vector3:
	var cores := shots.shown_nodes(AwShotFx._flash_mat(false))
	return cores[0].global_position if not cores.is_empty() else Vector3.INF


func _shown(pool: AwFxPool) -> int:
	return pool._shot_crowd.get_children().filter(func(node: Node3D) -> bool: return node.visible).size()


class OwnWay extends AwShotFx:
	var traced := 0
	var landed := 0

	func trace_ray(eye: Vector3, dir: Vector3, reach: float) -> Dictionary:
		traced += 1
		return {"position": HIT, "normal": Vector3.BACK, "collider": null, "shape": -1}

	func play_impact(at: Vector3, normal: Vector3, collider: Object, weapon_class: StringName = &"", shape: int = -1) -> void:
		landed += 1
		super(at, normal, collider, weapon_class, shape)


func _lit_across(image: Image, row: int) -> int:
	var lit := 0
	for x in image.get_width():
		lit += 1 if image.get_pixel(x, row).a > 0.1 else 0
	return lit
