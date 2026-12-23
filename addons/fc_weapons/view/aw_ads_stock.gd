extends RefCounted
## Splits a gun's stock off its body mesh so the aim can fade it out: a one-piece stock and receiver fills the lower view
## at the sights, and the eye cannot move back past it (the selftest keeps the stock 0.1 m ahead). The split shares
## vertices and deals triangles into two index lists, so at the hip the two meshes draw exactly what the one did.
## A cut's further keys: `clip` cuts the triangles that cross the plane exactly on it and closes the front part's end as a tube's:
## a steel rim around a dark bore (long triangles dealt whole leave a torn end), and `past` lets the aimed eye stand where the faded part was
## (a shoulder tube that reaches behind the cheek).

const NODE_NAME := "ads_stock"
## The closed end's rings from the outline inward: share of the outline's radius, depth into the tube (model metres), colour.
const CAP_RINGS: Array[Array] = [
	[1.0, 0.0, Color(0.42, 0.42, 0.43)], [0.86, 0.0, Color(0.42, 0.42, 0.43)],
	[0.84, 0.004, Color(0.3, 0.3, 0.31)], [0.8, 0.12, Color(0.07, 0.07, 0.075)],
]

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
	var clip := bool(cut.get("clip", false))
	var key := "%d:%s:%s" % [src.mesh.get_instance_id(), z, clip]
	if not _cache.has(key):
		_cache[key] = _deal(src.mesh, z, clip)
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


## The gun's back end as the aimed eye meets it: [param back], or the cut plane when the eye may stand past it.
static func aimed_back(back: Vector3, cut: Dictionary) -> Vector3:
	return Vector3(back.x, back.y, minf(back.z, float(cut.get("z", 0.0)))) if cut.has("past") else back


## [front mesh, stock mesh] of [param mesh]; the stock is null when no triangle lies behind [param z].
static func _deal(mesh: Mesh, z: float, clip: bool) -> Array:
	var front := ArrayMesh.new()
	var back := ArrayMesh.new()
	var any_back := false
	var rim := PackedVector2Array()
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if index.is_empty():
			index.resize(verts.size())
			for i in verts.size():
				index[i] = i
		if clip:
			index = _clip(arrays, index, z, rim)
			verts = arrays[Mesh.ARRAY_VERTEX]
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
	if any_back and rim.size() > 2:
		_add_cap(front, rim, z)
	return [front, back if any_back else null]


## [param index] with every triangle that crosses [param z] cut into pieces on either side of it; the new corners are appended to
## [param arrays] and their places on the plane to [param rim].
static func _clip(arrays: Array, index: PackedInt32Array, z: float, rim: PackedVector2Array) -> PackedInt32Array:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var count := verts.size()
	var from := PackedInt32Array()
	var to := PackedInt32Array()
	var at := PackedFloat32Array()
	var out := PackedInt32Array()
	for t in range(0, index.size() - 2, 3):
		var ahead := PackedInt32Array()
		var behind := PackedInt32Array()
		for k in 3:
			var a := index[t + k]
			var b := index[t + (k + 1) % 3]
			var da := verts[a].z - z
			var db := verts[b].z - z
			if da <= 0.0:
				ahead.append(a)
			if da >= 0.0:
				behind.append(a)
			if da * db < 0.0:
				var corner := count + from.size()
				from.append(a)
				to.append(b)
				at.append(da / (da - db))
				ahead.append(corner)
				behind.append(corner)
		for part: PackedInt32Array in [ahead, behind]:
			for k in range(1, part.size() - 1):
				out.append_array(PackedInt32Array([part[0], part[k], part[k + 1]]))
	for slot in arrays.size():
		if arrays[slot] == null or slot == Mesh.ARRAY_INDEX:
			continue
		if slot > Mesh.ARRAY_TEX_UV2:
			arrays[slot] = null
			continue
		var channel: Variant = arrays[slot]
		var width: int = channel.size() / count
		for i in from.size():
			for w in width:
				channel.append(lerp(channel[from[i] * width + w], channel[to[i] * width + w], at[i]))
		arrays[slot] = channel
	verts = arrays[Mesh.ARRAY_VERTEX]
	for i in range(count, verts.size()):
		rim.append(Vector2(verts[i].x, verts[i].y))
	return out


## Closes the cut end over the outline of [param rim], as the front mesh's last surface: a rim and the bore inside it.
static func _add_cap(front: ArrayMesh, rim: PackedVector2Array, z: float) -> void:
	var hull := Geometry2D.convex_hull(rim)
	var sides := hull.size() - 1
	var middle := Vector2.ZERO
	for k in sides:
		middle += hull[k] / sides
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	for ring: Array in CAP_RINGS:
		for k in sides:
			var p := middle.lerp(hull[k], float(ring[0]))
			points.append(Vector3(p.x, p.y, z - float(ring[1])))
			normals.append(Vector3.BACK)
			colours.append(ring[2])
	var index := PackedInt32Array()
	for r in CAP_RINGS.size() - 1:
		for k in sides:
			var a := r * sides + k
			var b := r * sides + (k + 1) % sides
			index.append_array(PackedInt32Array([a, a + sides, b, b, a + sides, b + sides]))
	var floor_at := (CAP_RINGS.size() - 1) * sides
	for k in range(1, sides - 1):
		index.append_array(PackedInt32Array([floor_at, floor_at + k + 1, floor_at + k]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = index
	front.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var dark := StandardMaterial3D.new()
	dark.resource_name = "ads_cap"
	dark.vertex_color_use_as_albedo = true
	dark.vertex_color_is_srgb = true
	dark.roughness = 0.8
	dark.metallic_specular = 0.2
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	front.surface_set_material(front.get_surface_count() - 1, dark)


static func _add_surface(into: ArrayMesh, from: Mesh, s: int, arrays: Array, index: PackedInt32Array) -> void:
	# A surface with no triangle here keeps its place with one degenerate triangle, so the instance's surface overrides still line up.
	if index.is_empty():
		index = PackedInt32Array([0, 0, 0])
	var own := arrays.duplicate()
	own[Mesh.ARRAY_INDEX] = index
	into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, own)
	into.surface_set_material(into.get_surface_count() - 1, from.surface_get_material(s))
