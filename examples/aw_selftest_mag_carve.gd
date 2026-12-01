extends RefCounted

## The sliced magazine split (what prewarm runs a frame at a time) against the one-call split. Reports through the
## suite's `_check`.

const MagCarve := preload("res://addons/fc_weapons/view/aw_mag_carve.gd")

var suite: Node


func _init(host: Node) -> void:
	suite = host


## A sphere split at a box over its lower half, once in one call and once a slice a step (a zero budget): the same
## rest and magazine meshes, cap included.
func run() -> void:
	var results: Array[Array] = []
	for sliced: bool in [false, true]:
		var space := Node3D.new()
		var weapon := Node3D.new()
		space.add_child(weapon)
		var mi := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radial_segments = 64
		sphere.rings = 32
		# An ArrayMesh, as a model's meshes are (a PrimitiveMesh has no surface_get_primitive_type).
		var welded := ArrayMesh.new()
		welded.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sphere.get_mesh_arrays())
		mi.mesh = welded
		mi.position = Vector3(0.0, 0.1, 0.0)
		weapon.add_child(mi)
		var box := AABB(Vector3(-1, -1, -1), Vector3(2, 0.9, 2))
		var job: RefCounted = MagCarve.split_job(weapon, space, Transform3D.IDENTITY, box, "selftest|%s" % sliced)
		var steps := 0
		if sliced:
			while not job.step(0):
				steps += 1
		else:
			job.run()
		results.append([_flat(job.entry), steps])
		space.free()
	var one: Array = results[0][0]
	suite._check("sliced magazine split matches the one-call split (%d magazine triangles, %d slices)" % [one[0] if not one.is_empty() else 0, results[1][1]],
		not one.is_empty() and int(one[0]) > 0 and int(results[1][1]) > 1 and one == results[1][0])


## Every surface array of the entry's meshes in a row, with the magazine's triangle count first.
func _flat(entry: Dictionary) -> Array:
	var out: Array = []
	for path: String in entry:
		var pair: Array = entry[path]
		out.append(pair[2])
		for m in 2:
			var mesh: ArrayMesh = pair[m]
			for s in mesh.get_surface_count():
				out.append(mesh.surface_get_arrays(s))
				out.append(mesh.surface_get_material(s))
	return out
