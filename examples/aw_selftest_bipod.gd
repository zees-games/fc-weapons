extends RefCounted

## The suite's bipod section: a weapon glb with a bipod as its own mesh node (none of the shipped models has one now; the test seats a
## stand-in on the marksman) has it folded by the third-person model (swung back, still shown)
## while its carrier sprints and unfolds it after. Reports through the suite's `_begin` and `_check`.

class Person extends Node3D:
	var sprint_blend := 0.0

	func swing(_which: StringName) -> void:
		pass

	func set_hold(_kind: int) -> void:
		pass

	func set_support_grip(_at: Vector3) -> void:
		pass

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("bipod: its own node on the marksman, swung back while the carrier sprints")
	var person := Person.new()
	suite.add_child(person)
	var held := AwWorldModel.new()
	held._own_tick = true
	person.add_child(held)
	held.equip(suite._dressed(&"marksman"))
	held.set_ticking(false)
	held.set_process(false)
	var legs := MeshInstance3D.new()
	legs.name = &"bipod"
	var box := BoxMesh.new()
	box.size = Vector3(0.1, 0.12, 0.03)
	legs.mesh = box
	legs.position = Vector3(0.0, -0.06, -0.5)
	held._weapon.add_child(legs)
	held.advance(1.0 / 60.0)
	var bipod := held.find_child("bipod", true, false) as Node3D
	suite._check("the model has a node named bipod", bipod != null)
	if bipod != null:
		var rest := bipod.transform
		suite._check("it is unfolded and shown at rest", bipod.scale == Vector3.ONE and bipod.visible)
		person.sprint_blend = 1.0
		held.advance(1.0 / 60.0)
		suite._check("a full sprint folds it (swung back, then not drawn)", bipod.scale == Vector3.ONE and not bipod.transform.is_equal_approx(rest) and not bipod.visible)
		person.sprint_blend = 0.0
		held.advance(1.0 / 60.0)
		suite._check("it unfolds and shows when the sprint ends", bipod.scale == Vector3.ONE and bipod.transform.is_equal_approx(rest) and bipod.visible)
	var rifle := AwWorldModel.new()
	person.add_child(rifle)
	rifle.equip(suite._dressed(&"rifle"))
	suite._check("a gun without a bipod has none to fold", rifle.find_child("bipod", true, false) == null)
	person.queue_free()
	suite._end()
