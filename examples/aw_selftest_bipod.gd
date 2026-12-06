extends RefCounted

## The suite's bipod section: marksman.glb carries its bipod as its own mesh node, and a third-person model folds it (scale zero)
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
	suite._begin("bipod: its own node on the marksman, folded away while the carrier sprints")
	var person := Person.new()
	suite.add_child(person)
	var held := AwWorldModel.new()
	held._own_tick = true
	person.add_child(held)
	held.equip(suite._dressed(&"marksman"))
	held.set_ticking(false)
	held.set_process(false)
	held.advance(1.0 / 60.0)
	var bipod := held.find_child("bipod", true, false) as Node3D
	suite._check("the marksman's glb has a node named bipod", bipod != null)
	if bipod != null:
		suite._check("it is unfolded at rest", bipod.scale == Vector3.ONE)
		person.sprint_blend = 1.0
		held.advance(1.0 / 60.0)
		suite._check("a sprint folds it (scale zero)", bipod.scale == Vector3.ZERO)
		person.sprint_blend = 0.0
		held.advance(1.0 / 60.0)
		suite._check("it unfolds when the sprint ends", bipod.scale == Vector3.ONE)
	var rifle := AwWorldModel.new()
	person.add_child(rifle)
	rifle.equip(suite._dressed(&"rifle"))
	suite._check("a gun without a bipod has none to fold", rifle.find_child("bipod", true, false) == null)
	person.queue_free()
	suite._end()
