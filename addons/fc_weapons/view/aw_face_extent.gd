extends RefCounted

## How far a mesh's corners reach along a direction, read with engine-side work instead of a script loop over every corner:
## the corners are mapped to their dot with the direction (the same float products a script `p.dot(d)` makes) and sorted natively.
## No `class_name`: preloaded by path.


## `Vector2(least, greatest)` of `p.dot(direction)` over [param faces]'s corners; `Vector2(INF, -INF)` with none.
static func range_along(faces: PackedVector3Array, direction: Vector3) -> Vector2:
	if faces.is_empty():
		return Vector2(INF, -INF)
	var dotted := (Transform3D(Basis(direction, direction, direction).transposed(), Vector3.ZERO) * faces).to_byte_array().to_float32_array()
	dotted.sort()
	return Vector2(dotted[0], dotted[dotted.size() - 1])


## Every triangle corner of the meshes under [param node], in [param space]: what gs-weapon's `IronSight.faces_of` returns, the same corners in
## the same order and the same floats, gathered natively. Each surface's corners are moved in one transform and expanded through the index
## by [method SurfaceTool.deindex], where the script walk appended every index one at a time (most of a 60-145 ms sight fit for a high-poly
## rifle). Not [method Mesh.get_faces]: its TriangleMesh snaps every corner to 0.1 mm and builds a BVH the first time.
static func faces_of(node: Node, space: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var stack: Array[Node] = [node]  # perf-lint: allow alloc once per weapon fit, at equip or prewarm
	var tool := SurfaceTool.new()
	var only := []  # perf-lint: allow alloc once per weapon fit, reused for every surface
	only.resize(Mesh.ARRAY_MAX)
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var to_space := Transform3D.IDENTITY
		var walk: Node = mi
		while walk != null and walk != space:
			if walk is Node3D:
				to_space = (walk as Node3D).transform * to_space
			walk = walk.get_parent()
		var mesh := mi.mesh
		for s in mesh.get_surface_count():
			if not _is_triangles(mesh, s):
				continue
			var arrays := mesh.surface_get_arrays(s)
			if arrays.size() <= Mesh.ARRAY_INDEX:
				continue
			var moved := to_space * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if index.is_empty():
				out.append_array(moved.slice(0, moved.size() / 3 * 3))
				continue
			only[Mesh.ARRAY_VERTEX] = moved
			only[Mesh.ARRAY_INDEX] = index.slice(0, index.size() / 3 * 3)
			tool.create_from_arrays(only, Mesh.PRIMITIVE_TRIANGLES)
			tool.deindex()
			out.append_array(tool.commit_to_arrays()[Mesh.ARRAY_VERTEX])
	return out


## The surfaces gs-weapon's `IronSight.faces_of` reads: triangle lists (and any primitive mesh but points).
static func _is_triangles(mesh: Mesh, s: int) -> bool:
	if mesh is ArrayMesh:
		return (mesh as ArrayMesh).surface_get_primitive_type(s) == Mesh.PRIMITIVE_TRIANGLES
	return not mesh is PointMesh
