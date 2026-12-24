extends RefCounted

## The suite's wall bound section: [method AwWallSlam.barrel_turn] gives the same barrel with its open-air sphere first
## ([member AwWallSlam.bound_first]) as with every probe, for seeded eyes round a room of walls, a step, a pillar and a
## character body; some eyes stand in open air and some against a wall. Reports through the suite's `_begin`, `_check` and `_end`.

const EYES := 600
const SEED := 20261202
const MUZZLE := Vector3(0.12, -0.1, -0.55)

var suite: Node


## A view model with its own answer to whether the world is near.
class OwnNear extends AwViewModel:
	func _world_near(_space: PhysicsDirectSpaceState3D, _eye: Vector3, _radius: float) -> bool:
		return true


func _init(host: Node) -> void:
	suite = host


func _box(room: Node3D, size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	room.add_child(body)


func _room() -> Node3D:
	var room := Node3D.new()
	suite.add_child(room)
	_box(room, Vector3(12.0, 0.2, 12.0), Vector3(0.0, -0.1, 0.0))
	_box(room, Vector3(0.2, 3.0, 8.0), Vector3(2.5, 1.5, 0.0))
	_box(room, Vector3(8.0, 3.0, 0.2), Vector3(0.0, 1.5, -2.5))
	_box(room, Vector3(0.6, 0.4, 0.6), Vector3(-1.0, 0.2, 1.0))
	_box(room, Vector3(0.3, 3.0, 0.3), Vector3(0.5, 1.5, 0.5))
	var person := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	person.add_child(shape)
	person.position = Vector3(-1.5, 0.9, -1.0)
	room.add_child(person)
	return room


func _wall() -> Dictionary:
	return {"reach": 1.0, "margin": 0.03, "max": 0.34, "floor_look": 40.0, "cast": 0.08, "spread": 0.1, "impulse": 1.0,
		"lean": 1.0, "push": 1.0, "nudge": 0.6}


func run() -> void:
	suite._begin("the wall bound turns every barrel as the full probe does")
	var room := _room()
	await suite.get_tree().physics_frame
	await suite.get_tree().physics_frame
	var space := room.get_world_3d().direct_space_state
	var w := _wall()
	var none: Array[RID] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var was_native := AwWallSlam.native_probe
	AwWallSlam.native_probe = false
	var was := AwWallSlam.bound_first
	var differ := -1
	var open := 0
	var turned := 0
	for i in range(EYES):
		var origin := Vector3(rng.randf_range(-2.4, 2.4), rng.randf_range(0.2, 2.2), rng.randf_range(-2.4, 2.4))
		var look := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.8, 0.8), rng.randf_range(-1.0, 1.0))
		if look.length() < 0.1:
			look = Vector3.FORWARD
		var eye := Transform3D(Basis.looking_at(look.normalized(), Vector3.UP), origin)
		var speed := rng.randf_range(0.0, 6.0)
		var aim := rng.randf()
		AwWallSlam.bound_first = false
		var full := AwWallSlam.barrel_turn(space, eye, MUZZLE, 1.0, w, 1.0, 1.0, speed, aim, 0xFFFFFFFF, true, none, 0.5)
		AwWallSlam.bound_first = true
		var bound := AwWallSlam.barrel_turn(space, eye, MUZZLE, 1.0, w, 1.0, 1.0, speed, aim, 0xFFFFFFFF, true, none, 0.5)
		var clear := AwWallSlam._open_air(space, origin, 1.0 + 0.03 + AwWallSlam.BOUND_SLACK, 0xFFFFFFFF, true, none)
		if differ < 0 and full != bound:
			differ = i
		if clear:
			open += 1
		if full != Basis.IDENTITY:
			turned += 1
	AwWallSlam.bound_first = was
	AwWallSlam.native_probe = was_native
	suite._check("bound on and off give the same barrel for all %d seeded eyes (first differs at %d; %d in open air, %d turned)"
		% [EYES, differ, open, turned], differ < 0 and open > 20 and turned > 20)
	var person := room.get_child(room.get_child_count() - 1) as CharacterBody3D
	suite._check("a character body alone leaves the air open", AwWallSlam._open_air(space, person.position + Vector3(0.6, 0.0, 0.0), 0.5, 0xFFFFFFFF, true, none)
		and not AwWallSlam._open_air(space, person.position + Vector3(0.6, 0.0, 0.0), 0.5, 0xFFFFFFFF, false, none))
	if ClassDB.class_exists(&"GSSimGunWall"):
		_native(room, space, w, none)
	room.queue_free()
	suite._end()


## gs-sim's prober against the script, seeded eyes in the same room (the suite counts these only with the class there).
func _native(room: Node3D, space: PhysicsDirectSpaceState3D, w: Dictionary, none: Array[RID]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 1
	var camera := Node3D.new()
	var host := Node3D.new()
	camera.add_child(host)
	room.add_child(camera)
	var was := AwWallSlam.native_probe
	var turns := -1
	var probes := -1
	var turned := 0
	for i in range(EYES):
		var origin := Vector3(rng.randf_range(-2.4, 2.4), rng.randf_range(0.2, 2.2), rng.randf_range(-2.4, 2.4))
		var look := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.8, 0.8), rng.randf_range(-1.0, 1.0) - 0.01)
		camera.global_transform = Transform3D(Basis.looking_at(look.normalized(), Vector3.UP), origin)
		var eye := camera.global_transform
		var speed := rng.randf_range(0.0, 6.0)
		var aim := rng.randf()
		var size := rng.randf_range(0.6, 2.0)
		var dir := (eye.basis * MUZZLE).normalized()
		var people := i % 4 != 0
		AwWallSlam.native_probe = false
		var turn := AwWallSlam.barrel_turn(space, eye, MUZZLE, size, w, 1.0, 1.0, speed, aim, 0xFFFFFFFF, people, none, 0.5)
		var hit := AwWallSlam.probe_row(host, 0.6, 0xFFFFFFFF, people, none, dir, w, 0.1)
		AwWallSlam.native_probe = true
		if turns < 0 and turn != AwWallSlam.barrel_turn(space, eye, MUZZLE, size, w, 1.0, 1.0, speed, aim, 0xFFFFFFFF, people, none, 0.5):
			turns = i
		var native_hit := AwWallSlam.probe_row(host, 0.6, 0xFFFFFFFF, people, none, dir, w, 0.1)
		# The open-air sphere leaves the normal zero where the probe met nothing deep enough to matter.
		if probes < 0 and (hit["depth"] != native_hit["depth"] or hit["sides"] != native_hit["sides"]
				or (hit["depth"] > 0.0 and hit["normal"] != native_hit["normal"])):
			probes = i
		if turn != Basis.IDENTITY:
			turned += 1
	AwWallSlam.native_probe = was
	suite._check("the native barrel turn is the script's for %d eyes (first differs at %d; %d turned)" % [EYES, turns, turned], turns < 0 and turned > 20)
	suite._check("the native wall probe is the script's (first differs at %d)" % probes, probes < 0)
	var own := OwnNear.new()
	suite._check("a view model with its own _world_near keeps the script's world share", own._near_overridden())
	own.free()
