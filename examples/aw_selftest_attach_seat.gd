extends RefCounted

## How far a fitted or moving part sits off its gun: the shortest distance from the part's bounds to the gun's other shown
## faces, in gun space (faces, not vertices: a long low-poly barrel has none along it). Catches floating sights and adrift
## bolts. Used by aw_selftest_attach_visible.gd and aw_selftest_cycle.gd.

const Dress := preload("res://addons/fc_weapons/view/aw_attachment_dress.gd")

## A part further than this (metres, model space) from every other face of its gun hangs in the air.
const SEAT_GAP := 0.012


## Empty when [param part] touches [param weapon]'s other meshes; else how far off it is and where.
static func off_gun(weapon: Node3D, part: Node3D) -> String:
	var box: AABB = Dress._bounds(part, weapon)
	var to := gap_to(weapon, box, part)
	if to.length() <= SEAT_GAP:
		return ""
	return "%.3f m off the gun (nearest gun face point %s from the part's bounds %s..%s)" % [to.length(), to, box.position, box.end]


## Empty when every loose piece of [param part]'s models reaches [param weapon], by itself or through other pieces of the part;
## else the pieces that hang in the air (off_gun only asks whether the part's bounds as a whole reach the gun). A reticle floats
## in its glass by design and is left out.
static func loose(weapon: Node3D, part: Node3D) -> String:
	var bits: Array = []
	for node in part.get_children():
		var mesh := node as MeshInstance3D
		if mesh == null or mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		for surface in mesh.mesh.get_surface_count():
			var mat := mesh.get_active_material(surface)
			if mat != null and mat.resource_name.to_lower().begins_with("reticle"):
				continue
			for tris in pieces(mesh, surface):
				bits.append([mesh, tris, piece_box(mesh, tris, weapon, surface), surface])
	var of := joined(bits, weapon)
	var seated := {}
	for k in bits.size():
		if not seated.has(of[k]) and gap_to(weapon, bits[k][2], part).length() <= SEAT_GAP:
			seated[of[k]] = true
	var adrift: Array[String] = []
	for k in bits.size():
		if not seated.has(of[k]):
			var box: AABB = bits[k][2]
			adrift.append("%s at %s size %s" % [(bits[k][0] as MeshInstance3D).name, box.get_center(), box.size])
	if adrift.is_empty():
		return ""
	return "%d of %d pieces adrift: %s" % [adrift.size(), bits.size(), "; ".join(adrift.slice(0, 3))]


## The offset from [param box] (in [param weapon]'s space) to the nearest face of the gun's shown meshes, leaving out fitted
## attachments, meshes under [param skip], and the triangles [param own_tris] (first index of each) of [param own]'s surface 0;
## zero when touching, INF when there is nothing.
static func gap_to(weapon: Node3D, box: AABB, skip: Node3D = null, own: MeshInstance3D = null, own_tris: Dictionary = {}) -> Vector3:
	var gap := INF
	var to := Vector3(INF, INF, INF)
	for mesh: MeshInstance3D in weapon.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.is_visible_in_tree() or _fitted(mesh):
			continue
		if skip != null and (mesh == skip or skip.is_ancestor_of(mesh)):
			continue
		var xf := _to(mesh, weapon)
		if not (xf * mesh.get_aabb()).grow(gap if gap < INF else 10.0).intersects(box):
			continue
		for s in mesh.mesh.get_surface_count():
			var arrays := mesh.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var index := _index_of(arrays)
			var mine := mesh == own and s == 0
			for t in range(0, index.size() - 2, 3):
				if mine and own_tris.has(t):
					continue
				var d := _tri_gap(xf * verts[index[t]], xf * verts[index[t + 1]], xf * verts[index[t + 2]], box, gap)
				if d.length() < gap:
					gap = d.length()
					to = d
					if gap == 0.0:
						return to
	return to


## The loose pieces of one [param surface] of [param mesh]: triangles joined through shared corner positions, each piece a set of the first
## index of its triangles.
static func pieces(mesh: MeshInstance3D, surface := 0) -> Array[Dictionary]:
	var arrays := mesh.mesh.surface_get_arrays(surface)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index := _index_of(arrays)
	var root := {}
	for t in range(0, index.size() - 2, 3):
		var a := _find(root, verts[index[t]].snappedf(0.00001))
		for k in [1, 2]:
			var b := _find(root, verts[index[t + k]].snappedf(0.00001))
			if b != a:
				root[b] = a
	var by_root := {}
	for t in range(0, index.size() - 2, 3):
		var r := _find(root, verts[index[t]].snappedf(0.00001))
		if not by_root.has(r):
			by_root[r] = {}
		(by_root[r] as Dictionary)[t] = true
	var out: Array[Dictionary] = []
	for r: Vector3 in by_root:
		out.append(by_root[r])
	return out


