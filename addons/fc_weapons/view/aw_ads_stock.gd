extends RefCounted
## Splits a gun's stock off its body mesh so the aim can fade it out: a stock modelled in one piece with the receiver
## filled the lower view at the sights (the LMG's butt plate), and the eye cannot move back past it (the selftest keeps
## the stock 0.1 m ahead of the eye). The split shares the vertices and only deals the triangles into two index lists,
## so at the hip the two meshes draw exactly what the one did.

const NODE_NAME := "ads_stock"

## The split meshes by source mesh and cut, so a second view of the same gun does not walk its triangles again.
static var _cache: Dictionary = {}


## Makes the `ads_stock` sibling of the mesh named `cut["node"]` holding the triangles behind `cut["z"]` (model metres,
## the stock is toward +z), and leaves the rest on the original. Returns the stock node; null when the cut does not apply.
## Calling it again returns the node it made.
static func split(root: Node, cut: Dictionary) -> MeshInstance3D:
	if root == null or cut.is_empty():
		return null
	var made := root.find_child(NODE_NAME, true, false) as MeshInstance3D
	if made != null:
		return made
	var src := root.find_child(String(cut.get("node", "body")), true, false) as MeshInstance3D
	if src == null or src.mesh == null:
		return null
	var z := float(cut.get("z", 0.0))
	var key := "%d:%s" % [src.mesh.get_instance_id(), z]
	if not _cache.has(key):
		_cache[key] = _deal(src.mesh, z)
	var pair: Array = _cache[key]
	if pair[1] == null:
		return null
	var stock := MeshInstance3D.new()
	stock.name = NODE_NAME
	stock.mesh = pair[1]
	stock.layers = src.layers
	stock.cast_shadow = src.cast_shadow
	stock.material_override = src.material_override
	for s in mini(src.mesh.get_surface_count(), pair[1].get_surface_count()):
		var own := src.get_surface_override_material(s)
		if own != null:
			stock.set_surface_override_material(s, own)
	src.mesh = pair[0]
	src.add_child(stock)
	return stock


## [front mesh, stock mesh] of [param mesh]; the stock is null when no triangle lies behind [param z].
static func _deal(mesh: Mesh, z: float) -> Array:
	var front := ArrayMesh.new()
	var back := ArrayMesh.new()
	var any_back := false
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if index.is_empty():
			index.resize(verts.size())
			for i in verts.size():
				index[i] = i
		var keep := PackedInt32Array()
		var cut := PackedInt32Array()
		for t in range(0, index.size() - 2, 3):
			var centre := (verts[index[t]].z + verts[index[t + 1]].z + verts[index[t + 2]].z) / 3.0
			var into := cut if centre > z else keep
			into.append(index[t])
			into.append(index[t + 1])
			into.append(index[t + 2])
		any_back = any_back or not cut.is_empty()
		_add_surface(front, mesh, s, arrays, keep)
		_add_surface(back, mesh, s, arrays, cut)
	return [front, back if any_back else null]


static func _add_surface(into: ArrayMesh, from: Mesh, s: int, arrays: Array, index: PackedInt32Array) -> void:
	# A surface with no triangle here keeps its place with one degenerate triangle, so the instance's surface overrides still line up.
	if index.is_empty():
		index = PackedInt32Array([0, 0, 0])
	var own := arrays.duplicate()
	own[Mesh.ARRAY_INDEX] = index
	into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, own)
	into.surface_set_material(into.get_surface_count() - 1, from.surface_get_material(s))
