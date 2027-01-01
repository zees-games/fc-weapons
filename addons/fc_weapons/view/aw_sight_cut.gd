extends RefCounted

## Cuts a see-through hole out of a view model's own meshes along the aim line: a cone from the aimed eye round the aim axis,
## ending short of the front post, so a solid rear sight, ring housing or optic box is looked through, not at.
## No `class_name`: preloaded by path, as aw_own_sight.gd is. Cut meshes are copies; the world model keeps the original.

const IronSight := preload("res://addons/gs_weapon/view/gs_weapon_iron_sight.gd")

## Meta on a cut copy: the mesh it was cut from, so a refit cuts the whole part again, not the last hole.
const SOURCE_META := &"aw_cut_source"
## The node holding what the hole took out of a part, a child of that part: the hip draws it, so the gun is whole there, and the aim
## fades it out (aw_view_model_scope.gd). Without it the shotgun's muzzle was a ring floating ahead of a barrel with no top.
const PLUG_NAME := &"sight_plug"

## Cuts made, by source mesh and cut: `{mesh, removed, near, far}`. Least recently used first; gs-sim fills it and keeps the order.
static var cache: Dictionary = {}
## How many cuts [member cache] keeps (0 keeps every one); the least recently used is dropped first. A cut mesh is a de-indexed copy of
## a whole gun part (several MB for a 40k-triangle rifle), and every fitting of every gun is a cut of its own.
static var cache_limit: int = 128
## The same cuts as plain arrays, keyed by the mesh's file path, holding no mesh, material or texture: a model let go
## ([method AwModelCache.trim]) and read again is put back from these instead of being cut again (115-330 ms a weapon).
static var geometry: Dictionary = {}
## The most cuts [member geometry] keeps, least recently used dropped first. 0 keeps every one.
static var geometry_limit: int = 512


## The cut for an aim hold [param aim] (the holder's transform at full aim): `{eye, axis, tan, stop, start}` in the holder's space.
## [param degrees] is the hole's angular radius; [param front] the front post (holder space) the hole stops short of, or null.
static func cone(aim: Transform3D, degrees: float, front: Variant = null) -> Dictionary:
	return GSSimRigHooks.sight_cone(aim, degrees, front, false)


## Gives every mesh under [param roots] the cut copy for [param cut] (from [method cone]) in [param space].
## Returns `{removed, near, far}`: triangles touched and the axial range of what was taken away (0 when nothing).
static func apply(roots: Array, space: Node3D, cut: Dictionary) -> Dictionary:
	return GSSimRigHooks.sight_apply(roots, space, cut, false)


## [param cut] stopped short of the first thing its axis meets in the front part of [param node] (past [param from] of its length
## along the axis): a front post the mesh reading missed. Unchanged when the axis meets nothing there.
static func short_of_front(cut: Dictionary, node: Node, space: Node3D, from: float = 0.55) -> Dictionary:
	return GSSimRigHooks.sight_front(cut, node, space, from)


## The mesh [param mesh] was cut from, or [param mesh] itself when it is no cut copy.
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func source_of(mesh: Mesh) -> Mesh:
	if mesh == null or not mesh.has_meta(SOURCE_META):
		return mesh
	var source: Variant = mesh.get_meta(SOURCE_META)
	return source as Mesh if source is Mesh else mesh


## Every plug under [param roots].
static func plugs(roots: Array) -> Array[MeshInstance3D]:
	return GSSimRigHooks.sight_plugs(roots)


## Drops the built cuts of the meshes read from [param path], which hold their textures; [member geometry] stays.
# hot-script: rules runs when a weapon, its art or its effects are built, picked or used. Per-tick work here: WRITE IT IN RUST.
static func let_go(path: String) -> void:
	var prefix := path + "::"
	for key: String in cache.keys():
		var mesh: Mesh = (cache[key] as Dictionary).get("mesh")
		if mesh != null and source_of(mesh).resource_path.begins_with(prefix):
			cache.erase(key)


## Rays from [param cut]'s eye inside its cone ([param share] of its radius, [param rings] rings of [param per_ring]) that hit a triangle
## of [param node]'s meshes between the cut's start and stop: 0 when the sight is seen through. A suite's check on the drawn meshes, not the cut.
static func occluders(node: Node, space: Node3D, cut: Dictionary, share: float = 0.9, rings: int = 4, per_ring: int = 12) -> int:
	if cut.is_empty():
		return 0
	var eye: Vector3 = cut.eye
	var axis: Vector3 = cut.axis
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	var reach: float = float(cut.stop) if is_finite(float(cut.stop)) else 10.0
	# What the aim has faded out is not in the way: the plugs that are hidden lend their mesh for the walk.
	var hidden := plugs([node]).filter(func(p: MeshInstance3D) -> bool: return not p.visible)
	var lent := hidden.map(func(p: MeshInstance3D) -> Mesh: return p.mesh)
	for p: MeshInstance3D in hidden:
		p.mesh = null
	var triangles := IronSight.triangles_of(node, space)
	for i in hidden.size():
		(hidden[i] as MeshInstance3D).mesh = lent[i]
	var hits := 0
	for r in rings + 1:
		var t: float = float(cut.tan) * share * r / rings
		for k in (1 if r == 0 else per_ring):
			var phi := TAU * k / per_ring
			var dir := (axis + (u * cos(phi) + v * sin(phi)) * t).normalized()
			var from := eye + dir * float(cut.get("start", 0.0)) / dir.dot(axis)
			var to := eye + dir * reach / dir.dot(axis)
			for tri: Dictionary in triangles:
				if Geometry3D.segment_intersects_triangle(from, to, tri.a, tri.b, tri.c) != null:
					hits += 1
					break
	return hits
