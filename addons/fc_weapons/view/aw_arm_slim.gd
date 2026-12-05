extends RefCounted

## Slims the rigged arm's sleeve to a forearm's proportions, in code, from the vendored file (no new asset).
##
## [b]Why the mesh and not a bone scale.[/b] The file's sleeve is a fat cone: 19 cm across at the
## bicep and 13 cm at the elbow, against an 8 cm palm. In first person that read as a pole twice the
## fist's width. A bone scale cannot fix it: a uniform one grows the length with it and a non-uniform
## one is sheared by the wrist's rotation. So each sleeve vertex is moved toward the arm's bone line,
## by a factor that runs from [constant UPPER] at the shoulder to [constant WRIST] at the wrist; the
## glove (and its cuff, which the slimmer sleeve now tucks into) is left as it is.
##
## Done once per source mesh and cached: the two arms share the result.

const UPPER := 0.6
## The upper arm's factor where it meets the elbow.
const UPPER_ELBOW := 0.7
## The forearm's factors at the elbow and the wrist as drawn: divided by [code]AwRiggedArm.FOREARM_SCALE[/code]
## here, so the forearm is 9 cm across at the elbow and 7 cm at the wrist whatever that scale is.
const ELBOW := 0.71
const WRIST := 0.85
const SLEEVE := "Sleeve"

static var _cache := {}


## Puts the slim mesh on every skinned mesh under [param root] that has a sleeve surface.
## [param fore_scale] is the forearm bone's pose scale.
static func apply(root: Node, skeleton: Skeleton3D, fore_scale: float) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh is ArrayMesh and mi.skin != null:
			mi.mesh = slim(mi.mesh as ArrayMesh, mi.skin, skeleton, fore_scale)


## The slimmed copy of [param mesh] (cached by source and scale); the source itself when its bones are not found.
static func slim(mesh: ArrayMesh, skin: Skin, skeleton: Skeleton3D, fore_scale: float) -> ArrayMesh:
	var a := _bone_at(skin, skeleton, "upper_arm")
	var b := _bone_at(skin, skeleton, "forearm")
	var c := _bone_at(skin, skeleton, "hand")
	if is_nan(a.x) or is_nan(b.x) or is_nan(c.x):
		return mesh
	var key := "%d:%.3f" % [mesh.get_instance_id(), fore_scale]
	if _cache.has(key):
		return _cache[key]
	var out := ArrayMesh.new()
	out.resource_name = mesh.resource_name
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var material := mesh.surface_get_material(s)
		if material != null and material.resource_name == SLEEVE:
			_slim_arrays(arrays, a, b, c, fore_scale)
		var flags := mesh.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(mesh.surface_get_primitive_type(s), arrays, [], {}, flags)
		out.surface_set_material(s, material)
		out.surface_set_name(s, mesh.surface_get_name(s))
	_cache[key] = out
	return out


## Moves each vertex toward its nearest point on shoulder [param a] - elbow [param b] - wrist [param c],
## and turns its normal the way that radial squeeze turns a surface.
static func _slim_arrays(arrays: Array, a: Vector3, b: Vector3, c: Vector3, fore_scale: float) -> void:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var ab := b - a
	var bc := c - b
	for i in verts.size():
		var v := verts[i]
		var t1 := clampf((v - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var t2 := clampf((v - b).dot(bc) / bc.length_squared(), 0.0, 1.0)
		var p1 := a + ab * t1
		var p2 := b + bc * t2
		var on_fore := v.distance_squared_to(p2) < v.distance_squared_to(p1)
		var p := p2 if on_fore else p1
		var axis := bc.normalized() if on_fore else ab.normalized()
		var k := lerpf(ELBOW, WRIST, smoothstep(0.0, 1.0, t2)) / fore_scale if on_fore \
			else lerpf(UPPER, UPPER_ELBOW, smoothstep(0.3, 1.0, t1))
		verts[i] = p + (v - p) * k
		if i < normals.size():
			var n := normals[i]
			var along := axis * n.dot(axis)
			normals[i] = ((n - along) / k + along).normalized()
	arrays[Mesh.ARRAY_VERTEX] = verts
	if not normals.is_empty():
		arrays[Mesh.ARRAY_NORMAL] = normals


## A bone's rest position in the mesh's own space (from the skin's bind pose); NAN when it is not bound.
static func _bone_at(skin: Skin, skeleton: Skeleton3D, bone_name: String) -> Vector3:
	for i in skin.get_bind_count():
		var bound := skin.get_bind_bone(i)
		var named := skin.get_bind_name(i)
		if (bound >= 0 and skeleton.get_bone_name(bound) == bone_name) or String(named) == bone_name:
			return skin.get_bind_pose(i).affine_inverse().origin
	return Vector3(NAN, NAN, NAN)
