extends RefCounted

## The marked sight line against gs-weapon's `IronSight.from_marks`; split out of aw_selftest_sight.gd for file size.
## Reports through the suite's `_check`.

const IronSight := preload("res://addons/gs_weapon/view/gs_weapon_iron_sight.gd")

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	var space := Node3D.new()
	suite.add_child(space)
	var weapon := Node3D.new()
	weapon.transform = Transform3D(Basis(Vector3.UP, 0.7), Vector3(0.1, -0.2, 0.3))
	space.add_child(weapon)
	var body := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radial_segments = 24
	sphere.rings = 12
	body.mesh = sphere
	body.transform = Transform3D(Basis.from_scale(Vector3(0.05, 0.08, 0.6)), Vector3(0.0, 0.01, 0.1))
	weapon.add_child(body)
	var box := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = Vector3(0.03, 0.05, 0.2)
	box.mesh = shape
	box.position = Vector3(0.0, 0.06, -0.3)
	weapon.add_child(box)
	for mark_name in [IronSight.MARK_REAR, IronSight.MARK_FRONT]:
		var mark := Node3D.new()
		mark.name = StringName(mark_name)
		mark.position = Vector3(0.0, 0.07, 0.25 if mark_name == IronSight.MARK_FRONT else -0.35)
		weapon.add_child(mark)
	for forward: Vector3 in [Vector3.FORWARD, Vector3(0.2, 0.0, -1.0)]:
		suite._check("marked sight line equals IronSight.from_marks (forward %s)" % forward, AwViewModel.SightFit.marked_line(weapon, space, forward) == IronSight.from_marks(weapon, space, forward) and not IronSight.from_marks(weapon, space, forward).is_empty())
	weapon.free()
	space.free()

