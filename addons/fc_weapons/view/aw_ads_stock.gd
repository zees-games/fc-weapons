extends RefCounted
## Splits a gun's stock off its body mesh so the aim can fade it out (at the sights it fills the lower view); vertices are shared, triangles dealt in two.
## Cut keys: `clip` cuts on the plane and closes the end with a machined plate (`tube`: an open dark tube, only for a launcher's breech, on a gun it reads as a muzzle);
## `past` lets the aimed eye stand where the stock was; `also` cuts further meshes there; `grip` [y, z] keeps what lies below y and ahead of z whole in the hand; `drop` y fades what lies below it too, wherever it is along the gun (a grip that is part of the body mesh).

const CutEnd := preload("res://addons/fc_weapons/view/aw_cut_end.gd")
const NODE_NAME := "ads_stock"
## A launcher tube's end, rings from the outline inward: share of the outline's radius, depth (share of [constant BORE]), colour.
const CAP_RINGS: Array[Array] = [
	[1.0, 0.0, Color(0.42, 0.42, 0.43)], [0.86, 0.0, Color(0.42, 0.42, 0.43)],
	[0.84, 0.0333, Color(0.3, 0.3, 0.31)], [0.8, 1.0, Color(0.07, 0.07, 0.075)],
]

## A tube's depth, model metres.
const BORE := 0.12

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
	var stock := _split_one(root, String(cut.get("node", "body")), cut)
	if stock == null:
		return null
	for other: String in cut.get("also", []):
		var part := _split_one(root, other, cut)
		if part != null:
			var src := part.get_parent() as MeshInstance3D
			var under := _under(root, stock).affine_inverse() * _under(root, src)
			src.remove_child(part)
			part.name = NODE_NAME + "_" + other
			stock.add_child(part)
			part.transform = under
			_follow(src, part)
			src.visibility_changed.connect(_follow.bind(src, part))
	_take_socket(root, stock)
	return stock


## Shows [param part], cut off [param src], only while [param src] is shown: a fitted stock hides the gun's own.
static func _follow(src: Node3D, part: Node3D) -> void:
	part.visible = src.visible


## Moves the stock mount under [param stock], so a fitted stock fades out with what it stands in for.
static func _take_socket(root: Node, stock: Node3D) -> void:
	var socket := root.find_child("socket_stock", true, false) as Node3D
	if socket == null:
		return
	var under := _under(root, stock).affine_inverse() * _under(root, socket)
	socket.get_parent().remove_child(socket)
	stock.add_child(socket)
	socket.transform = under


## [param node]'s transform in [param root]'s space; neither need be in the tree.
static func _under(root: Node, node: Node3D) -> Transform3D:
	var xf := node.transform
	var up := node.get_parent()
	while up != null and up != root:
		if up is Node3D:
			xf = (up as Node3D).transform * xf
		up = up.get_parent()
	return xf


## The stock of the one mesh [param node_name], made as its child; null when nothing of it lies behind the plane.
static func _split_one(root: Node, node_name: String, cut: Dictionary) -> MeshInstance3D:
	var src := root.find_child(node_name, true, false) as MeshInstance3D
	if src == null or src.mesh == null:
		return null
	var z := float(cut.get("z", 0.0))
	var clip := bool(cut.get("clip", false))
	var grip: Array = cut.get("grip", [-INF, -INF])
	var tube := bool(cut.get("tube", false))
	var drop := float(cut.get("drop", -INF))
	var key := "%d:%s:%s:%s:%s:%s" % [src.mesh.get_instance_id(), z, clip, grip, tube, drop]
	if not _cache.has(key):
		_cache[key] = _deal(src.mesh, z, clip, float(grip[0]), float(grip[1]), tube, drop)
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


## [front mesh, stock mesh] of [param mesh]; the stock is null when no triangle lies behind [param z]. What is below [param grip_y] and ahead of
## [param grip_z] stays on the front; what is below [param drop] does not.
static func _deal(mesh: Mesh, z: float, clip: bool, grip_y: float, grip_z: float, tube: bool, drop: float) -> Array:
	var front := ArrayMesh.new()
	var back := ArrayMesh.new()
	var any_back := false
	var rim := PackedVector2Array()
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = PackedInt32Array() if arrays[Mesh.ARRAY_INDEX] == null else arrays[Mesh.ARRAY_INDEX]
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
			var centre := (verts[index[t]] + verts[index[t + 1]] + verts[index[t + 2]]) / 3.0
			var held := centre.y < grip_y and centre.z < grip_z
			var into := cut if (centre.z > z and not held) or centre.y < drop else keep
			into.append(index[t])
			into.append(index[t + 1])
			into.append(index[t + 2])
		any_back = any_back or not cut.is_empty()
		_add_surface(front, mesh, s, arrays, keep)
		_add_surface(back, mesh, s, arrays, cut)
	if any_back and tube and rim.size() > 2:
		_add_tube(front, rim, z)
	elif any_back and not rim.is_empty():
		CutEnd.add(front, rim, z, grip_y)
	return [front, back if any_back else null]


## [param index] with every triangle that crosses [param z] cut into pieces on either side of it; the new corners are appended to
## [param arrays] and each triangle's edge on the plane, a pair of points, to [param rim].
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
		var edge := PackedVector2Array()
		var before := false
		for k in 3:
			var a := index[t + k]
			var b := index[t + (k + 1) % 3]
			var da := verts[a].z - z
			var db := verts[b].z - z
			before = before or da < 0.0
			if da == 0.0:
				edge.append(Vector2(verts[a].x, verts[a].y))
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
				var p := verts[a].lerp(verts[b], da / (da - db))
				edge.append(Vector2(p.x, p.y))
		# An edge lying in the plane belongs to the triangle ahead of it, so it is not counted twice.
		if edge.size() == 2 and before:
			rim.append_array(edge)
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
	return out


## Closes a launcher tube over the outline of [param rim], as the front mesh's last surface: a rim and the bore inside it. The bore is as wide
## on one side as on the other, so a knob on one side of the outline does not push the tube out through the wall ahead of it.
static func _add_tube(front: ArrayMesh, rim: PackedVector2Array, z: float) -> void:
	var hull := Geometry2D.convex_hull(rim)
	var sides := hull.size() - 1
	var middle := Vector2.ZERO
	for k in sides:
		middle += hull[k] / sides
	var least := INF
	var most := -INF
	for p in hull:
		least = minf(least, p.x)
		most = maxf(most, p.x)
	var half := minf(-least, most) if least < 0.0 and most > 0.0 else INF
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	for ring: Array in CAP_RINGS:
		for k in sides:
			var p := middle.lerp(hull[k], float(ring[0]))
			var depth := float(ring[1]) * BORE
			var x := clampf(p.x, -half * float(ring[0]), half * float(ring[0])) if depth > 0.0 else p.x
			points.append(Vector3(x, p.y, z - depth))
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