## [param tris]' bounds (first indices into [param surface] of [param mesh]) in [param space].
static func piece_box(mesh: MeshInstance3D, tris: Dictionary, space: Node3D, surface := 0) -> AABB:
	var arrays := mesh.mesh.surface_get_arrays(surface)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index := _index_of(arrays)
	var xf := _to(mesh, space)
	var box := AABB()
	var first := true
	for t: int in tris:
		for k in 3:
			var p := xf * verts[index[t + k]]
			box = AABB(p, Vector3.ZERO) if first else box.expand(p)
			first = false
	return box


## For each of [param bits] ([mesh, tris, box in [param space], surface = 0]) the index of the first bit it is joined to through bits whose
## faces come within SEAT_GAP of each other's bounds (both ways), so a handle on its bolt's stem counts as one bit with it.
static func joined(bits: Array, space: Node3D) -> PackedInt32Array:
	var root := PackedInt32Array()
	for k in bits.size():
		root.append(k)
	for a in bits.size():
		for b in range(a + 1, bits.size()):
			var apart := _root_of(root, a) != _root_of(root, b)
			var near_box: bool = apart and (bits[a][2] as AABB).grow(SEAT_GAP).intersects(bits[b][2])
			if near_box and _bit_gap(bits[a], bits[b][2], space) <= SEAT_GAP and _bit_gap(bits[b], bits[a][2], space) <= SEAT_GAP:
				var ra := _root_of(root, a)
				var rb := _root_of(root, b)
				root[maxi(ra, rb)] = mini(ra, rb)
	for k in bits.size():
		root[k] = _root_of(root, k)
	return root


static func _root_of(root: PackedInt32Array, k: int) -> int:
	while root[k] != k:
		k = root[k]
	return k


static func _bit_gap(bit: Array, box: AABB, space: Node3D) -> float:
	var mesh: MeshInstance3D = bit[0]
	var arrays := mesh.mesh.surface_get_arrays(bit[3] if bit.size() > 3 else 0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index := _index_of(arrays)
	var xf := _to(mesh, space)
	var best := INF
	for t: int in bit[1]:
		best = minf(best, _tri_gap(xf * verts[index[t]], xf * verts[index[t + 1]], xf * verts[index[t + 2]], box, SEAT_GAP).length())
		if best == 0.0:
			break
	return best


static func _index_of(arrays: Array) -> PackedInt32Array:
	if arrays[Mesh.ARRAY_INDEX] != null:
		return arrays[Mesh.ARRAY_INDEX]
	var flat := PackedInt32Array()
	flat.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	for i in flat.size():
		flat[i] = i
	return flat


static func _find(root: Dictionary, v: Vector3) -> Vector3:
	if not root.has(v):
		root[v] = v
	while root[v] != v:
		root[v] = root[root[v]]
		v = root[v]
	return v


## The shortest offset from [param box] to triangle a b c, sampled every few millimetres; skipped (INF) when the
## triangle's own bounds are further than [param within].
static func _tri_gap(a: Vector3, b: Vector3, c: Vector3, box: AABB, within: float) -> Vector3:
	var far := Vector3(INF, INF, INF)
	var tri := AABB(a, Vector3.ZERO).expand(b).expand(c)
	if not tri.grow(minf(within, 10.0)).intersects(box):
		return far
	var steps := clampi(ceili(maxf(maxf((b - a).length(), (c - a).length()), (c - b).length()) / 0.003), 1, 128)
	var best := far
	for i in steps + 1:
		for j in steps + 1 - i:
			var p := a + (b - a) * (float(i) / steps) + (c - a) * (float(j) / steps)
			var d := p - p.clamp(box.position, box.end)
			if d.length() < best.length():
				best = d
				if d == Vector3.ZERO:
					return best
	return best


static func _to(node: Node3D, space: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var up: Node = node
	while up != null and up != space:
		if up is Node3D:
			xf = (up as Node3D).transform * xf
		up = up.get_parent()
	return xf


static func _fitted(mesh: Node) -> bool:
	var up := mesh.get_parent()
	while up != null:
		if String(up.name).begins_with("socket_"):
			return true
		up = up.get_parent()
	return false
