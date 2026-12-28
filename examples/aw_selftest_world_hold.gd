extends RefCounted

## Held gun wall section: a gun's pull off a wall looks past its carrier's own body and past characters, and its muzzle
## transform is drawn true. [Person] and [method _box] serve the third-person hold section too.

const STEP := 1.0 / 60.0


class Carry extends RefCounted:
	var reloading := false
	var switching := false
	var klass: Variant = null
	var wall_pull := 0.0

	func fired(_kick: Variant = null) -> void:
		pass

	func set_class(value: Variant) -> void:
		klass = value


class Person extends Node3D:
	var sprint_blend := 0.0
	var carry := Carry.new()

	func swing(_which: StringName) -> void:
		pass

	func set_hold(_kind: int) -> void:
		pass

	var grip := Vector3.INF

	func set_support_grip(at: Vector3) -> void:
		grip = at


var suite: Node


func _init(host: Node) -> void:
	suite = host


## A box body of [param size] at [param at] under [param parent]; a character when [param character].
static func _box(parent: Node, at: Vector3, size: Vector3, character := false) -> CollisionObject3D:
	var body: CollisionObject3D = CharacterBody3D.new() if character else StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
	body.global_position = at
	return body


## The wall probe looks past its carrier's own body and past characters.
func _wall_exclusions() -> void:
	suite._begin("the wall probe excludes its carrier and passes characters")
	var carrier := StaticBody3D.new()
	suite.add_child(carrier)
	var person := Person.new()
	carrier.add_child(person)
	var held := AwWorldModel.new()
	person.add_child(held)
	held.equip(suite._dressed(&"rifle"))
	held.set_ticking(false)
	held.set_process(false)
	var hand := held._holder.global_position
	var forward := Vector3.FORWARD
	var length := hand.distance_to(held.muzzle_transform().origin)
	var flash := held.muzzle_transform()
	suite._check("a world model's muzzle transform is unscaled and looks down the barrel, so a flash on it is drawn true (scale %s, off the barrel by %.3f)"
		% [flash.basis.get_scale(), (-flash.basis.z).distance_to(held.muzzle_direction())],
		flash.basis.get_scale().is_equal_approx(Vector3.ONE) and (-flash.basis.z).is_equal_approx(held.muzzle_direction()))
	var flat := Vector3(4.0, 4.0, 0.1)
	var own := CollisionShape3D.new()
	var own_box := BoxShape3D.new()
	own_box.size = flat
	own.shape = own_box
	carrier.add_child(own)
	own.global_position = hand + forward * 0.05
	await suite.get_tree().physics_frame
	await suite.get_tree().physics_frame
	var plain := PhysicsRayQueryParameters3D.create(hand - forward * AwWorldModel.WALL_ARM, hand + forward * length)
	var crossed := held.get_world_3d().direct_space_state.intersect_ray(plain)
	var pull := _pull(held)
	suite._check("the carrier's own body crosses the probe's ray (hit %s) yet the probe sees no wall (pull %.3f)"
		% [not crossed.is_empty(), pull], not crossed.is_empty() and crossed["collider"] == carrier and pull == 0.0)
	var stranger := _box(suite, hand + forward * 0.05 + Vector3(0.0, 0.0, -0.02), flat, true)
	var wall := _box(suite, hand + forward * (length * 0.5), flat)
	await suite.get_tree().physics_frame
	await suite.get_tree().physics_frame
	pull = _pull(held)
	suite._check("a character in front of a wall is passed and the wall pulls the gun (pull %.4f)" % pull, pull > 0.0)
	wall.free()
	await suite.get_tree().physics_frame
	var after := _pull(held)
	suite._check("with the wall gone the gun is let out again (pull %.4f, then %.4f)" % [pull, after], after < 0.001)
	stranger.free()
	carrier.free()
	suite._end()


## The gun's pull off a wall after two seconds of fixed frames.
func _pull(held: AwWorldModel) -> float:
	for _frame in 120:
		held.advance(STEP)
	return held.wall_amount()


func run() -> void:
	await _wall_exclusions()
