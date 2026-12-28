extends RefCounted

## One split of a gun's meshes into rest and magazine (aw_mag_carve.gd's carve) that can stop and resume in a later frame:
## [method step] works for a time budget, [method run] goes through at once, same code and same halves. A stepped prewarm
## spreads the 47-103 ms call over frames. No `class_name`: preloaded by path.

## Work between looks at the clock, in loop turns: a turn is about a microsecond, so the budget is overrun little.
const CHECK_EVERY := 256
const NO_LIMIT := 1 << 62

signal _resume

## The cache key the split is for (aw_mag_carve.gd's key_of).
var key := ""
## mesh path (from the weapon) -> [rest ArrayMesh, magazine ArrayMesh, magazine triangle count]; a mesh with nothing in
## the box is left out. Whole once [method step] reports done.
var entry: Dictionary = {}

var _paths := PackedStringArray()
var _meshes: Array[Mesh] = []
var _xfs: Array[Transform3D] = []
var _box: AABB
var _whole := false
var _deadline := NO_LIMIT
var _turns := 0
var _begun := false
var _finished := false


## [param meshes] are the gun's mesh nodes under [param weapon]; [param box] is in the space [param to_space] takes
## [param space]'s own space to ([param space] is an ancestor of [param weapon]). With [param whole] only the parts that lie
## wholly in the box go (see [method _whole_parts]); without, every triangle whose middle does.
func _init(weapon: Node3D, space: Node3D, to_space: Transform3D, box: AABB, meshes: Array[MeshInstance3D], split_key: String, whole := false) -> void:
	key = split_key
	_whole = whole
	_box = box
	for mi in meshes:
		if mi.mesh == null or mi.get_meta(&"carved", false):
			continue
		_paths.append(str(weapon.get_path_to(mi)))
		_meshes.append(mi.mesh)
		_xfs.append(to_space * _relative(mi, space))


