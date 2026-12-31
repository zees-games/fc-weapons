extends RefCounted

## The knife's fist section (FC knife judge D2); split out of aw_selftest.gd for file size.
## Reports through the suite's `_check`, inside the section that calls it.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func _collect_vertices(node: Node, at: Transform3D, into: Array[PackedVector3Array]) -> void:
	var here := at
	if node is Node3D:
		here = at * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).visible and (node as MeshInstance3D).mesh != null:
		var mesh := (node as MeshInstance3D).mesh
		for s in mesh.get_surface_count():
			var vertices: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			into.append(here * vertices)
	for child in node.get_children():
		_collect_vertices(child, here, into)


## Every surface's vertices under [param node], in the root's space.
static func _collect_vertices(node: Node, at: Transform3D, points: Array[PackedVector3Array]) -> void:
	var here := at * (node as Node3D).transform if node is Node3D else at
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mesh := (node as MeshInstance3D).mesh
		for s in mesh.get_surface_count():
			points.append(here * (mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	for child in node.get_children():
		_collect_vertices(child, here, points)


## The knife's fist closes round its handle (FC knife judge D2: the fist sat on the guard, a hand's width up from an
## origin that is mid-handle, closed round the model's +Y while the handle rakes 30 degrees, and the handle stuck out of
## its bottom). Measured from the mesh: the centres of a slab at the butt and one under the guard give the handle's line.
func run() -> void:
	var row := AwWeaponArt.row_of(&"knife")
	var node := AwModelCache.instantiate(str(row["model"]))
	suite._check("the knife model loads", node != null)
	if node == null:
		return
	var points: Array[PackedVector3Array] = []
	_collect_vertices(node, Transform3D.IDENTITY, points)
	node.free()
	var lo := Vector3.ZERO
	var hi := Vector3.ZERO
	var n_lo := 0
	var n_hi := 0
	for vs in points:
		for p in vs:
			if p.y < -0.06:
				lo += p
				n_lo += 1
			elif p.y > -0.03 and p.y < 0.0:
				hi += p
				n_hi += 1
	lo /= maxf(n_lo, 1)
	hi /= maxf(n_hi, 1)
	var line := (hi - lo).normalized()
	var axis: Vector3 = (row.get("hand_axis", Vector3.ZERO) as Vector3).normalized()
	var off := rad_to_deg(axis.angle_to(line))
	suite._check("the knife's hand axis runs along its handle (%.1f deg off the mesh's)" % off, n_lo > 0 and n_hi > 0 and off < 6.0)
	var socket: Vector3 = row.get("grip_socket", Vector3.INF)
	var t := (socket - lo).dot(line)
	var miss := (socket - lo - line * t).length()
	suite._check("its grip socket is on the handle's line, between butt and guard (%.3f m off, %.3f m up)" % [miss, t], miss < 0.01 and t > 0.0 and t < 0.1)
	var art := AwWeaponVisual.new()
	AwArtDress.apply(art, row)
	suite._check("dressed, the knife keeps its socket and axis (melee rows skip the gun sockets)", art.grip_socket.is_equal_approx(socket) and art.hand_axis.is_equal_approx(row["hand_axis"]))
