extends RefCounted

## AwShotFx.trace_ray and body_trace: the presentation ray meets a character's movement capsule unless the game
## decides where its bodies are. Reports through the suite's `_begin`, `_check` and `_end`.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func _solid(body: PhysicsBody3D, shape: Shape3D, at: Vector3) -> void:
	var owner_shape := CollisionShape3D.new()
	owner_shape.shape = shape
	body.add_child(owner_shape)
	body.position = at
	suite.add_child(body)


func run() -> void:
	suite._begin("presentation ray and body_trace")
	var wall := StaticBody3D.new()
	_solid(wall, BoxShape3D.new(), Vector3(0, 0, -10))
	(wall.get_child(0) as CollisionShape3D).shape = BoxShape3D.new()
	((wall.get_child(0) as CollisionShape3D).shape as BoxShape3D).size = Vector3(20, 20, 1)
	var capsule := CharacterBody3D.new()
	_solid(capsule, CapsuleShape3D.new(), Vector3(0, 0, -5))
	var fx := AwShotFx.new()
	suite.add_child(fx)
	await suite.get_tree().physics_frame
	await suite.get_tree().physics_frame
	var hit := fx.trace_ray(Vector3.ZERO, Vector3.FORWARD, 30.0)
	suite._check("unset, the capsule is the body", hit.get("collider") == capsule)
	var asked: Array = []
	fx.body_trace = func(eye: Vector3, dir: Vector3, reach: float) -> Dictionary:
		asked.append(reach)
		return {}
	hit = fx.trace_ray(Vector3.ZERO, Vector3.FORWARD, 30.0)
	suite._check("set, the ray passes the capsule to the wall", hit.get("collider") == wall)
	suite._check("and the game was asked within the world hit", asked.size() == 1 and absf(float(asked[0]) - 9.5) < 0.05)
	fx.body_trace = func(eye: Vector3, dir: Vector3, reach: float) -> Dictionary:
		return {"position": eye + dir * 6.0, "collider": capsule}
	hit = fx.trace_ray(Vector3.ZERO, Vector3.FORWARD, 30.0)
	suite._check("the game's body hit wins over the wall",
		hit.get("collider") == capsule and hit["position"].is_equal_approx(Vector3(0, 0, -6)) and hit["normal"].is_equal_approx(Vector3.BACK))
	suite._check("excluded bodies stay excluded for later shots", fx.exclude.is_empty())
	suite._end()
	fx.queue_free()
	capsule.queue_free()
	wall.queue_free()