static func _relative(node: Node3D, space: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var walk: Node = node
	while walk != null and walk != space:
		if walk is Node3D:
			t = (walk as Node3D).transform * t
		walk = walk.get_parent()
	return t


## The whole split now.
func run() -> Dictionary:
	_deadline = NO_LIMIT
	_begun = true
	_work()
	return entry


## Works for [param budget_usec] more microseconds (a little over at most); true once the split is done.
func step(budget_usec: int) -> bool:
	_deadline = Time.get_ticks_usec() + budget_usec
	if _finished:
		return true
	if not _begun:
		_begun = true
		_work()
	else:
		_resume.emit()
	return _finished


## Waits for the next [method step] when the budget is spent. Asked every [constant CHECK_EVERY] turns of a loop.
func _pause() -> void:
	_turns = 0
	if _deadline != NO_LIMIT and Time.get_ticks_usec() >= _deadline:
		await _resume


func _work() -> void:
	for m in _meshes.size():
		var pair: Array = await _split(_meshes[m], _xfs[m], _box)
		if not pair.is_empty():
			entry[_paths[m]] = pair
	_finished = true


## [rest mesh, magazine mesh, magazine triangle count], or empty when nothing of [param mesh] is in the box.
func _split(mesh: Mesh, xf: Transform3D, box: AABB) -> Array:
	var rest := ArrayMesh.new()
	var mag := ArrayMesh.new()
	var total := 0
	# The carved triangles' corners and UVs, to close the opening where they were welded to the gun, and the surface
	# holding most of them, whose material closes it.
	var rim := PackedVector3Array()
	var rim_uv := PackedVector2Array()
	var most_at := -1
	var most := 0
	var inside: Array[PackedByteArray] = []
	if _whole:
		inside = await _whole_parts(mesh, xf, box)
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: Variant = arrays[Mesh.ARRAY_INDEX]
		var idx := PackedInt32Array()
		if index is PackedInt32Array and not (index as PackedInt32Array).is_empty():
			idx = index
		else:
			idx.resize(verts.size())
			for i in verts.size():
				idx[i] = i
		var keep := PackedInt32Array()
		var take := PackedInt32Array()
		for i in range(0, idx.size() - 2, 3):
			_turns += 1
			if _turns >= CHECK_EVERY:
				await _pause()
			var goes: bool
			if _whole:
				goes = inside[s][idx[i]] == 1
			else:
				goes = box.has_point(xf * ((verts[idx[i]] + verts[idx[i + 1]] + verts[idx[i + 2]]) / 3.0))
			if goes:
				take.append(idx[i])
				take.append(idx[i + 1])
				take.append(idx[i + 2])
			else:
				keep.append(idx[i])
				keep.append(idx[i + 1])
				keep.append(idx[i + 2])
		total += take.size() / 3
		await _add_surface(rest, mesh, s, arrays, keep)
		await _add_surface(mag, mesh, s, arrays, take)
		var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
		for v in take:
			rim.append(verts[v])
			rim_uv.append((uvs as PackedVector2Array)[v] if uvs is PackedVector2Array else Vector2.ZERO)
		if take.size() > most:
			most = take.size()
			most_at = s
	if total == 0:
		return []
	# A whole part was never welded to the gun, so nothing was opened.
	if most_at >= 0 and not _whole:
		await _add_cap(mag, mesh.surface_get_material(most_at), rim, rim_uv)
	return [rest, mag, total]


## For each surface of [param mesh], 1 for every vertex of a part (triangles joined by a shared corner position, across
## surfaces) that lies wholly in [param box]. A part that reaches out of it is the gun's, however much of it is inside:
## taken by the triangle, the marksman's magazine left with a slab of the stock around it and a hole behind it.
func _whole_parts(mesh: Mesh, xf: Transform3D, box: AABB) -> Array[PackedByteArray]:
	var weld := Vector3.ONE * 0.00001
	var out: Array[PackedByteArray] = []
	var corner_of: Array[PackedInt32Array] = []
	var ids := {}
	# Union-find over the corners inside the box; 0 stands for the gun, which whatever reaches out of the box joins.
	var up := PackedInt32Array([0])
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var corner := PackedInt32Array()
		corner.resize(verts.size())
		for i in verts.size():
			_turns += 1
			if _turns >= CHECK_EVERY:
				await _pause()
			if not box.has_point(xf * verts[i]):
				continue
			var at := verts[i].snapped(weld)
			var id: int = ids.get(at, 0)
			if id == 0:
				id = up.size()
				ids[at] = id
				up.append(id)
			corner[i] = id
		var idx := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
			idx = arrays[Mesh.ARRAY_INDEX]
		var count := idx.size() if not idx.is_empty() else verts.size()
		for i in range(0, count - 2, 3):
			_turns += 1
			if _turns >= CHECK_EVERY:
				await _pause()
			var a := corner[idx[i] if not idx.is_empty() else i]
			for k in [1, 2]:
				var b := corner[idx[i + k] if not idx.is_empty() else i + k]
				if a == b:
					continue
				# The lower number is the root, so the gun's 0 always wins.
				var ra := _root(up, a)
				var rb := _root(up, b)
				up[maxi(ra, rb)] = mini(ra, rb)
		corner_of.append(corner)
	for corner in corner_of:
		var flags := PackedByteArray()
		flags.resize(corner.size())
		for i in corner.size():
			_turns += 1
			if _turns >= CHECK_EVERY:
				await _pause()
			flags[i] = 1 if corner[i] > 0 and _root(up, corner[i]) > 0 else 0
		out.append(flags)
	return out


static func _root(up: PackedInt32Array, id: int) -> int:
	while up[id] != id:
		id = up[id]
	return id


## Closes the opening of a carved magazine, which was welded to the gun there and so has no faces across it. [param tris] are the carved
## triangles' corners, three a triangle, with [param uvs]; the edges only one triangle uses (welded by position) are the opening,
## chained into loops and each filled as a fan from its middle. Seated, it lies inside the gun.
func _add_cap(into: ArrayMesh, material: Material, tris: PackedVector3Array, uvs: PackedVector2Array) -> void:
	var open: Array = await _open_edges(tris, uvs)
	var next: Dictionary = open[0]
	var uv_at: Dictionary = open[1]
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tex := PackedVector2Array()
	var seen := {}
	for start: Vector3 in next:
		if seen.has(start):
			continue
		var loop: Array[Vector3] = await _loop_from(start, next, seen)
		if loop.size() < 3:
			continue
		var mid := Vector3.ZERO
		var mid_uv := Vector2.ZERO
		for p in loop:
			mid += p
			mid_uv += uv_at[p]
		mid /= loop.size()
		mid_uv /= loop.size()
		# Both windings, each lit from its own face: which side looks out depends on how the loop happened to run.
		for side: float in [1.0, -1.0]:
			for i in loop.size():
				var a := loop[i]
				var b := loop[(i + 1) % loop.size()]
				if side < 0.0:
					var swap := a
					a = b
					b = swap
				verts.append_array(PackedVector3Array([mid, a, b]))
				var face := Plane(mid, a, b).normal
				normals.append_array(PackedVector3Array([face, face, face]))
				tex.append_array(PackedVector2Array([mid_uv, uv_at[a], uv_at[b]]))
	if verts.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = tex
	into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	into.surface_set_material(into.get_surface_count() - 1, material)


## [welded corner -> the corners it shares an open edge with, welded corner -> its UV]: the open edges are those of
## [param tris] only one triangle uses.
func _open_edges(tris: PackedVector3Array, uvs: PackedVector2Array) -> Array:
	var weld := Vector3.ONE * 0.0001
	var uses := {}
	var uv_at := {}
	for t in range(0, tris.size() - 2, 3):
		_turns += 1
		if _turns >= CHECK_EVERY:
			await _pause()
		for k in 3:
			var a := tris[t + k].snapped(weld)
			var b := tris[t + (k + 1) % 3].snapped(weld)
			uv_at[a] = uvs[t + k]
			var edge := [a, b] if a < b else [b, a]
			uses[edge] = int(uses.get(edge, 0)) + 1
	var next := {}
	for edge: Array in uses:
		_turns += 1
		if _turns >= CHECK_EVERY:
			await _pause()
		if uses[edge] != 1:
			continue
		for e in 2:
			if not next.has(edge[e]):
				next[edge[e]] = []
			(next[edge[e]] as Array).append(edge[1 - e])
	return [next, uv_at]


## The open corners chained from [param start] until no unseen neighbour is left; marks them in [param seen].
func _loop_from(start: Vector3, next: Dictionary, seen: Dictionary) -> Array[Vector3]:
	var loop: Array[Vector3] = [start]
	seen[start] = true
	var at := start
	while true:
		_turns += 1
		if _turns >= CHECK_EVERY:
			await _pause()
		var step_to: Variant = null
		for n: Vector3 in next[at]:
			if not seen.has(n):
				step_to = n
				break
		if step_to == null:
			break
		at = step_to
		seen[at] = true
		loop.append(at)
	return loop


## Leaves out the custom arrays (a model's third UV set and up): adding them needs format flags, and no gun shader reads them.
func _add_surface(into: ArrayMesh, from: Mesh, s: int, arrays: Array, idx: PackedInt32Array) -> void:
	if idx.is_empty():
		# Nothing of this material here; the slot is not needed, a mesh with no surface for it draws the same.
		return
	# Only the vertices these triangles use, so each half has its own bounds and no dead vertices.
	var remap := {}
	var order := PackedInt32Array()
	var fresh := PackedInt32Array()
	fresh.resize(idx.size())
	for i in idx.size():
		_turns += 1
		if _turns >= CHECK_EVERY:
			await _pause()
		var v: int = idx[i]
		if not remap.has(v):
			remap[v] = order.size()
			order.append(v)
		fresh[i] = remap[v]
	var out := arrays.duplicate()
	for k in out.size():
		if k == Mesh.ARRAY_INDEX or out[k] == null:
			continue
		out[k] = null if k >= Mesh.ARRAY_CUSTOM0 and k <= Mesh.ARRAY_CUSTOM3 else await _pick(out[k], order, k)
	out[Mesh.ARRAY_INDEX] = fresh
	into.add_surface_from_arrays(from.surface_get_primitive_type(s), out)
	into.surface_set_material(into.get_surface_count() - 1, from.surface_get_material(s))


## The entries of one vertex array at [param order]; per-vertex arrays only (tangents and bone weights have several floats a vertex).
func _pick(arr: Variant, order: PackedInt32Array, kind: int) -> Variant:
	var size: int = int(arr.size())
	if size == 0:
		return arr
	var per := 1
	if kind == Mesh.ARRAY_TANGENT:
		per = 4
	elif kind == Mesh.ARRAY_BONES or kind == Mesh.ARRAY_WEIGHTS:
		per = 4 if size % 4 == 0 else 8
	var out: Variant = arr.duplicate()
	out.resize(order.size() * per)
	for i in order.size():
		_turns += 1
		if _turns >= CHECK_EVERY:
			await _pause()
		for j in per:
			out[i * per + j] = arr[order[i] * per + j]
	return out
