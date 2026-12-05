extends RefCounted

## The suite's arm slimming section: the rigged arm's sleeve is squeezed toward its bone line by
## aw_arm_slim.gd's factors (a cone twice the fist's width read as a pole in first person), the
## glove is left alone, and the result is cached per source mesh. Built on a three-bone stand-in,
## since the arm file itself is the game's. Reports through the suite's `_begin`, `_check` and `_end`.

const ArmSlim := preload("res://addons/fc_weapons/view/aw_arm_slim.gd")

const SHOULDER := Vector3.ZERO
const ELBOW := Vector3(0.0, -0.3, 0.0)
const WRIST := Vector3(0.0, -0.6, 0.0)
const RADIUS := 0.1
const FORE_SCALE := 1.3

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("arm slim: the sleeve narrows toward its bones, the glove is untouched")
	var skeleton := Skeleton3D.new()
	var skin := Skin.new()
	for bone: Array in [["upper_arm", SHOULDER], ["forearm", ELBOW], ["hand", WRIST]]:
		skeleton.add_bone(bone[0])
		skin.add_named_bind(bone[0], Transform3D(Basis.IDENTITY, -(bone[1] as Vector3)))
	# Rings at the upper arm's middle and the forearm's middle and end.
	var heights: Array[float] = [-0.15, -0.45, -0.6]
	var source := ArrayMesh.new()
	_add_rings(source, heights, "Sleeve")
	_add_rings(source, heights, "Glove")

	var slim := ArmSlim.slim(source, skin, skeleton, FORE_SCALE)
	var sleeve: PackedVector3Array = slim.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var glove: PackedVector3Array = slim.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
	var upper_k := lerpf(ArmSlim.UPPER, ArmSlim.UPPER_ELBOW, smoothstep(0.3, 1.0, 0.5))
	var fore_k := lerpf(ArmSlim.ELBOW, ArmSlim.WRIST, 0.5) / FORE_SCALE
	var wrist_k := ArmSlim.WRIST / FORE_SCALE
	var got := [_radius(sleeve[0]), _radius(sleeve[4]), _radius(sleeve[8])]
	suite._check("the upper arm narrows by its factor (%.4f vs %.4f)" % [got[0], RADIUS * upper_k],
		absf(got[0] - RADIUS * upper_k) < 0.0005)
	suite._check("the forearm narrows by its factor over the bone scale (%.4f vs %.4f)" % [got[1], RADIUS * fore_k],
		absf(got[1] - RADIUS * fore_k) < 0.0005)
	suite._check("the wrist is narrower than the glove cuff it tucks into (%.4f < %.4f)" % [got[2] * FORE_SCALE, RADIUS],
		got[2] * FORE_SCALE < RADIUS and absf(got[2] - RADIUS * wrist_k) < 0.0005)
	suite._check("the sleeve keeps its height along the arm", is_equal_approx(sleeve[4].y, -0.45))
	suite._check("the glove surface is not moved", absf(_radius(glove[0]) - RADIUS) < 1e-6 and absf(_radius(glove[8]) - RADIUS) < 1e-6)
	var normals: PackedVector3Array = slim.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	suite._check("the slimmed normals stay unit length", is_equal_approx(normals[5].length(), 1.0))
	suite._check("materials and names carry over (the arm paints by them)",
		slim.surface_get_material(0).resource_name == "Sleeve" and slim.surface_get_name(1) == "Glove")
	suite._check("one slim mesh per source and scale (the two arms share it)",
		ArmSlim.slim(source, skin, skeleton, FORE_SCALE) == slim)
	suite._check("an arm whose bones are not bound is left as it is",
		ArmSlim.slim(source, Skin.new(), skeleton, FORE_SCALE) == source)
	skeleton.free()
	suite._end()


## Four vertices round the arm's (vertical) bone line at each height, normals pointing out.
static func _add_rings(mesh: ArrayMesh, heights: Array[float], material_name: String) -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	for y in heights:
		for dir: Vector3 in [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]:
			verts.append(Vector3(0.0, y, 0.0) + dir * RADIUS)
			normals.append(dir)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arrays)
	var material := StandardMaterial3D.new()
	material.resource_name = material_name
	var s := mesh.get_surface_count() - 1
	mesh.surface_set_material(s, material)
	mesh.surface_set_name(s, material_name)


static func _radius(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()
